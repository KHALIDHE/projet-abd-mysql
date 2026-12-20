#!/usr/bin/env bash
# Runs the backups automatically, forever.
#   FULL_EVERY_MIN   hot full backup     (default 1440 = once a day)
#   INCR_EVERY_MIN   incremental backup  (default 60   = every hour)
#   COLD_EVERY_MIN   cold backup         (default 10080 = once a week)
#   RETENTION_DAYS   delete backups older than this (default 7)
source /opt/kanban-backup/common.sh

FULL_EVERY_MIN="${FULL_EVERY_MIN:-1440}"
INCR_EVERY_MIN="${INCR_EVERY_MIN:-60}"
COLD_EVERY_MIN="${COLD_EVERY_MIN:-10080}"
RETENTION_DAYS="${RETENTION_DAYS:-7}"

s3_setup
log SCHEDULE "Full every ${FULL_EVERY_MIN} min, incremental every ${INCR_EVERY_MIN} min, cold every ${COLD_EVERY_MIN} min, keep ${RETENTION_DAYS} days"

now_min() { echo $(( $(date +%s) / 60 )); }
last()    { cat "${STATE_DIR}/$1.time" 2>/dev/null || echo 0; }
mark()    { now_min > "${STATE_DIR}/$1.time"; }

# Wait until the node accepts connections (the cluster may still be starting)
until node_sql "SELECT 1" >/dev/null; do sleep 5; done

while true; do
  now="$(now_min)"
  if (( now - $(last full) >= FULL_EVERY_MIN )); then
    /opt/kanban-backup/backup-hot-full.sh && mark full && mark incr
    mc rm --recursive --force --older-than "${RETENTION_DAYS}d" "${STORE}/" >/dev/null 2>&1 || true
  elif (( now - $(last incr) >= INCR_EVERY_MIN )); then
    /opt/kanban-backup/backup-incremental.sh && mark incr
  fi
  if (( now - $(last cold) >= COLD_EVERY_MIN )); then
    /opt/kanban-backup/backup-cold.sh && mark cold
  fi
  sleep 60
done
