# `airtllm_v3` Embedded Linux C11 Runtime (`embed_src/`)

Zero-dependency pure **C11** (`-std=c11 -Wall -Wextra -Werror -O2`, libc/libm/POSIX only) embedded Linux runtime and bring-up suite for the **`airtllm_v3`** 3-channel LLM accelerator on AMD ZynqMP **XCZU11EG (F002)**.

---

## 1. Layout

| Path | Role |
|---|---|
| `include/airtllm_abi.h` | Frozen hardware ABI (CSRs, opcodes, 256-bit descriptors, Mode-A interleaving, F002 phys map, OCM BL31 guard) |
| `include/airtllm_hal.h` | HAL interface (`linux` `/dev/mem` + optional `udmabuf`, plus host `mock` backend) |
| `include/airtllm_bfp41_ref.h` | Bit-exact BF16 / FP32 / NVFP4 (`BFP41`) / RMSNorm / LM-Head TopK-16 golden reference API |
| `include/airtllm_json.h` | Minimal zero-dependency JSON & HuggingFace `.safetensors` header parser |
| `include/airtllm_runtime.h` | PS-DDR4 compact arena planner, embedding loader, Scheme-A chunked boot, prefill, 20-bit long-ctx step & TopK audit |
| `src/airtllm_bfp41_ref.c` | Bit-exact reference math + Mode-A interleaver + smoke golden generator |
| `src/airtllm_json.c` | Strict bounded JSON / `.safetensors` parser |
| `src/airtllm_hal_linux.c` | ZynqMP Linux `/dev/mem` (`O_RDWR \| O_SYNC`) & `udmabuf` HAL + AFI_FS + OCM BL31 guard |
| `src/airtllm_hal_mock.c` | Host software-mock HAL (executes `BOOT_WGT_LOAD`, `LOAD_*_GAMMA`, `EMB`, `RMSNORM`, `LM_HEAD_TOPK` bit-exact) |
| `src/airtllm_runtime.c` | Arena planner, embedding streaming, Scheme-A boot, prefill, decode step, CSR/OCM TopK-16 audit |
| `src/airtllm_smoke.c` | Zero-external-file F002 bring-up & 0-ULP smoke + Scheme-A bandwidth test |
| `src/airtllm_run_qwen3.c` | Full 28L Qwen3-0.6B board runner (8K & 64K long-ctx, prefill, decode, golden trace, breakdown) |
| `src/airtllm_run_lfm25.c` | Full 24L LFM2.5-8B-A1B board runner (8K & 256K long-ctx, ShortConv `sc_aux` 3-ch reset, MoE bias, pos0) |
| `src/airtllm_unit_test.c` | Host unit-test suite (ABI, Mode-A, Scheme-A, OCM BL31 guard, 9-config arena matrix, JSON/safetensors, mock E2E) |
| `scripts/f002_load_and_check.sh` | POSIX `sh` board helper: loads `.bit.bin` via `fpga_manager`, checks MIG/AFI_FS/CSR, runs smoke/models |

---

## 2. Building (Out-of-Tree)

All build objects, binaries, and temporary test fixtures are written strictly under `BUILD_DIR` (default: `./build`), keeping `embed_src/` completely clean.

```sh
# Host x86_64 binaries + full mock test suite
make -C embed_src test

# Host x86_64 AddressSanitizer + UBSan build & test
make -C embed_src host-san

# Static aarch64 binaries for ZynqMP F002 Linux
make -C embed_src aarch64

# Override output directory if desired
make -C embed_src BUILD_DIR=/tmp/airtllm_embed_build host aarch64 test

# Remove all build artifacts
make -C embed_src clean
```

Artifacts produced under `$BUILD_DIR/`:
- `host/{airtllm_smoke, airtllm_run_qwen3, airtllm_run_lfm25, airtllm_unit_test}`
- `host-san/{airtllm_smoke, airtllm_run_qwen3, airtllm_run_lfm25, airtllm_unit_test}` (ASan+UBSan on x86_64; strict UBSan + stack-protector on aarch64)
- `aarch64/{airtllm_smoke, airtllm_run_qwen3, airtllm_run_lfm25}` (static ELF, zero shared-lib deps)

---

## 3. F002 ZynqMP Physical Memory Map & Safety Invariants

