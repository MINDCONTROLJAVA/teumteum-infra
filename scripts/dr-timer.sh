#!/usr/bin/env bash
# Cold DR Drill RTO Timer
# Tracks elapsed time per DR recovery phase and compares total RTO against the 30-minute target.
#
# Usage:
#   ./scripts/dr-timer.sh start
#   ./scripts/dr-timer.sh lap "terraform-apply"
#   ./scripts/dr-timer.sh lap "ansible-bootstrap"
#   ./scripts/dr-timer.sh lap "vault-unseal"
#   ./scripts/dr-timer.sh lap "pg-walg-pitr"
#   ./scripts/dr-timer.sh lap "dns-failover"
#   ./scripts/dr-timer.sh stop
#   ./scripts/dr-timer.sh status
#   ./scripts/dr-timer.sh reset

set -euo pipefail

STATE_FILE="${DR_TIMER_STATE_FILE:-.dr-timer.state}"
TARGET_RTO_SECONDS="${TARGET_RTO_SECONDS:-1800}" # 30 minutes

format_duration() {
  local total_sec=$1
  local mins=$((total_sec / 60))
  local secs=$((total_sec % 60))
  printf '%02dm %02ds (%ds)' "${mins}" "${secs}" "${total_sec}"
}

usage() {
  echo "Usage: $0 {start|lap <stage-name>|stop|status|reset}"
  exit 1
}

cmd="${1:-}"
case "${cmd}" in
  start)
    NOW=$(date +%s)
    NOW_ISO=$(date '+%Y-%m-%d %H:%M:%S %Z')
    printf 'START|%s|%s\n' "${NOW}" "${NOW_ISO}" > "${STATE_FILE}"
    echo "[DR TIMER] Started at ${NOW_ISO} (Target RTO: $(format_duration "${TARGET_RTO_SECONDS}"))"
    ;;

  lap)
    STAGE="${2:-unnamed-stage}"
    if [[ ! -f "${STATE_FILE}" ]]; then
      echo "ERROR: Timer not started. Run '$0 start' first." >&2
      exit 1
    fi
    NOW=$(date +%s)
    NOW_ISO=$(date '+%Y-%m-%d %H:%M:%S %Z')
    START_TS=$(awk -F'|' 'NR==1 {print $2}' "${STATE_FILE}")
    LAST_TS=$(awk -F'|' 'END {print $2}' "${STATE_FILE}")
    STEP_ELAPSED=$((NOW - LAST_TS))
    TOTAL_ELAPSED=$((NOW - START_TS))
    printf 'LAP|%s|%s|%s|%s\n' "${NOW}" "${NOW_ISO}" "${STAGE}" "${STEP_ELAPSED}" >> "${STATE_FILE}"
    printf '[DR TIMER] Stage %-22s | Step: %-16s | Cumulative: %s\n' \
      "${STAGE}" "$(format_duration "${STEP_ELAPSED}")" "$(format_duration "${TOTAL_ELAPSED}")"
    ;;

  stop)
    if [[ ! -f "${STATE_FILE}" ]]; then
      echo "ERROR: Timer not started." >&2
      exit 1
    fi
    NOW=$(date +%s)
    NOW_ISO=$(date '+%Y-%m-%d %H:%M:%S %Z')
    START_TS=$(awk -F'|' 'NR==1 {print $2}' "${STATE_FILE}")
    LAST_TS=$(awk -F'|' 'END {print $2}' "${STATE_FILE}")
    STEP_ELAPSED=$((NOW - LAST_TS))
    TOTAL_ELAPSED=$((NOW - START_TS))
    printf 'STOP|%s|%s|complete|%s\n' "${NOW}" "${NOW_ISO}" "${STEP_ELAPSED}" >> "${STATE_FILE}"

    echo "============================================================"
    echo " Cold DR Drill RTO Summary"
    echo "============================================================"
    awk -F'|' '
      $1 == "START" { printf "  Start Time : %s\n", $3 }
      $1 == "LAP"   { printf "  - %-22s : %dm %02ds\n", $4, int($5/60), $5%60 }
      $1 == "STOP"  { printf "  End Time   : %s\n", $3 }
    ' "${STATE_FILE}"
    echo "------------------------------------------------------------"
    echo "  Total RTO  : $(format_duration "${TOTAL_ELAPSED}")"
    echo "  Target RTO : $(format_duration "${TARGET_RTO_SECONDS}")"
    if [[ "${TOTAL_ELAPSED}" -le "${TARGET_RTO_SECONDS}" ]]; then
      echo "  Result     : PASS (within RTO target)"
    else
      echo "  Result     : EXCEEDED RTO TARGET"
    fi
    echo "============================================================"
    ;;

  status)
    if [[ ! -f "${STATE_FILE}" ]]; then
      echo "No active DR timer."
      exit 0
    fi
    START_TS=$(awk -F'|' 'NR==1 {print $2}' "${STATE_FILE}")
    NOW=$(date +%s)
    echo "Elapsed since start: $(format_duration $((NOW - START_TS)))"
    cat "${STATE_FILE}"
    ;;

  reset)
    rm -f "${STATE_FILE}"
    echo "[DR TIMER] State cleared."
    ;;

  *)
    usage
    ;;
esac
