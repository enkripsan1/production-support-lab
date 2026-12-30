#!/bin/bash
# Releases a new version of the shop, with discount codes. The version before stays next to it, like after every release.
set -euo pipefail
here=/opt/lab/incidents/08-broken-release; app=http://127.0.0.1:8080; mail=http://127.0.0.1:8025/api/v1
live=/opt/order-app/order-app.jar; keep=/opt/lab/release-08; build=/var/tmp/order-app-08; log=/var/log/lab-release.log
systemctl is-active -q postgresql@18-main && systemctl is-active -q order-app || { echo "Stopped: the server is not healthy. Run: sudo lab reset 08"; exit 1; }
[ ! -f /run/lab-08.conf ] || { echo "Incident 08 is already running. To start again, run: sudo lab reset 08"; exit 1; }
[ -d /opt/lab/app ] || { echo "Stopped: the lab needs your newest shop first. In the lab folder, run: git pull, and then: sudo ./release.sh"; exit 1; }
sql() { cd /; runuser -u postgres -- psql -q -v ON_ERROR_STOP=1 -d orders "$@"; }

echo "Building the new version. The shop stays open. The first time also downloads the build tools."
rm -rf $build $keep; cp -r /opt/lab/app $build; mkdir -p $keep
(cd $build && sed 's|\([ab]\)/app/|\1/|g' $here/discount-codes.patch | git apply -) 2> /dev/null || {
  rm -rf $build; echo "Stopped: your shop already has discount codes. To practise again, see the end of the lesson page."; exit 1; }
docker run --rm -v $build:/src -v lab-maven:/root/.m2 -w /src maven:3.9-eclipse-temurin-25 mvn -q -B package > $log 2>&1 \
  || { rm -rf $build; tail -n 5 $log; echo "The build failed. Nothing was changed on the live shop."; exit 1; }
cp -p $live $keep/good.jar; install -m 644 $build/target/order-app.jar $keep/new.jar; rm -rf $build

echo '{"customer":"Test customer","productId":3,"quantity":1}' > /run/order.json
echo '{"customer":"Test customer","productId":3,"quantity":1,"discountCode":"WELCOME10"}' > /run/order-code.json; chmod 644 /run/order.json /run/order-code.json
echo "Releasing it. The shop is closed for a moment, up to 90 seconds. Don't close this window. If it closes, run sudo lab reset 08."
systemctl stop order-app; : > /data/logs/order-app.log
sql -c 'TRUNCATE orders RESTART IDENTITY' -c "INSERT INTO orders (customer, product_id, quantity, total) SELECT 'Customer ' || n, 3, 1, 45.50 FROM generate_series(1, 50) n"
touch /run/lab-08.conf
cp -p $live $live.before; install -m 644 $keep/new.jar $live
cat > /opt/order-app/RELEASE-NOTES.txt <<N
Release: discount codes
Live since: $(date -u '+%Y-%m-%d %H:%M') UTC
New: customers can type a discount code. WELCOME10 takes 10% off.
Database: adds the column "discount" to the table orders. Its default is 0.
Tested: an order with the code WELCOME10. The total is correct.
Go back: sudo ./release.sh undo
N
systemctl start order-app
for _ in $(seq 60); do curl -fs -m 2 -o /dev/null $app/actuator/health && break; sleep 1; done
curl -fs -m 2 -o /dev/null $app/actuator/health || { echo "The new version did not start. Run: sudo lab reset 08"; exit 1; }
since=$(date -u +%Y-%m-%dT%H:%M:%S)
echo "The new version is live, and its health check is green. Customers are ordering. This takes about two minutes."
systemd-run -q --collect --unit=lab-customers --uid=nobody $here/customers.sh
alert=no
for _ in $(seq 75); do   # wait for the email
  curl -s -m 5 "$mail/search?query=subject:%22FIRING%22%20subject:%22Orders%20are%20failing%22&limit=1" | grep -o '"Created":"[^"]*"' | cut -d'"' -f4 | awk -v s="$since" '$1 > s {f=1} END {exit !f}' && { alert=yes; break; }; sleep 4
done
[ $alert = yes ] || { echo "The alert did not arrive. Run: sudo lab reset 08, then try again."; exit 1; }
echo
echo "ALERT: An email says that orders are failing. Please investigate."
