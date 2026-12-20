#!/usr/bin/env bash
# INCREMENTAL BACKUP (also hot: MySQL keeps running)
# Copies only the pages changed since the previous backup of the chain (full or incremental),
# using its position (LSN) saved in /state/last. Much smaller and faster than a full backup.
#   MinIO  hot/chain-<time>/01-inc-<time>.xbstream.gz, 02-inc-..., ...
source /opt/kanban-backup/common.sh

if [[ ! -f "${STATE_DIR}/last/xtrabackup_checkpoints" || ! -f "${STATE_DIR}/chain" ]]; then
  log INCR "No full backup yet: taking a full backup first"
  exec /opt/kanban-backup/backup-hot-full.sh
fi

ts="$(timestamp)"
chain="$(cat "${STATE_DIR}/chain")"
seq=$(( $(cat "${STATE_DIR}/seq") + 1 ))
object="${STORE}/hot/${chain}/$(printf '%02d' "${seq}")-inc-${ts}.xbstream.gz"
from_lsn="$(sed -n 's/^to_lsn = //p' "${STATE_DIR}/last/xtrabackup_checkpoints")"

log INCR "Incremental backup #${seq} of ${BACKUP_NODE} since LSN ${from_lsn} -> ${object}"
rm -rf "${STATE_DIR}/new" && mkdir -p "${STATE_DIR}/new"

xtrabackup --backup "${XB_CONN[@]}" \
  --incremental-basedir="${STATE_DIR}/last" \
  --stream=xbstream --target-dir=/tmp/xb --extra-lsndir="${STATE_DIR}/new" 2>/tmp/xtrabackup.log \
  | gzip \
  | mc pipe "${object}" >/dev/null \
  || { log ERROR "Incremental backup failed:"; tail -5 /tmp/xtrabackup.log; exit 1; }

rm -rf "${STATE_DIR}/last" && mv "${STATE_DIR}/new" "${STATE_DIR}/last"
echo "${seq}" > "${STATE_DIR}/seq"

size="$(mc stat --json "${object}" | sed -n 's/.*"size":\([0-9]*\).*/\1/p')"
log INCR "Done ($(( size / 1024 )) KiB compressed). $(grep -E '^to_lsn' "${STATE_DIR}/last/xtrabackup_checkpoints")"