| Region | Physical Address | Size / Details |
|---|---|---|
| Accelerator CSR + `DESC_RAM` | `0x00_A000_0000` | `64 KiB` (`VERSION=0xA3030001`, `HW_CAPS=0x10184020`, `DESC_RAM=0x4000..0x7FFC`) |
| MIG Status GPIO | `0x00_A002_0000` | `4 KiB` (`bit0=mig0_calib`, `bit1=mig1_calib`, expect `0x3`) |
| FPD AFI_FS HP0..HP3 | `0x00_FD38_0000` .. `0x00_FD3B_0000` | `RDCTRL (+0x00)[1:0]`, `WRCTRL (+0x14)[1:0]`: **`0 = 128-bit`** (required for PL HP ports) |
| **OCM Safe Window** | **`[0x00_FFFC_0000, 0x00_FFFE_A000)`** | `168 KiB`: TopK-16 at `+0x000`, Telemetry at `+0x100`, Doorbell at `+0x200` |
| **OCM EL3 BL31 (FORBIDDEN)** | `>= 0x00_FFFE_A000` | **Hard-rejected by HAL (`-1`) — NEVER read or write!** |
| PS-DDR4 `DDR_HIGH` Arena | `0x08_0000_0000` (default) | Default `6 GiB` (`0x1_8000_0000`), opened `O_RDWR \| O_SYNC` (uncached, DMA-coherent) |

### TopK-16 Word Order (Critical ABI Distinction)
- **CSR (`0x0080 + i*8`)**: word `+0` = `score_u32` (IEEE-754 FP32 bits), word `+4` = `token_id`.
- **OCM (`OCM_BASE + 0x000 + i*8`)**: word `+0` = `token_id`, word `+4` = `score_u32`.
- **OCM Doorbell (`OCM_BASE + 0x200`)**: `0xA3030001` or `0xA303DBxx`.

### Compact PS-DDR4 Arena Planner (`airtllm_arena_plan`)
Fixed hardware-referenced regions (`ch2_wgt`, `sc_aux`, `kv`, `moe_bias`) stay at exact manifest offsets from `CH2_BASE`. Dynamic regions (`gamma_hub`, `qkn_gamma`, `prefill_emb` for up to 64 rows, `boot_stage` 16 MiB -> shrinks to 4/1 MiB if tight, and `emb_table`) are first-fit placed at **16 KiB** boundaries with a strict pairwise non-overlap audit. If the full embedding table does not fit (or `--emb-on-demand` is set), the planner automatically falls back to a single-row slot and streams active rows per step.

---

## 4. Usage Examples

### Host Mock Verification (No Hardware Needed)
```sh
$BUILD_DIR/host/airtllm_unit_test $BUILD_DIR/test_tmp
$BUILD_DIR/host/airtllm_smoke --mock --bench-mb 4 --verbose
```

### On-Board F002 Bring-up & Smoke
```sh
# Load bitstream via fpga_manager + run self-contained 0-ULP smoke + 64 MiB boot BW bench
./scripts/f002_load_and_check.sh \
  --bit-bin /root/airtllm_v3_r19b.bit.bin \
  --bin-dir /root/airtllm_bin \
  --mode smoke --bench-mb 64 --verbose

# Or invoke airtllm_smoke directly (bitstream already loaded)
./airtllm_smoke --ddr-base 0x0800000000 --ddr-size 0x180000000 --bench-mb 64 --verbose
```

### Qwen3-0.6B (28L, 8K / 64K Long-Context)
```sh
# 8K default pack, prefill + 8-token decode + 0-ULP golden trace audit + per-stage breakdown
./airtllm_run_qwen3 \
  --pack-dir /mnt/ssd/qwen3_pack \
  --model-dir /mnt/ssd/Qwen3-0.6B \
  --trace-json /mnt/ssd/qwen3_pack/golden_trace.json \
  --prompt-ids 785,6722,315,9625,374 --prefill --gen-tokens 8 \
  --breakdown --dump-json /tmp/qwen3_report.json

# 64K long-context latency benchmark at pos=65535 (uses 20-bit STEP_POS_HI + KV_HEAD_STRIDE)
./airtllm_run_qwen3 \
  --pack-dir /mnt/ssd/qwen3_pack_64k \
  --max-ctx 65536 --bench-pos 65535 --emb-on-demand
```

### LFM2.5-8B-A1B (24L Hybrid ShortConv + GQA + MoE, 8K / 256K Long-Context)
```sh
# Verify pos=0 0-ULP golden + prefill + 8-token decode
./airtllm_run_lfm25 \
  --pack-dir /mnt/ssd/lfm25_pack \
  --model-dir /mnt/ssd/LFM2.5-8B-A1B \
  --trace-json /mnt/ssd/lfm25_pack/trace_summary.json \
  --verify-pos0 --prefill --gen-tokens 8 \
  --breakdown --dump-json /tmp/lfm25_report.json

# 256K long-context benchmark at pos=262143
./airtllm_run_lfm25 \
  --pack-dir /mnt/ssd/lfm25_pack_256k \
  --max-ctx 262144 --bench-pos 262143 --emb-on-demand
```
