#!/bin/bash
# Returns the practice server to a healthy state. Puts the old web server settings back and deletes the lab's test orders.
set -euo pipefail
[ -r /etc/practice-server ] || { echo "Stopped: this is not a practice server. Nothing was changed."; exit 1; }
state=/var/lib/lab-05; conf=$(readlink -f /etc/nginx/sites-enabled/order-app)
systemctl stop lab-restart-05.timer 2>/dev/null || true
systemctl disable -q --now lab-customers-05 2>/dev/null || true
rm -f /etc/systemd/system/lab-customers-05.service; systemctl daemon-reload
if [ -f $state/order-app.before ]; then cp -p $state/order-app.before "$conf"; fi
nginx -t -q || { echo "The web server's settings still have a mistake. Run: sudo nginx -t"; exit 1; }
systemctl reset-failed nginx 2>/dev/null || true; systemctl enable -q nginx; systemctl restart nginx
rm -rf $state
systemctl is-active -q order-app || systemctl restart order-app
cd /; runuser -u postgres -- psql -q -d orders -c 'TRUNCATE orders RESTART IDENTITY' -c 'CHECKPOINT'
for _ in $(seq 60); do curl -fs -m 2 -o /dev/null http://127.0.0.1:8080/actuator/health && break; sleep 1; done
curl -fs -m 2 -o /dev/null http://127.0.0.1:8080/actuator/health || { echo "The app did not start. Run: systemctl status order-app"; exit 1; }
echo "Healthy again. Start the incident with: sudo lab break 05"
