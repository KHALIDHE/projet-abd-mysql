# Backup tool: Percona XtraBackup (hot + incremental physical backups of MySQL)
# + MinIO client (upload to S3) + Docker CLI (stop/start a node for cold backups)
FROM chainguard/minio-client:latest AS mc
FROM docker:cli AS dockercli

FROM percona/percona-xtrabackup:8.4
USER root
COPY --from=mc        /usr/bin/mc               /usr/local/bin/mc
COPY --from=dockercli /usr/local/bin/docker     /usr/local/bin/docker
# Not /backup: the base image declares /backup as a VOLUME, which would keep old copies of the scripts
COPY scripts/ /opt/kanban-backup/
RUN chmod +x /opt/kanban-backup/*.sh && ln -s /opt/kanban-backup/backup.sh /usr/local/bin/backup
ENTRYPOINT ["/opt/kanban-backup/backup.sh"]
CMD ["schedule"]
