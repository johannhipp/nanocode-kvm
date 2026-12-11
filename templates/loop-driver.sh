#!/usr/bin/env bash
set -euo pipefail
umask 077

# Generic multi-pass driver for long-running (>90m) tasks inside /workspace/projects/<slug>.
# Reuses a single durable nanocode session ID across passes via `nanocode-task --resume`.
#
# Usage (inside tmux in /workspace/projects/<slug>):
#   ./loop-driver.sh [nanocode-options...]
#
# Environment knobs:
#   MAX_PASSES=6           Stop after this many passes (0 = unlimited until STOP file or deadline)
#   DEADLINE_EPOCH=0       Optional Unix timestamp after which no new pass starts
#   SLEEP_BETWEEN=10       Seconds to wait between passes
#   STOP_FILE=./STOP       Touch this file to stop gracefully after the current pass
#   SESSION_FILE=./.session_id
#
# Model/provider/thinking flags are completely agnostic—pass any nanocode flags directly, e.g.:
#   MAX_PASSES=4 ./loop-driver.sh --working-state-budget 48000
#   MAX_PASSES=4 ./loop-driver.sh -m <model> -t high

MAX_PASSES="${MAX_PASSES:-6}"
DEADLINE_EPOCH="${DEADLINE_EPOCH:-0}"
SLEEP_BETWEEN="${SLEEP_BETWEEN:-10}"
STOP_FILE="${STOP_FILE:-./STOP}"
SESSION_FILE="${SESSION_FILE:-./.session_id}"
DRIVER_LOG="${DRIVER_LOG:-./driver.log}"

extra_args=("$@")

log() {
  printf '[%s] %s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$*" | tee -a "${DRIVER_LOG}"
}

if [[ ! -f BRIEF.md ]]; then
  echo "Missing BRIEF.md in $(pwd)." >&2
  exit 2
fi

pass=0
while :; do
  if [[ -f "${STOP_FILE}" ]]; then
    log "STOP file detected (${STOP_FILE}); exiting cleanly."
    break
  fi

  if (( DEADLINE_EPOCH > 0 )) && (( $(date +%s) >= DEADLINE_EPOCH )); then
    log "Deadline reached (${DEADLINE_EPOCH}); exiting cleanly."
    break
  fi

  pass=$(( pass + 1 ))
  if (( MAX_PASSES > 0 && pass > MAX_PASSES )); then
    log "Reached MAX_PASSES=${MAX_PASSES}; exiting cleanly."
    break
  fi

  sid=""
  if [[ -f "${SESSION_FILE}" ]]; then
    sid="$(tr -d '[:space:]' < "${SESSION_FILE}")"
  fi

  pass_err="./pass-${pass}.err"
  pass_out="./pass-${pass}.out"

  if [[ -z "${sid}" ]]; then
    prompt="Read BRIEF.md. Execute pass ${pass}, checkpoint evidence and next steps to NOTES.md, and start REPORT.md."
    log "Starting pass ${pass} (fresh session)"
    nanocode-task "${extra_args[@]}" "${prompt}" >"${pass_out}" 2>"${pass_err}" || log "Pass ${pass} exited non-zero ($?)"
    new_sid="$(grep -m1 '^session ' "${pass_err}" | awk '{print $2}' || true)"
    if [[ -n "${new_sid}" ]]; then
      printf '%s\n' "${new_sid}" > "${SESSION_FILE}"
      log "Captured durable session ID: ${new_sid}"
    fi
  else
    prompt="Continue pass ${pass} from BRIEF.md and NOTES.md. Cross-check open claims, verify changes, update NOTES.md, and refine REPORT.md. If the stop condition in BRIEF.md is satisfied, create ${STOP_FILE}."
    log "Starting pass ${pass} (resuming session ${sid})"
    nanocode-task --resume "${sid}" "${extra_args[@]}" "${prompt}" >"${pass_out}" 2>"${pass_err}" || log "Pass ${pass} exited non-zero ($?)"
  fi

  log "Finished pass ${pass}"
  sleep "${SLEEP_BETWEEN}"
done
