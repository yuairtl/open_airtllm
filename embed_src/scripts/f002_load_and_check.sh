#!/bin/sh
# =============================================================================
# f002_load_and_check.sh — ZynqMP XCZU11EG F002 Bitstream Load & Runtime Bring-up
#
# Strict POSIX sh. Loads an R19B+ .bit.bin into /sys/class/fpga_manager/fpga0,
# verifies FPGA operating state, MIG0/1 calibration, AFI_FS 128-bit HP0..HP3
# fabric width, CSR VERSION/HW_CAPS, and launches airtllm_smoke / Qwen3 / LFM2.5.
# =============================================================================
set -eu

BIT_BIN=""
BIN_DIR=""
MODE="smoke"
SKIP_SMOKE=0
PACK_DIR=""
MODEL_DIR=""
DDR_BASE="0x0800000000"
DDR_SIZE="0x180000000"
CLK_HP="225.0"
UDMABUF=""
FIX_AFIFS=0
BENCH_MB=""
DRY_RUN=0
VERBOSE=0

usage() {
  cat <<'EOF'
Usage: f002_load_and_check.sh [options] [-- <extra-runner-args>]

Options:
  --bit-bin PATH      Bitstream .bit.bin to load via fpga_manager (optional)
  --bin-dir DIR       Directory containing aarch64 binaries (default: auto)
  --mode MODE         smoke | qwen3 | lfm25 (default: smoke)
  --skip-smoke        Skip airtllm_smoke pre-check when mode is qwen3/lfm25
  --pack-dir DIR      Model pack directory (for qwen3/lfm25)
  --model-dir DIR     HF safetensors directory (optional fallback for embeddings)
  --ddr-base HEX      Reserved PS-DDR4 physical base (default: 0x0800000000)
  --ddr-size HEX      Reserved PS-DDR4 arena size (default: 0x180000000 = 6 GiB)
  --clk-hp MHZ        PL clk_hp frequency in MHz (default: 225.0)
  --udmabuf DEV       Optional udmabuf device path (e.g. /dev/udmabuf0)
  --fix-afifs         Pass --fix-afifs to auto-correct HP0..HP3 AFI_FS to 128-bit
  --bench-mb MB       Optional Scheme-A boot bandwidth test size in MiB for smoke
  --dry-run           Print planned commands without modifying hardware/sysfs
  --verbose           Enable verbose runner output
  -h, --help          Show this help message
EOF
}

log() {
  printf '[F002] %s\n' "$*"
}

die() {
  printf '[FAIL][F002] %s\n' "$*" >&2
  exit 1
}

run_cmd() {
  if [ "$DRY_RUN" -eq 1 ]; then
    printf '[DRY-RUN] %s\n' "$*"
    return 0
  fi
  "$@"
}

while [ "$#" -gt 0 ]; do
  case "$1" in
    --bit-bin)    shift; [ "$#" -gt 0 ] || die "--bit-bin requires PATH"; BIT_BIN="$1" ;;
    --bin-dir)    shift; [ "$#" -gt 0 ] || die "--bin-dir requires DIR"; BIN_DIR="$1" ;;
    --mode)       shift; [ "$#" -gt 0 ] || die "--mode requires smoke|qwen3|lfm25"; MODE="$1" ;;
    --skip-smoke) SKIP_SMOKE=1 ;;
    --pack-dir)   shift; [ "$#" -gt 0 ] || die "--pack-dir requires DIR"; PACK_DIR="$1" ;;
    --model-dir)  shift; [ "$#" -gt 0 ] || die "--model-dir requires DIR"; MODEL_DIR="$1" ;;
    --ddr-base)   shift; [ "$#" -gt 0 ] || die "--ddr-base requires HEX"; DDR_BASE="$1" ;;
    --ddr-size)   shift; [ "$#" -gt 0 ] || die "--ddr-size requires HEX"; DDR_SIZE="$1" ;;
    --clk-hp)     shift; [ "$#" -gt 0 ] || die "--clk-hp requires MHZ"; CLK_HP="$1" ;;
    --udmabuf)    shift; [ "$#" -gt 0 ] || die "--udmabuf requires DEV"; UDMABUF="$1" ;;
    --fix-afifs)  FIX_AFIFS=1 ;;
    --bench-mb)   shift; [ "$#" -gt 0 ] || die "--bench-mb requires MB"; BENCH_MB="$1" ;;
    --dry-run)    DRY_RUN=1 ;;
    --verbose)    VERBOSE=1 ;;
    -h|--help)    usage; exit 0 ;;
    --)           shift; break ;;
    *)            die "Unknown option: $1 (use --help)" ;;
  esac
  shift
