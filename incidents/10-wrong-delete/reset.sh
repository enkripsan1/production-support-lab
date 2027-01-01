#!/bin/bash
# Returns the practice server to a healthy state. Deletes the lab's orders, invoices, backup and work tables.
set -euo pipefail
[ -r /etc/practice-server ] || { echo "Stopped: this is not a practice server. Nothing was changed."; exit 1; }
systemctl stop lab-customers 2>/dev/null || true
systemctl is-active -q postgresql@18-main || systemctl start postgresql@18-main
cd /; pg() { runuser -u postgres -- "$@"; }
for _ in $(seq 60); do pg pg_isready -q && break; sleep 1; done
systemctl stop order-app
sed -i '/^INVOICE_DIR=/d' /etc/order-app/settings.conf
rm -rf /data/invoices /var/backups/shop /opt/shop
pg dropdb --if-exists rescue 2> /dev/null
pg psql -q -d orders -c 'DROP TABLE IF EXISTS orders_from_backup, orders_from_invoices' -c 'TRUNCATE orders RESTART IDENTITY' 2> /dev/null
systemctl start order-app
for _ in $(seq 60); do curl -fs -m 2 -o /dev/null http://127.0.0.1:8080/actuator/health && break; sleep 1; done
curl -fs -m 2 -o /dev/null http://127.0.0.1:8080/actuator/health || { echo "The app did not start. Run: systemctl status order-app"; exit 1; }
rm -f /run/lab-10.*
echo "Healthy again. Start the incident with: sudo lab break 10"
