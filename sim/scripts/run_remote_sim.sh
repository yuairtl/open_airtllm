#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd)"
TARGET="${1:-wave1}"
MODE="${2:-local}" # auto | remote | local
REMOTE="${SIM_REMOTE:-user@sim-host}"
REMOTE_DIR="${SIM_REMOTE_DIR:-~/work_airtllm_v3}"
SRC_DIR="${SIM_SRC_DIR:-${REPO_ROOT}}"
VEC_LOCAL="${SIM_VEC_DIR:-${REPO_ROOT}/sim/vectors}"
LOG_DIR="${SIM_LOG_DIR:-${REPO_ROOT}/sim/build/logs}"

mkdir -p "${LOG_DIR}"
LOG_FILE="${LOG_DIR}/${TARGET}.log"

USE_REMOTE=0
if [ "${MODE}" = "remote" ]; then
  USE_REMOTE=1
elif [ "${MODE}" = "auto" ]; then
  if ssh -o BatchMode=yes -o ConnectTimeout=4 "${REMOTE}" "true" 2>/dev/null; then
    USE_REMOTE=1
  else
    echo "[WARN] Remote ${REMOTE} unreachable; falling back to local Verilator"
    USE_REMOTE=0
  fi
fi

if [ "${USE_REMOTE}" -eq 1 ]; then
  echo "[SYNC] Syncing rtl/, sim/, vectors/ to ${REMOTE}:${REMOTE_DIR} ..."
  ssh -o BatchMode=yes -o ConnectTimeout=5 "${REMOTE}" "mkdir -p ${REMOTE_DIR}/rtl ${REMOTE_DIR}/sim ${REMOTE_DIR}/vectors"
  rsync -az --delete -e "ssh -o BatchMode=yes -o ConnectTimeout=5" "${SRC_DIR}/rtl/" "${REMOTE}:${REMOTE_DIR}/rtl/"
  rsync -az --delete --exclude 'build/' -e "ssh -o BatchMode=yes -o ConnectTimeout=5" "${SRC_DIR}/sim/" "${REMOTE}:${REMOTE_DIR}/sim/"
  if [ -d "${VEC_LOCAL}" ]; then
    rsync -az -e "ssh -o BatchMode=yes -o ConnectTimeout=5" "${VEC_LOCAL}/" "${REMOTE}:${REMOTE_DIR}/vectors/"
  fi
  echo "[RUN][remote] Executing target '${TARGET}' ..."
  ssh -o BatchMode=yes -o ConnectTimeout=10 "${REMOTE}" \
    "make -C ${REMOTE_DIR}/sim VEC_DIR=${REMOTE_DIR}/vectors ${TARGET}" \
    2>&1 | tee "${LOG_FILE}"
else
  echo "[RUN][local] Executing target '${TARGET}' ..."
  make -C "${SRC_DIR}/sim" VEC_DIR="${VEC_LOCAL}" BUILD_DIR="${SRC_DIR}/sim/build" "${TARGET}" \
    2>&1 | tee "${LOG_FILE}"
fi
echo "[DONE] Target '${TARGET}' finished. Log saved to ${LOG_FILE}"