done

case "$MODE" in
  smoke|qwen3|lfm25) ;;
  *) die "Invalid --mode '$MODE' (expected smoke, qwen3, or lfm25)" ;;
esac

# Resolve binary directory if not explicitly supplied.
if [ -z "$BIN_DIR" ]; then
  SCRIPT_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
  if [ -x "$SCRIPT_DIR/airtllm_smoke" ]; then
    BIN_DIR="$SCRIPT_DIR"
  elif [ -x "$SCRIPT_DIR/../bin/airtllm_smoke" ]; then
    BIN_DIR="$SCRIPT_DIR/../bin"
  elif [ -x "./airtllm_smoke" ]; then
    BIN_DIR="."
  else
    BIN_DIR="$SCRIPT_DIR/.."
  fi
fi

# Step 1: Optional FPGA Bitstream Programming via Linux fpga_manager
if [ -n "$BIT_BIN" ]; then
  [ -r "$BIT_BIN" ] || die "Bitstream file not readable: $BIT_BIN"
  FW_NAME=$(basename -- "$BIT_BIN")
  if command -v md5sum >/dev/null 2>&1; then
    BIT_MD5=$(md5sum "$BIT_BIN" | awk '{print $1}')
    log "Bitstream: $BIT_BIN (md5=$BIT_MD5)"
  else
    log "Bitstream: $BIT_BIN"
  fi

  if [ "$DRY_RUN" -eq 1 ]; then
    printf '[DRY-RUN] mkdir -p /lib/firmware\n'
    printf '[DRY-RUN] cp -f %s /lib/firmware/%s\n' "$BIT_BIN" "$FW_NAME"
    printf '[DRY-RUN] echo 0 > /sys/class/fpga_manager/fpga0/flags\n'
    printf '[DRY-RUN] echo %s > /sys/class/fpga_manager/fpga0/firmware\n' "$FW_NAME"
  else
    [ "$(id -u)" -eq 0 ] || die "Loading FPGA bitstream requires root privileges"
    [ -d /sys/class/fpga_manager/fpga0 ] || die "/sys/class/fpga_manager/fpga0 not present"
    mkdir -p /lib/firmware
    cp -f "$BIT_BIN" "/lib/firmware/$FW_NAME"
    echo 0 > /sys/class/fpga_manager/fpga0/flags
    echo "$FW_NAME" > /sys/class/fpga_manager/fpga0/firmware
    sync
    # Wait briefly for MIG0/MIG1 calibration to settle after PL load.
    sleep 1
  fi
fi

# Step 2: Verify fpga_manager state == operating
if [ "$DRY_RUN" -eq 0 ]; then
  if [ -r /sys/class/fpga_manager/fpga0/state ]; then
    FPGA_STATE=$(cat /sys/class/fpga_manager/fpga0/state)
    log "fpga0 state: $FPGA_STATE"
    [ "$FPGA_STATE" = "operating" ] || die "FPGA is not operating (state=$FPGA_STATE)"
  else
    log "WARN: /sys/class/fpga_manager/fpga0/state not readable"
  fi
else
  printf '[DRY-RUN] check /sys/class/fpga_manager/fpga0/state == operating\n'
fi

