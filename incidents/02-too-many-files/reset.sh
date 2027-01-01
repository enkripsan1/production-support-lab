#!/bin/bash
# Returns the practice server to a healthy state. Deletes the lab's test orders and export files.
set -euo pipefail
[ -r /etc/practice-server ] || { echo "Stopped: this is not a practice server. Nothing was changed."; exit 1; }
mountpoint -q /data || { echo "Stopped: /data is not a separate disk."; exit 1; }
systemctl stop lab-customers 2>/dev/null || true
systemctl stop order-app
systemctl disable -q --now warehouse-export.timer 2>/dev/null || true
systemctl stop warehouse-export.service 2>/dev/null || true
rm -f /etc/systemd/system/warehouse-export.service /etc/systemd/system/warehouse-export.timer /etc/tmpfiles.d/warehouse-export.conf
systemctl daemon-reload; systemctl reset-failed warehouse-export.service 2>/dev/null || true
sed -i '/^INVOICE_DIR=/d' /etc/order-app/settings.conf
rm -rf /data/alert-test /data/exports /data/invoices /opt/warehouse-export /var/lib/warehouse-export /var/tmp/warehouse-exports.tar.gz
systemctl is-active -q postgresql@18-main || systemctl restart postgresql@18-main
cd /; for _ in $(seq 60); do runuser -u postgres -- pg_isready -q && break; sleep 1; done
runuser -u postgres -- psql -q -d orders -c 'TRUNCATE orders RESTART IDENTITY' -c 'CHECKPOINT'
systemctl start order-app
for _ in $(seq 60); do curl -fs -m 2 -o /dev/null http://127.0.0.1:8080/actuator/health && break; sleep 1; done
df -i /data
echo "Healthy again. Start the incident with: sudo lab break 02"
