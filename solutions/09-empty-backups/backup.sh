#!/bin/bash
# Saves the shop's database every night. Started by cron: /etc/cron.d/shop-backup
set -euo pipefail                          # stop at the first error, also inside a pipe
umask 077                                  # only this user can open the new files: they hold all customer data
day=${1:-$(date +%F)}
file=/var/backups/shop/orders-$day.sql.gz
echo "$(date -u '+%F %T') UTC: backup started"
trap 'echo "$(date -u "+%F %T") UTC: BACKUP FAILED"' ERR
trap 'rm -f "$file.part"' EXIT             # never leave an unfinished file behind
pg_dump orders | gzip > "$file.part"       # not finished yet, so it doesn't get the real name
gunzip -c "$file.part" | tail -n 5 | grep -q 'PostgreSQL database dump complete'
mv "$file.part" "$file"
# Tell the monitoring when the last good backup was made
metric=/var/lib/node-exporter/shop-backup.prom
echo "shop_backup_last_success_timestamp_seconds $(date +%s)" > "$metric.part"
chmod 644 "$metric.part"                   # the monitoring must be able to read this one
mv "$metric.part" "$metric"
echo "$(date -u '+%F %T') UTC: backup finished: $file, $(stat -c %s "$file") bytes"
