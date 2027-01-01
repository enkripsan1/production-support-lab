#!/bin/bash
# Returns the practice server to a healthy state. Deletes the lab's test orders and the index, and empties the app's log.
set -euo pipefail
[ -r /etc/practice-server ] || { echo "Stopped: this is not a practice server. Nothing was changed."; exit 1; }
systemctl stop lab-customers lab-sales 2>/dev/null || true
sed -i '/^QUIET_REPORT=/d' /etc/order-app/settings.conf
systemctl start postgresql@18-main
echo "Stopping the shop. This can take up to 90 seconds. Don't close this window. If it closes, run reset again."
systemctl stop order-app; systemctl reset-failed order-app 2>/dev/null || true
: > /data/logs/order-app.log
sql() { cd /; runuser -u postgres -- psql -q -v ON_ERROR_STOP=1 -d orders "$@"; }
sql -c "SELECT pg_terminate_backend(pid) FROM pg_stat_activity WHERE usename = 'order_app'" > /dev/null
sql -c 'TRUNCATE orders RESTART IDENTITY' -c 'TRUNCATE business_customers'
sql -Atc "SELECT format('DROP INDEX %s', indexrelid::regclass) FROM pg_index WHERE indrelid = 'orders'::regclass AND NOT indisprimary" | sql
sql -c 'ALTER SYSTEM RESET log_min_duration_statement' -c 'ALTER SYSTEM RESET max_wal_size' -c 'SELECT pg_reload_conf()' -c 'CHECKPOINT' > /dev/null
systemctl start order-app
for _ in $(seq 60); do curl -fs -m 2 -o /dev/null http://127.0.0.1:8080/actuator/health && break; sleep 1; done
curl -fs -m 2 -o /dev/null http://127.0.0.1:8080/actuator/health || { echo "The app did not start. Run: systemctl status order-app"; exit 1; }
rm -f /run/lab-07.conf
echo "Healthy again. Start the incident with: sudo lab break 07"
