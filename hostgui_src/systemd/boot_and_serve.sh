#!/bin/sh
# =============================================================================
# boot_and_serve.sh — F002 ZU11EG Cold-Boot Bitstream + Local eMMC LFM2.5 Server
#
# Installed at: /data/airtllm_v3/bin/boot_and_serve.sh
# Managed by:   /etc/systemd/system/airtllm-lfm25.service
#
# Sequence:
#   1. Verify PL bitstream (/lib/firmware/zu11eg_airtllm_v3.bit.bin) is loaded
#      and reporting CSR VERSION=0xA3030001 + MIG0/1 calibrated (GPIO bit[1:0]=3).
#      If not yet loaded (cold power-on), program via Linux fpga_manager.
#   2. Exec airtllm_lfm25_server.py -> airtllm_lfm25_daemon, which streams all
#      5.4 GB of verified LFM2.5-8B-A1B weights + 128K embeddings directly from
#      local eMMC (/data/airtllm_v3/lfm25_8b) into PS-DDR4 + PL MIG0/MIG1 and
#      starts the OpenAI-compatible API + WebUI on http://0.0.0.0:18080.
# =============================================================================
set -eu

BIT_NAME="zu11eg_airtllm_v3.bit.bin"
BASE_DIR="/data/airtllm_v3"
BIN_DIR="${BASE_DIR}/bin"
PACK_DIR="${BASE_DIR}/lfm25_8b"
PORT="${AIRTLLM_PORT:-18080}"
CLK_HP="${AIRTLLM_CLK_HP:-225.0}"

log() {
  printf '[AIRTLLM-BOOT] %s\n' "$*" >&2
}

read_reg32() {
  addr="$1"
  if command -v devmem >/dev/null 2>&1; then
    devmem "$addr" 32 2>/dev/null || echo "0x0"
  else
    busybox devmem "$addr" 32 2>/dev/null || echo "0x0"
  fi
}

is_pl_ready() {
  [ -r /sys/class/fpga_manager/fpga0/state ] || return 1
  st=$(cat /sys/class/fpga_manager/fpga0/state 2>/dev/null || echo unknown)
  [ "$st" = "operating" ] || return 1
  ver=$(read_reg32 0xA0000000)
  case "$ver" in
    0xA3030001|0xa3030001) ;;
    *) return 1 ;;
  esac
  mig=$(read_reg32 0xA0020000)
  mig_val=$((mig & 3))
  [ "$mig_val" -eq 3 ]
}

if is_pl_ready; then
  log "PL already operating (VERSION=0xA3030001, MIG0/1 calibrated)"
else
  [ -r "/lib/firmware/${BIT_NAME}" ] || {
    log "ERROR: missing /lib/firmware/${BIT_NAME}"
    exit 1
  }
  log "Loading PL bitstream /lib/firmware/${BIT_NAME} via fpga_manager..."
  echo 0 > /sys/class/fpga_manager/fpga0/flags
  echo "${BIT_NAME}" > /sys/class/fpga_manager/fpga0/firmware
  ready=0
  i=0
  while [ "$i" -lt 30 ]; do
    sleep 0.5
    if is_pl_ready; then
      ready=1
      break
    fi
    i=$((i + 1))
  done
  if [ "$ready" -ne 1 ]; then
    st=$(cat /sys/class/fpga_manager/fpga0/state 2>/dev/null || echo unknown)
    ver=$(read_reg32 0xA0000000)
    mig=$(read_reg32 0xA0020000)
    log "ERROR: PL failed to reach ready state (state=${st} ver=${ver} mig=${mig})"
    exit 1
  fi
  log "PL loaded & calibrated (VERSION=0xA3030001, MIG0/1=0x3)"
fi

for f in \
  "${BIN_DIR}/airtllm_lfm25_daemon" \
  "${BIN_DIR}/airtllm_lfm25_server.py" \
  "${PACK_DIR}/pack_manifest.json" \
  "${PACK_DIR}/ch2_modea.bin" \
  "${PACK_DIR}/embed_tokens_bf16.bin" \
  "${PACK_DIR}/boot_ch01_modea.bin" \
  "${PACK_DIR}/tokenizer.json"
do
  [ -r "$f" ] || {
    log "ERROR: required file missing: $f"
    exit 1
  }
done

export PYTHONPATH="/data/chat/py312${PYTHONPATH:+:$PYTHONPATH}"
export LD_LIBRARY_PATH="/data/chat/py312/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"

log "Starting LFM2.5-8B-A1B server from local eMMC (${PACK_DIR}) on :${PORT}..."
exec python3 -u "${BIN_DIR}/airtllm_lfm25_server.py" \
  --daemon-bin "${BIN_DIR}/airtllm_lfm25_daemon" \
  --pack-dir "${PACK_DIR}" \
  --tokenizer "${PACK_DIR}/tokenizer.json" \
  --host 0.0.0.0 \
  --port "${PORT}" \
  --ddr-base 0x0800000000 \
  --ddr-size 0x80000000 \
  --clk-hp "${CLK_HP}" \
  --fix-afifs
