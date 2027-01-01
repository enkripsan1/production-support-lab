#!/bin/bash
# Returns the practice server to a healthy state. Deletes the lab's backups, its backup job and all test orders.
set -euo pipefail
[ -r /etc/practice-server ] || { echo "Stopped: this is not a practice server. Nothing was changed."; exit 1; }
systemctl is-active -q postgresql@18-main || systemctl start postgresql@18-main
rm -rf /var/backups/shop /opt/shop; rm -f /etc/cron.d/shop-backup /var/lib/node-exporter/shop-backup.prom* /opt/order-app/RELEASE-NOTES.txt /var/log/shop-backup.log
cd /; pg() { runuser -u postgres -- "$@"; }
pg dropdb --if-exists restore_test 2> /dev/null; pg dropdb --if-exists lab_check 2> /dev/null
pg psql -q -d orders -c 'TRUNCATE orders RESTART IDENTITY' -c 'DROP TABLE IF EXISTS loyalty_points' 2> /dev/null
if [ "$(pg psql -Atc "SELECT count(*) FROM pg_roles WHERE rolname = 'shopbackup'")" = 1 ]; then pg psql -q -d orders -c 'DROP OWNED BY shopbackup' -c 'DROP ROLE shopbackup'; fi
systemctl is-active -q order-app || systemctl start order-app
for _ in $(seq 60); do curl -fs -m 2 -o /dev/null http://127.0.0.1:8080/actuator/health && break; sleep 1; done
curl -fs -m 2 -o /dev/null http://127.0.0.1:8080/actuator/health || { echo "The app did not start. Run: systemctl status order-app"; exit 1; }
rm -f /run/lab-09.conf
echo "Healthy again. Start the incident with: sudo lab break 09"
