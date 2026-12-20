#!/usr/bin/env bash
# Lists every backup stored in MinIO.
source /opt/kanban-backup/common.sh
log LIST "Bucket ${S3_BUCKET}:"
mc ls --recursive "${STORE}" | grep -v '\.checkpoints$' || echo "(empty)"
