#!/bin/bash
# Installs the warehouse export, then lets it run until the data disk has no file slots left.
set -euo pipefail
here=/opt/lab/incidents/02-too-many-files; app=http://127.0.0.1:8080
mountpoint -q /data || { echo "Stopped: /data is not a separate disk."; exit 1; }
[ "$(df --output=itotal /data | tail -1)" -le 70000 ] || { echo "Stopped: the data disk is larger than expected."; exit 1; }
systemctl is-active -q postgresql@18-main order-app || { echo "Stopped: the server is not healthy. Run: sudo lab reset 02"; exit 1; }
free_slots() { df --output=iavail /data | tail -1 | tr -d ' '; }
order_code() { curl -s -m 35 -o /dev/null -w '%{http_code}' -H 'Content-Type: application/json' -d @/run/order.json $app/api/orders || true; }

id warehouse >/dev/null 2>&1 || useradd --system --no-create-home --shell /usr/sbin/nologin warehouse
cd /; runuser -u postgres -- psql -q -d orders -c "DO \$\$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname='warehouse') THEN CREATE ROLE warehouse LOGIN; END IF; END \$\$" -c 'GRANT SELECT ON orders, products TO warehouse'
install -d -o warehouse -g warehouse /data/exports /data/exports/warehouse
install -D -m 755 $here/export.sh /opt/warehouse-export/export.sh
install -m 644 $here/warehouse-export.service $here/warehouse-export.timer /etc/systemd/system/
systemctl daemon-reload

install -d -o orderapp -g orderapp /data/invoices
grep -q '^INVOICE_DIR=' /etc/order-app/settings.conf || echo 'INVOICE_DIR=/data/invoices' >> /etc/order-app/settings.conf
systemctl restart order-app
for _ in $(seq 60); do curl -fs -m 2 -o /dev/null $app/actuator/health && break; sleep 1; done

echo '{"customer":"Test customer","productId":3,"quantity":1}' > /run/order.json
echo "Customers are ordering. This can take a few minutes."
timeout 60 ab -q -r -s 5 -n 2000 -c 8 -p /run/order.json -T application/json $app/api/orders >/dev/null 2>&1 || true
systemctl stop lab-customers 2>/dev/null || true
systemd-run -q --collect --unit=lab-customers --uid=nobody $here/customers.sh
systemctl enable -q --now warehouse-export.timer
# The job runs once a minute. We run it more often, so nobody waits half an hour.
for _ in $(seq 120); do
  [ "$(free_slots)" -gt 0 ] || break
  systemctl start warehouse-export.service 2>/dev/null || true
  sleep 1
done
[ "$(free_slots)" = 0 ] || { echo "The incident did not start. Run: sudo lab reset 02, then try again."; exit 1; }
sleep 15
[ "$(order_code)" != 201 ] || { echo "The incident did not start. Run: sudo lab reset 02, then try again."; exit 1; }
echo
echo "ALERT: Customers report errors when they place an order. Please investigate."
