#!/bin/bash
# Switches on the finance team's new report, then opens it on eight computers.
set -euo pipefail
here=/opt/lab/incidents/04-no-answer; app=http://127.0.0.1:8080; mail=http://127.0.0.1:8025/api/v1
systemctl is-active -q postgresql@18-main && systemctl is-active -q order-app || { echo "Stopped: the server is not healthy. Run: sudo lab reset 04"; exit 1; }
systemctl stop lab-finance lab-customers 2>/dev/null || true   # safe to run twice
answers() { [ "$(curl -s -m 10 -o /dev/null -w '%{http_code}' $app/api/products)" = 200 ]; }
report() { curl -s -m 5 -o /dev/null -w '%{http_code}' "$app/api/reports/weekly-sales?from=2026-11-$1&to=$2" || true; }

echo '{"customer":"Test customer","productId":3,"quantity":1}' > /run/order.json; chmod 644 /run/order.json
grep -q '^REPORTS=' /etc/order-app/settings.conf && sed -i 's/^REPORTS=.*/REPORTS=on/' /etc/order-app/settings.conf || echo 'REPORTS=on' >> /etc/order-app/settings.conf
echo "Stopping the shop. This can take up to 90 seconds. Don't close this window. If it closes, run sudo lab reset 04."
systemctl stop order-app; : > /data/logs/order-app.log; systemctl start order-app   # a fresh log, without old thread dumps
for _ in $(seq 60); do curl -fs -m 2 -o /dev/null $app/actuator/health && break; sleep 1; done
# November's orders, one every ten minutes
cd /; runuser -u postgres -- psql -q -d orders -c 'TRUNCATE orders RESTART IDENTITY' -c "INSERT INTO orders (customer, product_id, quantity, total, created_at) SELECT 'Customer ' || n, 3, 1, 45.50, timestamptz '2026-11-01' + n * interval '10 minutes' FROM generate_series(0, 4319) n"
[ "$(report 02 2026-11-30)" = 200 ] || { echo "Stopped: your shop does not have the finance report yet. In the lab folder, run: git pull, and then: sudo ./release.sh"; exit 1; }
if [ "$(report 01 2026-12-01)" = 200 ]; then
  echo "Stopped: your shop already has the corrected report. To practise again, run this in the lab folder:"
  echo "  git restore app/src/main/java/online/ordering/SalesReport.java && sudo ./release.sh"; exit 1
fi
touch /run/lab-04.conf; since=$(date -u +%Y-%m-%dT%H:%M:%S)
echo "It is month end. The finance team opens its new report, and customers are ordering. This takes about five minutes."
systemd-run -q --collect --unit=lab-customers --uid=nobody $here/customers.sh
systemd-run -q --collect --unit=lab-finance --uid=nobody $here/finance.sh
for _ in $(seq 90); do answers || break; sleep 4; done
if answers; then echo "The incident did not start. Run: sudo lab reset 04, then try again."; exit 1; fi
for _ in $(seq 60); do   # wait for the email
  curl -s -m 5 "$mail/search?query=subject:%22FIRING%22%20subject:%22Order%20app%20is%20down%22&limit=1" | grep -o '"Created":"[^"]*"' | cut -d'"' -f4 | awk -v s="$since" '$1 > s {f=1} END {exit !f}' && break; sleep 4
done
echo
echo "ALERT: An email says the order app is down. Please investigate."
