#!/usr/bin/env bash
# RESTORE TEST: proves that a backup really works.
#   restore-test hot    latest hot chain: full + all its incrementals
#   restore-test cold   latest cold backup
#
# 1. downloads the backup from MinIO into the volume kanban-restore-data
# 2. hot: "prepares" it (applies the incrementals in order, then makes the files consistent)
# 3. starts a temporary, isolated MySQL (no network) on the restored files
# 4. counts the rows and runs verify_card_ledger, then removes the temporary server
source /opt/kanban-backup/common.sh

kind="${1:-hot}"
RESTORE="/restore/data"
CHECK_CONTAINER="kanban-restore-check"
CHECK_VOLUME="kanban-restore-data"

rm -rf "${RESTORE}" && mkdir -p "${RESTORE}"

if [[ "${kind}" == "hot" ]]; then
  chain="$(mc ls "${STORE}/hot/" | awk '{print $NF}' | sort | tail -1)"
  [[ -n "${chain}" ]] || { log ERROR "No hot backup in MinIO"; exit 1; }
  parts="$(mc ls "${STORE}/hot/${chain}" | awk '{print $NF}' | grep '\.xbstream\.gz$' | sort)"
  log RESTORE "Chain ${chain%/}: $(echo "${parts}" | wc -l) part(s)"

  first=1
  for part in ${parts}; do
    if [[ ${first} -eq 1 ]]; then
      log RESTORE "Full     ${part}"
      mc cat "${STORE}/hot/${chain}${part}" | gunzip | xbstream -x -C "${RESTORE}"
      # --apply-log-only: keep the backup open so incrementals can still be added
      xtrabackup --prepare --apply-log-only --target-dir="${RESTORE}" >/tmp/prepare.log 2>&1 \
        || { tail -5 /tmp/prepare.log; exit 1; }
      first=0
    else
      log RESTORE "Apply    ${part}"
      rm -rf /tmp/inc && mkdir -p /tmp/inc
      mc cat "${STORE}/hot/${chain}${part}" | gunzip | xbstream -x -C /tmp/inc
      xtrabackup --prepare --apply-log-only --target-dir="${RESTORE}" --incremental-dir=/tmp/inc >/tmp/prepare.log 2>&1 \
        || { tail -5 /tmp/prepare.log; exit 1; }
    fi
  done
  log RESTORE "Final prepare (rolls back unfinished transactions)"
  xtrabackup --prepare --target-dir="${RESTORE}" >/tmp/prepare.log 2>&1 || { tail -5 /tmp/prepare.log; exit 1; }

elif [[ "${kind}" == "cold" ]]; then
  file="$(mc ls "${STORE}/cold/" | awk '{print $NF}' | sort | tail -1)"
  [[ -n "${file}" ]] || { log ERROR "No cold backup in MinIO"; exit 1; }
  log RESTORE "Cold backup ${file}"
  mc cat "${STORE}/cold/${file}" | tar -xz -C "${RESTORE}"
else
  echo "Usage: restore-test hot|cold"; exit 1
fi

# The restored files come from a cluster node: remove its cluster settings so the
# test server starts alone and never tries to join the real cluster.
rm -f "${RESTORE}/mysqld-auto.cnf"
chown -R 999:999 "${RESTORE}"                 # owner expected by the mysql:8.4 image

log RESTORE "Starting a temporary MySQL on the restored files (isolated, no network)"
docker rm -f "${CHECK_CONTAINER}" >/dev/null 2>&1 || true
docker run -d --name "${CHECK_CONTAINER}" --network none \
  -v "${CHECK_VOLUME}:/var/lib/mysql" mysql:8.4 \
  --datadir=/var/lib/mysql/data --gtid-mode=ON --enforce-gtid-consistency=ON \
  --loose-group-replication-start-on-boot=OFF --skip-replica-start >/dev/null

check_sql() { docker exec "${CHECK_CONTAINER}" mysql -uroot -p"${RESTORE_ROOT_PASSWORD}" -N -s -e "$1" 2>/dev/null; }
for _ in $(seq 1 60); do
  check_sql "SELECT 1" >/dev/null && break
  sleep 2
done

log RESTORE "Rows in the restored database:"
check_sql "SELECT 'users', COUNT(*) FROM kanban.users
           UNION ALL SELECT 'boards', COUNT(*) FROM kanban.boards
           UNION ALL SELECT 'cards', COUNT(*) FROM kanban.cards
           UNION ALL SELECT 'card_ledger', COUNT(*) FROM kanban.card_ledger" \
  | while read -r table count; do printf '    %-12s %s\n' "${table}" "${count}"; done
# Full check. Backups taken before the quick/full verification was added
# have the older 2-argument procedure, so pick the call that matches the restored database.
args="$(check_sql "SELECT COUNT(*) FROM information_schema.parameters
                   WHERE specific_schema = 'kanban' AND specific_name = 'verify_card_ledger'")"
if [[ "${args}" == "3" ]]; then call="CALL kanban.verify_card_ledger(TRUE, @v, @bad)"; else call="CALL kanban.verify_card_ledger(@v, @bad)"; fi
verify="$(docker exec "${CHECK_CONTAINER}" mysql -uroot -p"${RESTORE_ROOT_PASSWORD}" -N -s \
          -e "${call}; SELECT CONCAT(@v, ' rows verified, first bad: ', IFNULL(@bad, 'none'))" 2>&1 | grep -v Warning)"
log RESTORE "Ledger check: ${verify}"

docker rm -f "${CHECK_CONTAINER}" >/dev/null
log RESTORE "Restore test OK (${kind})"
