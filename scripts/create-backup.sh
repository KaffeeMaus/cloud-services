#!/bin/bash

# 1. Namen dynamisch generieren (z.B. colanode-backup-20231027-143000)
BACKUP_NAME="colanode-backup-1"
echo "Starte Backup: $BACKUP_NAME"

# 2. Backup erstellen und warten bis fertig
velero backup create $BACKUP_NAME --include-namespaces colanode --wait

# 3. Status prüfen (ohne echo!)
echo "------------------------------------------------"
echo "STATUS CHECK:"
velero backup describe $BACKUP_NAME --details | grep "Phase"

# 4. Volumes prüfen (ohne echo!)
echo "------------------------------------------------"
echo "VOLUME CHECK:"
velero backup describe $BACKUP_NAME --details | grep "Pod Volume Backups" -A 5