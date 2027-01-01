#!/usr/bin/env bash
# Node & k3s cluster healthcheck script (disk, memory, pod states, /healthz endpoint).

set -euo pipefail

DISK_THRESHOLD_PCT="${DISK_THRESHOLD_PCT:-85}"
MEM_MIN_AVAIL_MB="${MEM_MIN_AVAIL_MB:-300}"
HEALTHZ_URL="${HEALTHZ_URL:-http://127.0.0.1/healthz}"
HEALTHZ_HOST_HEADER="${HEALTHZ_HOST_HEADER:-api.example.com}"
KUBECTL="${KUBECTL:-k3s kubectl}"
SLACK_WEBHOOK_URL="${SLACK_WEBHOOK_URL:-}"

FAILURES=()

log() {
  printf '[%s] [healthcheck] %s\n' "$(date '+%Y-%m-%d %H:%M:%S %Z')" "$*"
}

record_failure() {
  log "FAIL: $*"
  FAILURES+=("$*")
}

# 1. Disk usage check
DISK_USED_PCT=$(df -P / | awk 'NR==2 {gsub("%",""); print $5}')
log "Root disk usage: ${DISK_USED_PCT}% (threshold: ${DISK_THRESHOLD_PCT}%)"
if [[ "${DISK_USED_PCT}" -ge "${DISK_THRESHOLD_PCT}" ]]; then
  record_failure "Disk usage ${DISK_USED_PCT}% >= ${DISK_THRESHOLD_PCT}%"
fi

# 2. Available memory check (Linux /proc/meminfo)
if [[ -r /proc/meminfo ]]; then
  MEM_AVAIL_KB=$(awk '/MemAvailable:/ {print $2}' /proc/meminfo)
  MEM_AVAIL_MB=$((MEM_AVAIL_KB / 1024))
  log "Available memory: ${MEM_AVAIL_MB} MiB (minimum: ${MEM_MIN_AVAIL_MB} MiB)"
  if [[ "${MEM_AVAIL_MB}" -lt "${MEM_MIN_AVAIL_MB}" ]]; then
    record_failure "Available memory ${MEM_AVAIL_MB} MiB < ${MEM_MIN_AVAIL_MB} MiB"
  fi
fi

# 3. Kubernetes pod status check
if command -v k3s >/dev/null 2>&1 || command -v kubectl >/dev/null 2>&1; then
  UNHEALTHY_PODS=$(${KUBECTL} get pods -A --no-headers 2>/dev/null | \
    awk '$4 !~ /^(Running|Completed|Succeeded)$/ {print $1"/"$2" ("$4")"}' || true)
  if [[ -n "${UNHEALTHY_PODS}" ]]; then
    record_failure "Unhealthy pods detected: ${UNHEALTHY_PODS//$'\n'/, }"
  else
    log "All pods across namespaces are Running/Completed."
  fi
else
  log "kubectl/k3s not found; skipping Kubernetes pod check."
fi

# 4. API /healthz endpoint check
HTTP_CODE=$(curl -sS -o /dev/null -w '%{http_code}' \
  --max-time 5 \
  -H "Host: ${HEALTHZ_HOST_HEADER}" \
  "${HEALTHZ_URL}" || echo "000")
log "GET ${HEALTHZ_URL} (Host: ${HEALTHZ_HOST_HEADER}) -> HTTP ${HTTP_CODE}"
if [[ "${HTTP_CODE}" != "200" ]]; then
  record_failure "Healthz check failed (HTTP ${HTTP_CODE}) for ${HEALTHZ_URL}"
fi

if [[ "${#FAILURES[@]}" -gt 0 ]]; then
  SUMMARY=$(printf '%s; ' "${FAILURES[@]}")
  if [[ -n "${SLACK_WEBHOOK_URL}" ]]; then
    PAYLOAD=$(printf '{"text":":warning: *teumteum Healthcheck Alert* (`%s`)\n%s"}' "$(hostname)" "${SUMMARY}")
    curl -fsS -X POST -H 'Content-type: application/json' \
      --data "${PAYLOAD}" "${SLACK_WEBHOOK_URL}" >/dev/null || true
  fi
  exit 1
fi

log "All health checks passed."
