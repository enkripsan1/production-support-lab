#!/bin/bash
# Returns the practice server to a healthy state. Deletes the lab's test orders and empties the app's log. Your change to the code stays.
set -euo pipefail
[ -r /etc/practice-server ] || { echo "Stopped: this is not a practice server. Nothing was changed."; exit 1; }
systemctl stop lab-customers lab-connections 2>/dev/null || true
sed -i '/^DELIVERY=/d; /^LEAK_WARNING_MS=/d' /etc/order-app/settings.conf
echo "Stopping the shop. This can take up to 90 seconds. Don't close this window. If it closes, run reset again."
systemctl stop order-app; systemctl reset-failed order-app 2>/dev/null || true
: > /data/logs/order-app.log
cd /; runuser -u postgres -- psql -q -d orders -c 'TRUNCATE orders RESTART IDENTITY' -c 'CHECKPOINT'
systemctl start order-app
for _ in $(seq 60); do curl -fs -m 2 -o /dev/null http://127.0.0.1:8080/actuator/health && break; sleep 1; done
curl -fs -m 2 -o /dev/null http://127.0.0.1:8080/actuator/health || { echo "The app did not start. Run: systemctl status order-app"; exit 1; }
rm -f /run/lab-06.conf
echo "Healthy again. Start the incident with: sudo lab break 06"
