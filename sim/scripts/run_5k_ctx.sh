#!/usr/bin/env bash
set -euo pipefail

# Build and run independent 5K / 64K / 256K long-context real-model Verilator signoff
# Usage:
#   SIM_REMOTE=user@sim-host run_5k_ctx.sh build
#   SIM_REMOTE=user@sim-host run_5k_ctx.sh qwen3_5k   [extra tb args...]
#   SIM_REMOTE=user@sim-host run_5k_ctx.sh lfm25_5k   [extra tb args...]
#   SIM_REMOTE=user@sim-host run_5k_ctx.sh qwen3_64k  [extra tb args...]
#   SIM_REMOTE=user@sim-host run_5k_ctx.sh lfm25_256k [extra tb args...]

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd)"
ACTION="${1:-build}"
shift || true

REMOTE="${SIM_REMOTE:-user@sim-host}"
REMOTE_DIR="${SIM_REMOTE_DIR:-~/work_airtllm_v3}"
SRC_DIR="${SIM_SRC_DIR:-${REPO_ROOT}}"
LOG_DIR="${SIM_LOG_DIR:-${REPO_ROOT}/sim/build/logs}"
mkdir -p "${LOG_DIR}"

sync_and_build() {
  echo "[SYNC] Syncing rtl/ and sim/ to ${REMOTE}:${REMOTE_DIR} ..."
  rsync -az --delete -e "ssh -o BatchMode=yes -o ConnectTimeout=5" \
    "${SRC_DIR}/rtl/" "${REMOTE}:${REMOTE_DIR}/rtl/"
  rsync -az --delete --exclude 'build/' -e "ssh -o BatchMode=yes -o ConnectTimeout=5" \
    "${SRC_DIR}/sim/" "${REMOTE}:${REMOTE_DIR}/sim/"

  echo "[BUILD][remote] Building Vairtllm_3ch_top__ALL.a + tb_w5_5k_ctx ..."
  ssh -o BatchMode=yes -o ConnectTimeout=10 "${REMOTE}" "bash -lc '
    set -euo pipefail
    cd ${REMOTE_DIR}/sim
    make build/fullchip_lib/Vairtllm_3ch_top__ALL.a
    mkdir -p build/tb_w5_5k_ctx
    g++ -std=c++17 -O3 -Wall -Wextra -Wno-unused-parameter -mcpu=native \
      -I${REMOTE_DIR}/sim/common -I${REMOTE_DIR}/sim/fullchip -I${REMOTE_DIR}/sim/build/fullchip_lib \
      -I/usr/share/verilator/include -I/usr/share/verilator/include/vltstd \
      fullchip/tb_w5_5k_ctx.cpp \
      /usr/share/verilator/include/verilated.cpp /usr/share/verilator/include/verilated_threads.cpp \
      build/fullchip_lib/Vairtllm_3ch_top__ALL.a -lpthread \
      -o build/tb_w5_5k_ctx/tb_w5_5k_ctx.tmp
    mv -f build/tb_w5_5k_ctx/tb_w5_5k_ctx.tmp build/tb_w5_5k_ctx/tb_w5_5k_ctx
    ls -lh build/tb_w5_5k_ctx/tb_w5_5k_ctx
  '"
}

run_case() {
  local CORE="$1"
  local MODEL="$2"
  local MODE="$3"
  local LOG_NAME="$4"
  shift 4
  local LOG_FILE="${LOG_DIR}/${LOG_NAME}"
  echo "[RUN][remote core=${CORE}] model=${MODEL} mode=${MODE} -> ${LOG_FILE}"
  ssh -o BatchMode=yes -o ConnectTimeout=10 "${REMOTE}" \
    "${REMOTE_DIR}/sim/build/tb_w5_5k_ctx/tb_w5_5k_ctx --model ${MODEL} --mode ${MODE} $*" \
    2>&1 | tee "${LOG_FILE}"
}

case "${ACTION}" in
  build)
    sync_and_build 2>&1 | tee "${LOG_DIR}/sim_5k_build.log"
    ;;
  qwen3|qwen3_5k)
    run_case 2 qwen3 5k sim_5k_qwen3_28l.log "$@"
    ;;
  lfm25|lfm25_5k)
    run_case 3 lfm25 5k sim_5k_lfm25_24l.log "$@"
    ;;
  qwen3_9k)
    run_case 4 qwen3 9k sim_9k_qwen3_28l.log "$@"
    ;;
  lfm25_9k)
    run_case 7 lfm25 9k sim_9k_lfm25_24l.log "$@"
    ;;
  qwen3_64k)
    run_case 4 qwen3 64k sim_5k_qwen3_64k.log "$@"
    ;;
  lfm25_256k)
    run_case 7 lfm25 256k sim_5k_lfm25_256k.log "$@"
    ;;
  *)
    echo "Usage: $0 {build|qwen3_5k|lfm25_5k|qwen3_9k|lfm25_9k|qwen3_64k|lfm25_256k} [extra args]" >&2
    exit 2
    ;;
esac
