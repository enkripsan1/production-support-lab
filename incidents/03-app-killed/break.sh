#!/bin/bash
# Switches on printable receipts with a Java memory limit that is too high, then sends a busy hour of customers.
set -euo pipefail
here=/opt/lab/incidents/03-app-killed; app=http://127.0.0.1:8080
[ -z "$(swapon --noheadings --show)" ] || { echo "Stopped: this server uses swap, so the incident would not start."; exit 1; }
total=$(free -m | awk '/^Mem/{print $2}'); heap=$((total / 1024))   # 3 on a 4 GB server
[ "$heap" -ge 3 ] && [ "$heap" -le 8 ] || { echo "Stopped: this incident needs a server with 4 to 8 GB of memory."; exit 1; }
systemctl is-active -q postgresql@18-main order-app || { echo "Stopped: the server is not healthy. Run: sudo lab reset 03"; exit 1; }
systemctl stop lab-customers 2>/dev/null || true   # safe to run twice
# When memory runs out, a server can freeze for minutes before Linux acts. This makes Linux act sooner,
# so your practice machine stays usable. "lab reset 03" switches it off.
if [ -w /sys/kernel/mm/lru_gen/min_ttl_ms ]; then echo 1000 > /sys/kernel/mm/lru_gen/min_ttl_ms; fi
wait_app() { for _ in $(seq 60); do curl -fs -m 2 -o /dev/null $app/actuator/health && break; sleep 1; done; }

echo '{"customer":"Test customer","productId":3,"quantity":1}' > /run/order.json
grep -q '^RECEIPTS=' /etc/order-app/settings.conf || echo 'RECEIPTS=on' >> /etc/order-app/settings.conf
mkdir -p /etc/systemd/system/order-app.service.d
cat > /etc/systemd/system/order-app.service.d/memory.conf <<CONF
# Receipts are kept in memory. The server has $((heap + 1)) GB, so Java can use $heap GB.
[Service]
ExecStart=
ExecStart=/usr/bin/java -Xmx${heap}g -jar /opt/order-app/order-app.jar
CONF
systemctl daemon-reload; systemctl restart order-app; systemctl reset-failed order-app 2>/dev/null || true; wait_app

orders=$((heap * 6500))   # past orders, so customers have receipts to open
cd /; runuser -u postgres -- psql -q -d orders -c "INSERT INTO orders (customer, product_id, quantity, total) SELECT 'Customer ' || n, 3, 1, 45.50 FROM generate_series(1, $orders) n" 
echo "ORDERS=$orders" > /run/lab-03.conf
echo "It is a busy hour. Customers are ordering and opening receipts. This can take up to four minutes, and the server can be slow."
systemd-run -q --collect --unit=lab-customers --uid=nobody $here/customers.sh
for _ in $(seq 240); do
  [ "$(systemctl show -p NRestarts --value order-app)" -lt 1 ] || break
  sleep 1
done
[ "$(systemctl show -p NRestarts --value order-app)" -ge 1 ] || { echo "The incident did not start. Run: sudo lab reset 03, then try again."; exit 1; }
echo
echo "CALL FROM A CUSTOMER: The shop works, then it stops, then it works again. Please investigate."
