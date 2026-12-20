#!/usr/bin/env bash
# Shared settings and helpers for all backup scripts.
set -euo pipefail

# --- Which MySQL node is backed up ---
# Always the same node: incremental backups only make sense on top of a full backup of the SAME node.
BACKUP_NODE="${BACKUP_NODE:-mysql3}"                  # host name inside the Docker network
NODE_CONTAINER="${NODE_CONTAINER:-kanban-mysql3}"     # container name (for cold backups)
DATADIR="/var/lib/mysql"                              # that node's data volume, mounted read-only
DB_USER="${DB_USER:-kanban_backup}"                   # limited backup account (see db/init/03-security.sql)
DB_PASSWORD="${DB_PASSWORD:-KanbanBackup123!}"
RESTORE_ROOT_PASSWORD="${RESTORE_ROOT_PASSWORD:-Root123!}"   # root of a restored copy (restore-test)

# --- Where backups go: an S3-compatible bucket in MinIO ---
S3_ENDPOINT="${S3_ENDPOINT:-http://minio:9000}"
S3_ACCESS_KEY="${S3_ACCESS_KEY:-minioadmin}"
S3_SECRET_KEY="${S3_SECRET_KEY:-MinioAdmin123!}"
S3_BUCKET="${S3_BUCKET:-kanban-backups}"
STORE="store/${S3_BUCKET}"                            # "store" = mc alias for MinIO

# --- Local state: position (LSN) of the last backup, needed for the next incremental ---
STATE_DIR="/state"

log() { echo "$(date '+%Y-%m-%d %H:%M:%S') [$1] ${*:2}"; }

timestamp() { date '+%Y%m%d-%H%M%S'; }

# Connect mc to MinIO and create the bucket if needed (retries while MinIO starts)
s3_setup() {
  for _ in $(seq 1 30); do
    if mc alias set store "$S3_ENDPOINT" "$S3_ACCESS_KEY" "$S3_SECRET_KEY" >/dev/null 2>&1; then
      mc mb --ignore-existing "$STORE" >/dev/null
      return 0
    fi
    sleep 2
  done
  log ERROR "MinIO is not reachable at $S3_ENDPOINT"
  exit 1
}

# SQL on the backed-up node
node_sql() {
  mysql -h "$BACKUP_NODE" -u"$DB_USER" -p"$DB_PASSWORD" -N -s -e "$1" 2>/dev/null
}

# PRIMARY, SECONDARY, or empty if the node is not in the group
node_role() {
  node_sql "SELECT MEMBER_ROLE FROM performance_schema.replication_group_members
            WHERE MEMBER_HOST = '$BACKUP_NODE' AND MEMBER_STATE = 'ONLINE'" || true
}

# Common xtrabackup connection options
XB_CONN=(--host="$BACKUP_NODE" --user="$DB_USER" --password="$DB_PASSWORD" --datadir="$DATADIR")
