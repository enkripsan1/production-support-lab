#!/bin/bash
# Saves the shop's database every night. Started by cron: /etc/cron.d/shop-backup
day=${1:-$(date +%F)}
file=/var/backups/shop/orders-$day.sql.gz
pg_dump orders | gzip > "$file"
echo "Backup finished: $file"