# Step 3: Optional lightweight register snapshot via devmem (read-only)
if [ "$DRY_RUN" -eq 0 ] && command -v devmem >/dev/null 2>&1; then
  CSR_VER=$(devmem 0xA0000000 32 2>/dev/null || printf 'ERR')
  CSR_CAP=$(devmem 0xA000006C 32 2>/dev/null || printf 'ERR')
  GPIO_ST=$(devmem 0xA0020000 32 2>/dev/null || printf 'ERR')
  log "devmem snapshot: VERSION=$CSR_VER HW_CAPS=$CSR_CAP GPIO_MIG=$GPIO_ST"
  for hp_base in 0xFD380000 0xFD390000 0xFD3A0000 0xFD3B0000; do
    rd_reg=$(devmem "$hp_base" 32 2>/dev/null || printf 'ERR')
    wr_addr=$(printf '0x%X' $((hp_base + 0x14)))
    wr_reg=$(devmem "$wr_addr" 32 2>/dev/null || printf 'ERR')
    log "  AFI_FS $hp_base: RDCTRL=$rd_reg WRCTRL=$wr_reg"
  done
fi

# Helper to build common HAL arguments safely without eval.
run_smoke() {
  SMOKE_BIN="$BIN_DIR/airtllm_smoke"
  if [ "$DRY_RUN" -eq 0 ]; then
    [ -x "$SMOKE_BIN" ] || die "Executable not found: $SMOKE_BIN"
  fi
  set -- --ddr-base "$DDR_BASE" --ddr-size "$DDR_SIZE" --clk-hp "$CLK_HP"
  [ -n "$UDMABUF" ] && set -- "$@" --udmabuf "$UDMABUF"
  [ "$FIX_AFIFS" -eq 1 ] && set -- "$@" --fix-afifs
  [ -n "$BENCH_MB" ] && set -- "$@" --bench-mb "$BENCH_MB"
  [ "$VERBOSE" -eq 1 ] && set -- "$@" --verbose
  log "Running airtllm_smoke..."
  run_cmd "$SMOKE_BIN" "$@"
}

# Step 4: Execute selected bring-up / inference mode
if [ "$MODE" = "smoke" ]; then
  SMOKE_BIN="$BIN_DIR/airtllm_smoke"
  if [ "$DRY_RUN" -eq 0 ]; then
    [ -x "$SMOKE_BIN" ] || die "Executable not found: $SMOKE_BIN"
  fi
  # Preserve user extra args passed after `--`
  set -- --ddr-base "$DDR_BASE" --ddr-size "$DDR_SIZE" --clk-hp "$CLK_HP" "$@"
  [ -n "$UDMABUF" ] && set -- --udmabuf "$UDMABUF" "$@"
  [ "$FIX_AFIFS" -eq 1 ] && set -- --fix-afifs "$@"
  [ -n "$BENCH_MB" ] && set -- --bench-mb "$BENCH_MB" "$@"
  [ "$VERBOSE" -eq 1 ] && set -- --verbose "$@"
  log "Running airtllm_smoke..."
  run_cmd "$SMOKE_BIN" "$@"
  log "[PASS] F002 smoke check completed"
  exit 0
fi

# For qwen3 / lfm25, optionally run quick self-contained smoke gate first.
if [ "$SKIP_SMOKE" -eq 0 ]; then
  run_smoke
fi

if [ "$MODE" = "qwen3" ]; then
  RUNNER_BIN="$BIN_DIR/airtllm_run_qwen3"
else
  RUNNER_BIN="$BIN_DIR/airtllm_run_lfm25"
fi

if [ "$DRY_RUN" -eq 0 ]; then
  [ -x "$RUNNER_BIN" ] || die "Executable not found: $RUNNER_BIN"
fi
[ -n "$PACK_DIR" ] || die "--pack-dir is required for --mode $MODE"

# Assemble runner args while preserving extra "$@" from after `--`.
set -- --pack-dir "$PACK_DIR" --ddr-base "$DDR_BASE" --ddr-size "$DDR_SIZE" --clk-hp "$CLK_HP" "$@"
[ -n "$MODEL_DIR" ] && set -- --model-dir "$MODEL_DIR" "$@"
[ -n "$UDMABUF" ] && set -- --udmabuf "$UDMABUF" "$@"
[ "$FIX_AFIFS" -eq 1 ] && set -- --fix-afifs "$@"
[ "$VERBOSE" -eq 1 ] && set -- --verbose "$@"

log "Running $RUNNER_BIN..."
run_cmd "$RUNNER_BIN" "$@"
log "[PASS] F002 $MODE run completed"
