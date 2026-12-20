#!/usr/bin/env bash
# COLD BACKUP
# Stops one node, copies its data files as they are on disk, then starts it again.
# Thanks to the cluster, the app keeps working: the 2 other nodes stay online,
# and the stopped node catches up automatically when it comes back.
#   MinIO  cold/cold-<time>.tar.gz
source /opt/kanban-backup/common.sh

role="$(node_role)"
if [[ "${role}" == "PRIMARY" && "${FORCE:-no}" != "yes" ]]; then
  log COLD "${BACKUP_NODE} is the PRIMARY right now: skipping, to avoid a failover. (FORCE=yes to do it anyway)"
  exit 0
fi

ts="$(timestamp)"
object="${STORE}/cold/cold-${ts}.tar.gz"

# Whatever happens below, start the node again
restart_node() { docker start "${NODE_CONTAINER}" >/dev/null 2>&1 || true; }
trap restart_node EXIT

log COLD "Stopping ${NODE_CONTAINER} (role: ${role:-not in group})"
docker stop "${NODE_CONTAINER}" >/dev/null

log COLD "Copying ${DATADIR} -> ${object}"
tar -C "${DATADIR}" -czf - . | mc pipe "${object}" >/dev/null

log COLD "Starting ${NODE_CONTAINER} again"
restart_node
trap - EXIT

# Wait until the node is back in the group
for _ in $(seq 1 60); do
  if [[ "$(node_role)" == "SECONDARY" || "$(node_role)" == "PRIMARY" ]]; then
    size="$(mc stat --json "${object}" | sed -n 's/.*"size":\([0-9]*\).*/\1/p')"
    log COLD "Done ($(( size / 1024 / 1024 )) MiB). ${BACKUP_NODE} is back ONLINE in the cluster."
    exit 0
  fi
  sleep 3
done
log ERROR "${BACKUP_NODE} did not rejoin the cluster within 3 minutes (check: cluster/status.js)"
exit 1
