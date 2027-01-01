#!/bin/bash
# Returns the practice server to a healthy state. Deletes the lab's test orders and empties the app's log.
# Takes the broken version away. Your own corrected version stays live.
set -euo pipefail
[ -r /etc/practice-server ] || { echo "Stopped: this is not a practice server. Nothing was changed."; exit 1; }
live=/opt/order-app/order-app.jar; keep=/opt/lab/release-08
systemctl stop lab-customers 2>/dev/null || true
echo "Stopping the shop. This can take up to 90 seconds. Don't close this window. If it closes, run reset again."
systemctl stop order-app; systemctl reset-failed order-app 2>/dev/null || true
if [ -f $keep/new.jar ] && [ -f $keep/good.jar ]; then
  if cmp -s $live $keep/new.jar; then install -m 644 $keep/good.jar $live; fi
  if cmp -s $live.before $keep/new.jar; then install -m 644 $keep/good.jar $live.before; fi
fi
rm -f /opt/order-app/RELEASE-NOTES.txt; : > /data/logs/order-app.log
# A version with discount codes adds the column again when it starts
cd /; runuser -u postgres -- psql -q -d orders -c 'TRUNCATE orders RESTART IDENTITY' -c 'ALTER TABLE orders DROP COLUMN IF EXISTS discount' -c 'CHECKPOINT' 2>/dev/null
systemctl start order-app
for _ in $(seq 60); do curl -fs -m 2 -o /dev/null http://127.0.0.1:8080/actuator/health && break; sleep 1; done
curl -fs -m 2 -o /dev/null http://127.0.0.1:8080/actuator/health || { echo "The app did not start. Run: systemctl status order-app"; exit 1; }
rm -rf $keep /run/lab-08.conf
echo "Healthy again. Start the incident with: sudo lab break 08"
