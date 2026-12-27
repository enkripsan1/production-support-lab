#!/bin/bash
# Turns on debug logging, then sends real orders until the data disk is full.
set -euo pipefail
app=http://127.0.0.1:8080
mountpoint -q /data || { echo "Stopped: /data is not a separate disk."; exit 1; }
size=$(df --output=size -m /data | tail -1)
[ "$size" -le 2200 ] || { echo "Stopped: the data disk is larger than expected."; exit 1; }
systemctl is-active -q postgresql@18-main order-app || { echo "Stopped: the server is not healthy. Run: sudo lab reset 01"; exit 1; }
free_kb() { df --output=avail -k /data | tail -1 | tr -d ' '; }
order_code() { curl -s -m 35 -o /dev/null -w '%{http_code}' -H 'Content-Type: application/json' -d @/run/order.json $app/api/orders || true; }

echo '{"customer":"Test customer","productId":3,"quantity":1}' > /run/order.json
sed -i 's/^LOG_LEVEL=.*/LOG_LEVEL=debug/' /etc/order-app/settings.conf
systemctl restart order-app
for _ in $(seq 60); do curl -fs -m 2 -o /dev/null $app/actuator/health && break; sleep 1; done
echo "Customers are ordering. This can take a few minutes."
for _ in $(seq 400); do
  if ! systemctl is-active -q postgresql@18-main || [ "$(free_kb)" -lt 2048 ]; then
    [ "$(order_code)" = 201 ] || break
  fi
  # Most customers browse. Some order.
  timeout 60 ab -q -r -s 5 -n 20000 -c 32 $app/api/products >/dev/null 2>&1 &
  timeout 60 ab -q -r -s 5 -n 1000 -c 4 -p /run/order.json -T application/json $app/api/orders >/dev/null 2>&1 || true
  wait
done
systemctl stop lab-customers 2>/dev/null || true
systemd-run -q --collect --unit=lab-customers --uid=nobody /opt/lab/incidents/01-disk-full/customers.sh
sleep 20
failed=$(for _ in 1 2 3 4 5; do { order_code; echo; } & done | grep -vc '^201$' || true)
[ "$failed" -ge 3 ] || { echo "The incident did not start. Run: sudo lab reset 01, then try again."; exit 1; }
echo
echo "ALERT: Customers report errors when they place an order. Please investigate."
