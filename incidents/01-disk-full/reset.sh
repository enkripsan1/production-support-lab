#!/bin/bash
# Returns the practice server to a healthy state. Deletes the lab's test orders.
set -euo pipefail
[ -r /etc/practice-server ] || { echo "Stopped: this is not a practice server. Nothing was changed."; exit 1; }
mountpoint -q /data || { echo "Stopped: /data is not a separate disk."; exit 1; }
systemctl stop lab-customers 2>/dev/null || true
systemctl stop order-app
rm -f /data/alert-test.img   # made by the alert test in the lesson
if [ -f /data/logs/order-app.log ]; then truncate -s 0 /data/logs/order-app.log; fi
sed -i 's/^LOG_LEVEL=.*/LOG_LEVEL=info/' /etc/order-app/settings.conf
if [ -f /etc/logrotate.d/order-app ]; then mv -f /etc/logrotate.d/order-app /var/tmp/order-app.logrotate.old; fi
systemctl is-active -q postgresql@18-main || systemctl restart postgresql@18-main
cd /; for _ in $(seq 30); do runuser -u postgres -- pg_isready -q && break; sleep 1; done
runuser -u postgres -- psql -q -d orders -c 'TRUNCATE orders RESTART IDENTITY' -c 'CHECKPOINT'
systemctl start order-app
for _ in $(seq 60); do curl -fs -m 2 -o /dev/null http://127.0.0.1:8080/actuator/health && break; sleep 1; done
df -h /data
echo "Healthy again. Start the incident with: sudo lab break 01"
