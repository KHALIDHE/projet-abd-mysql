#!/usr/bin/env bash
# HOT FULL BACKUP
# Copies the whole database while MySQL keeps running (no downtime), with Percona XtraBackup.
# The copy is streamed, compressed and uploaded to MinIO without being stored locally:
#   xtrabackup --stream ──► gzip ──► mc pipe ──► MinIO  hot/chain-<time>/00-full-<time>.xbstream.gz
# It starts a new "chain": the next incremental backups are stored in the same folder.
source /opt/kanban-backup/common.sh

ts="$(timestamp)"
chain="chain-${ts}"
object="${STORE}/hot/${chain}/00-full-${ts}.xbstream.gz"

log HOT "Full backup of ${BACKUP_NODE} -> ${object}"
rm -rf "${STATE_DIR}/new" && mkdir -p "${STATE_DIR}/new"

# --extra-lsndir keeps a local copy of the backup's position (LSN) for the next incremental
xtrabackup --backup "${XB_CONN[@]}" \
  --stream=xbstream --target-dir=/tmp/xb --extra-lsndir="${STATE_DIR}/new" 2>/tmp/xtrabackup.log \
  | gzip \
  | mc pipe "${object}" >/dev/null \
  || { log ERROR "Full backup failed:"; tail -5 /tmp/xtrabackup.log; exit 1; }

# This backup becomes the base of the chain
rm -rf "${STATE_DIR}/last" && mv "${STATE_DIR}/new" "${STATE_DIR}/last"
echo "${chain}" > "${STATE_DIR}/chain"
echo 0 > "${STATE_DIR}/seq"
mc cp "${STATE_DIR}/last/xtrabackup_checkpoints" "${STORE}/hot/${chain}/00-full-${ts}.checkpoints" >/dev/null

size="$(mc stat --json "${object}" | sed -n 's/.*"size":\([0-9]*\).*/\1/p')"
log HOT "Done ($(( size / 1024 )) KiB compressed). $(grep -E '^to_lsn' "${STATE_DIR}/last/xtrabackup_checkpoints")"
