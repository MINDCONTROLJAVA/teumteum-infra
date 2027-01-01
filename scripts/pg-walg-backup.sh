#!/usr/bin/env bash
# PostgreSQL WAL-G Base Backup + 7-day retention cleanup + Slack failure alert.
# Target storage: Cloudflare R2 (configured inside pod env via Vault + VSO).

set -euo pipefail

NAMESPACE="${NAMESPACE:-teumteum}"
PG_POD="${PG_POD:-teumteum-postgresql-0}"
PG_CONTAINER="${PG_CONTAINER:-postgresql}"
PGDATA_DIR="${PGDATA_DIR:-/var/lib/postgresql/data/pgdata}"
RETENTION_FULL_COUNT="${RETENTION_FULL_COUNT:-7}"
SLACK_WEBHOOK_URL="${SLACK_WEBHOOK_URL:-}"
KUBECTL="${KUBECTL:-k3s kubectl}"

log() {
  printf '[%s] [pg-walg-backup] %s\n' "$(date '+%Y-%m-%d %H:%M:%S %Z')" "$*"
}

notify_slack() {
  local message="$1"
  if [[ -z "${SLACK_WEBHOOK_URL}" ]]; then
    log "SLACK_WEBHOOK_URL is not set; skipping Slack alert."
    return 0
  fi

  local payload
  payload=$(printf '{"text":":rotating_light: *teumteum PostgreSQL WAL-G Backup Failed*\nHost: `%s`\nDetail: %s"}' \
    "$(hostname)" "${message}")

  curl -fsS -X POST -H 'Content-type: application/json' \
    --data "${payload}" "${SLACK_WEBHOOK_URL}" >/dev/null || \
    log "WARNING: Failed to send Slack notification."
}

on_error() {
  local exit_code=$?
  local line_no=$1
  local err_msg="Backup failed at line ${line_no} (exit code ${exit_code})"
  log "ERROR: ${err_msg}"
  notify_slack "${err_msg}"
  exit "${exit_code}"
}

trap 'on_error ${LINENO}' ERR

log "Checking PostgreSQL pod readiness (${NAMESPACE}/${PG_POD})..."
${KUBECTL} -n "${NAMESPACE}" get pod "${PG_POD}" >/dev/null

log "Starting WAL-G base backup to Cloudflare R2..."
${KUBECTL} -n "${NAMESPACE}" exec "${PG_POD}" -c "${PG_CONTAINER}" -- \
  wal-g backup-push "${PGDATA_DIR}"

log "Applying retention policy (retain latest ${RETENTION_FULL_COUNT} full backups)..."
${KUBECTL} -n "${NAMESPACE}" exec "${PG_POD}" -c "${PG_CONTAINER}" -- \
  wal-g delete retain FULL "${RETENTION_FULL_COUNT}" --confirm

log "Current WAL-G backup inventory:"
${KUBECTL} -n "${NAMESPACE}" exec "${PG_POD}" -c "${PG_CONTAINER}" -- \
  wal-g backup-list

log "WAL-G base backup and retention cleanup completed successfully."
