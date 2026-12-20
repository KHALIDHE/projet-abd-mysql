#!/usr/bin/env bash
# Entry point:  backup <command>
#   schedule        run backups automatically (default when the container starts)
#   full            hot full backup now
#   incremental     incremental backup now
#   cold            cold backup now
#   list            list backups in MinIO
#   restore-test    hot|cold: restore the latest backup into a temporary server and check it
source /opt/kanban-backup/common.sh
s3_setup

case "${1:-schedule}" in
  schedule)     exec /opt/kanban-backup/scheduler.sh ;;
  full)         exec /opt/kanban-backup/backup-hot-full.sh ;;
  incremental)  exec /opt/kanban-backup/backup-incremental.sh ;;
  cold)         exec /opt/kanban-backup/backup-cold.sh ;;
  list)         exec /opt/kanban-backup/list-backups.sh ;;
  restore-test) exec /opt/kanban-backup/restore-test.sh "${2:-hot}" ;;
  *) echo "Usage: backup schedule|full|incremental|cold|list|restore-test [hot|cold]"; exit 1 ;;
esac
