#!/bin/bash
# Returns the practice server to a healthy state. Deletes the lab's test orders.
set -euo pipefail
[ -r /etc/practice-server ] || { echo "Stopped: this is not a practice server. Nothing was changed."; exit 1; }
systemctl stop lab-customers 2>/dev/null || true
systemctl stop order-app
if [ -w /sys/kernel/mm/lru_gen/min_ttl_ms ]; then echo 0 > /sys/kernel/mm/lru_gen/min_ttl_ms; fi
rm -f /etc/systemd/system/order-app.service.d/{memory,override}.conf /run/lab-03.conf   # override.conf: made by systemctl edit
rm -rf /etc/systemd/system.control/order-app.service.d                               # made by systemctl set-property
rmdir /etc/systemd/system/order-app.service.d 2>/dev/null || true
systemctl daemon-reload; systemctl reset-failed order-app 2>/dev/null || true
sed -i '/^RECEIPTS=/d' /etc/order-app/settings.conf
systemctl is-active -q postgresql@18-main || systemctl restart postgresql@18-main
cd /; for _ in $(seq 60); do runuser -u postgres -- pg_isready -q && break; sleep 1; done
runuser -u postgres -- psql -q -d orders -c 'TRUNCATE orders RESTART IDENTITY' -c 'CHECKPOINT'
systemctl start order-app
for _ in $(seq 60); do curl -fs -m 2 -o /dev/null http://127.0.0.1:8080/actuator/health && break; sleep 1; done
curl -fs -m 2 -o /dev/null http://127.0.0.1:8080/actuator/health || { echo "The app did not start. Run: systemctl status order-app"; exit 1; }
free -h
echo "Healthy again. Start the incident with: sudo lab break 03"
