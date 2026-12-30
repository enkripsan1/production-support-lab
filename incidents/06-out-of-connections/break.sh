#!/bin/bash
# Switches on the new "Where is my order?" page, then sends normal customers.
set -euo pipefail
here=/opt/lab/incidents/06-out-of-connections; app=http://127.0.0.1:8080; mail=http://127.0.0.1:8025/api/v1
systemctl is-active -q postgresql@18-main && systemctl is-active -q order-app || { echo "Stopped: the server is not healthy. Run: sudo lab reset 06"; exit 1; }
systemctl stop lab-customers 2>/dev/null || true   # safe to run twice
code() { curl -s -m 5 -o /dev/null -w '%{http_code}' "$app$1" || true; }
in_use() { curl -s -m 5 $app/actuator/prometheus | awk '/^hikaricp_connections_active/ {print int($2)}'; }

echo '{"customer":"Test customer","productId":3,"quantity":1}' > /run/order.json; chmod 644 /run/order.json
sed -i '/^DELIVERY=/d; /^LEAK_WARNING_MS=/d' /etc/order-app/settings.conf; echo 'DELIVERY=on' >> /etc/order-app/settings.conf
echo "Stopping the shop. This can take up to 90 seconds. Don't close this window. If it closes, run sudo lab reset 06."
systemctl stop order-app; : > /data/logs/order-app.log
cd /; runuser -u postgres -- psql -q -d orders -c 'TRUNCATE orders RESTART IDENTITY' -c "INSERT INTO orders (customer, product_id, quantity, total) SELECT 'Customer ' || n, 3, 1, 45.50 FROM generate_series(1, 50) n"
systemctl start order-app
for _ in $(seq 60); do curl -fs -m 2 -o /dev/null $app/actuator/health && break; sleep 1; done
[ "$(code /api/delivery/1)" = 200 ] || { echo "Stopped: your shop does not have the delivery page yet. In the lab folder, run: git pull, and then: sudo ./release.sh"; exit 1; }
code /api/delivery/9000001 > /dev/null; sleep 1
if [ "$(in_use)" = 0 ]; then
  echo "Stopped: your shop already has the corrected delivery page. To practise again, run this in the lab folder:"
  echo "  git restore app/src/main/java/online/ordering/DeliveryStatus.java && sudo ./release.sh"; exit 1
fi
touch /run/lab-06.conf; since=$(date -u +%Y-%m-%dT%H:%M:%S)
echo "The shop has a new page: Where is my order? Customers like it. This takes about four minutes."
systemd-run -q --collect --unit=lab-customers --uid=nobody $here/customers.sh
alert=no
for _ in $(seq 100); do   # wait for the email
  curl -s -m 5 "$mail/search?query=subject:%22FIRING%22%20subject:%22Orders%20are%20failing%22&limit=1" | grep -o '"Created":"[^"]*"' | cut -d'"' -f4 | awk -v s="$since" '$1 > s {f=1} END {exit !f}' && { alert=yes; break; }; sleep 4
done
[ $alert = yes ] || { echo "The incident did not start. Run: sudo lab reset 06, then try again."; exit 1; }
echo
echo "ALERT: An email says that orders are failing. Please investigate."
