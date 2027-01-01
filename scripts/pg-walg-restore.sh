#!/usr/bin/env bash
# PostgreSQL WAL-G Point-In-Time Recovery (PITR) from Cloudflare R2.
# Intended for AWS Cold DR failover inside Private EC2 (k3s node).
#
# Usage:
#   ./pg-walg-restore.sh --confirm
#   TARGET_TIME="2027-01-01 12:00:00+09" ./pg-walg-restore.sh --confirm

set -euo pipefail

NAMESPACE="${NAMESPACE:-teumteum}"
RELEASE_NAME="${RELEASE_NAME:-teumteum}"
PG_STS="${PG_STS:-${RELEASE_NAME}-postgresql}"
API_DEPLOY="${API_DEPLOY:-${RELEASE_NAME}-api}"
PG_PVC="${PG_PVC:-pgdata-${PG_STS}-0}"
PG_SECRET="${PG_SECRET:-teumteum-pg-walg-secrets}"
RESTORE_IMAGE="${RESTORE_IMAGE:-ghcr.io/<GITHUB_OWNER>/pgvector-walg:pg16-arm64}"
BACKUP_NAME="${BACKUP_NAME:-LATEST}"
TARGET_TIME="${TARGET_TIME:-}"
KUBECTL="${KUBECTL:-k3s kubectl}"
CONFIRM="${1:-}"

log() {
  printf '[%s] [pg-walg-restore] %s\n' "$(date '+%Y-%m-%d %H:%M:%S %Z')" "$*"
}

if [[ "${CONFIRM}" != "--confirm" ]]; then
  echo "WARNING: This script overwrites PGDATA on PVC '${PG_PVC}' in namespace '${NAMESPACE}'."
  echo "Re-run with '--confirm' to proceed:"
  echo "  $0 --confirm"
  exit 1
fi

log "1/6 Scaling down API (${API_DEPLOY}) and PostgreSQL (${PG_STS})..."
${KUBECTL} -n "${NAMESPACE}" scale deployment "${API_DEPLOY}" --replicas=0 || true
${KUBECTL} -n "${NAMESPACE}" scale statefulset "${PG_STS}" --replicas=0
${KUBECTL} -n "${NAMESPACE}" wait --for=delete "pod/${PG_STS}-0" --timeout=120s || true

log "2/6 Launching ephemeral ARM64 WAL-G restore pod against PVC '${PG_PVC}'..."
RESTORE_POD="pg-walg-restore-tmp"
${KUBECTL} -n "${NAMESPACE}" delete pod "${RESTORE_POD}" --ignore-not-found=true

RECOVERY_CONF="restore_command = 'wal-g wal-fetch %f %p'\nrecovery_target_action = 'promote'\n"
if [[ -n "${TARGET_TIME}" ]]; then
  RECOVERY_CONF+="recovery_target_time = '${TARGET_TIME}'\n"
else
  RECOVERY_CONF+="recovery_target = 'immediate'\n"
fi

cat <<EOF | ${KUBECTL} -n "${NAMESPACE}" apply -f -
apiVersion: v1
kind: Pod
metadata:
  name: ${RESTORE_POD}
spec:
  restartPolicy: Never
  nodeSelector:
    kubernetes.io/arch: arm64
  containers:
    - name: restore
      image: ${RESTORE_IMAGE}
      command:
        - /bin/bash
        - -ec
        - |
          set -euo pipefail
          PGDATA=/var/lib/postgresql/data/pgdata
          rm -rf "\${PGDATA}"
          mkdir -p "\${PGDATA}"
          wal-g backup-fetch "\${PGDATA}" "${BACKUP_NAME}"
          printf "%b" "${RECOVERY_CONF}" >> "\${PGDATA}/postgresql.auto.conf"
          touch "\${PGDATA}/recovery.signal"
          chown -R postgres:postgres /var/lib/postgresql/data
          chmod 0700 "\${PGDATA}"
          echo "WAL-G backup-fetch and recovery.signal completed."
      envFrom:
        - secretRef:
            name: ${PG_SECRET}
      resources:
        requests:
          cpu: 100m
          memory: 256Mi
        limits:
          cpu: 500m
          memory: 512Mi
      volumeMounts:
        - name: pgdata
          mountPath: /var/lib/postgresql/data
  volumes:
    - name: pgdata
      persistentVolumeClaim:
        claimName: ${PG_PVC}
EOF

log "3/6 Waiting for restore pod completion..."
${KUBECTL} -n "${NAMESPACE}" wait --for=condition=Ready "pod/${RESTORE_POD}" --timeout=120s || true
while true; do
  PHASE=$(${KUBECTL} -n "${NAMESPACE}" get pod "${RESTORE_POD}" -o jsonpath='{.status.phase}')
  if [[ "${PHASE}" == "Succeeded" ]]; then
    ${KUBECTL} -n "${NAMESPACE}" logs "${RESTORE_POD}"
    break
  elif [[ "${PHASE}" == "Failed" ]]; then
    ${KUBECTL} -n "${NAMESPACE}" logs "${RESTORE_POD}" || true
    log "ERROR: WAL-G restore pod failed."
    exit 1
  fi
  sleep 3
done

log "4/6 Cleaning up ephemeral restore pod..."
${KUBECTL} -n "${NAMESPACE}" delete pod "${RESTORE_POD}"

log "5/6 Scaling PostgreSQL (${PG_STS}) back up and waiting for WAL replay + promotion..."
${KUBECTL} -n "${NAMESPACE}" scale statefulset "${PG_STS}" --replicas=1
${KUBECTL} -n "${NAMESPACE}" rollout status statefulset "${PG_STS}" --timeout=300s

log "6/6 Scaling API (${API_DEPLOY}) back up..."
${KUBECTL} -n "${NAMESPACE}" scale deployment "${API_DEPLOY}" --replicas=1
${KUBECTL} -n "${NAMESPACE}" rollout status deployment "${API_DEPLOY}" --timeout=180s

log "PostgreSQL PITR restore complete. Verify data integrity before switching Cloudflare DNS."
