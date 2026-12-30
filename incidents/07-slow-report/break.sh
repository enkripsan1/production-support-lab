#!/bin/bash
# Makes a small shop with a fast report, then imports two years of old orders.
set -euo pipefail
here=/opt/lab/incidents/07-slow-report; app=http://127.0.0.1:8080
systemctl is-active -q postgresql@18-main && systemctl is-active -q order-app || { echo "Stopped: the server is not healthy. Run: sudo lab reset 07"; exit 1; }
[ "$(df --output=avail -m /data | tail -1)" -ge 400 ] || { echo "Stopped: the data disk needs 400 MB of free space. Run: sudo lab reset 07, then try again."; exit 1; }
systemctl stop lab-customers lab-sales 2>/dev/null || true   # safe to run twice
sql() { cd /; runuser -u postgres -- psql -q -v ON_ERROR_STOP=1 -d orders "$@"; }
report() { curl -s -m 110 -o /dev/null -w "$1" $app/api/reports/quiet-customers || true; }

echo '{"customer":"Test customer","productId":3,"quantity":1}' > /run/order.json; chmod 644 /run/order.json
sed -i '/^QUIET_REPORT=/d' /etc/order-app/settings.conf; echo 'QUIET_REPORT=on' >> /etc/order-app/settings.conf
echo "Stopping the shop. This can take up to 90 seconds. Don't close this window. If it closes, run sudo lab reset 07."
systemctl stop order-app; : > /data/logs/order-app.log; systemctl start order-app
for _ in $(seq 60); do curl -fs -m 2 -o /dev/null $app/actuator/health && break; sleep 1; done
[ "$(report '%{http_code}')" = 200 ] || { echo "Stopped: your shop does not have the sales report yet. In the lab folder, run: git pull, and then: sudo ./release.sh"; exit 1; }

# The import writes a lot. Keep the database's own log small, so the data disk does not fill up
sql -c "ALTER SYSTEM SET max_wal_size = '128MB'" -c 'SELECT pg_reload_conf()' > /dev/null
# Remove a repair from an earlier practice: every index on orders, except the primary key
sql -Atc "SELECT format('DROP INDEX %s', indexrelid::regclass) FROM pg_index WHERE indrelid = 'orders'::regclass AND NOT indisprimary" | sql
# Every tenth order comes from one of 400 business customers. Twelve of them stopped ordering a while ago.
fill() { cat <<SQL
INSERT INTO orders (customer, product_id, quantity, total, created_at)
SELECT CASE WHEN n % 10 = 0 AND (c > 12 OR at < now() - (30 + c * 40) * interval '1 day')
            THEN 'Company ' || c ELSE 'Customer ' || n END, 3, 1, 45.50, at
FROM (SELECT n, 1 + (n / 10) % 400 AS c, now() - $2 * interval '1 day' + n * ($2 - $3) * interval '1 day' / $1 AS at
      FROM generate_series(1, $1) n) o;
SQL
}
sql <<SQL
TRUNCATE orders RESTART IDENTITY; TRUNCATE business_customers;
INSERT INTO business_customers SELECT 'Company ' || n FROM generate_series(1, 400) n;
$(fill 5000 14 0)
ANALYZE orders; ANALYZE business_customers;
SQL
report '' ; echo "Yesterday, with 5,000 orders, the sales report took $(report '%{time_total}') seconds."
echo "Last night, two years of old orders were imported. This can take a minute."
sql <<SQL
$(fill 1500000 730 14)
SQL
sql -c 'VACUUM ANALYZE orders' -c 'CHECKPOINT'
touch /run/lab-07.conf
systemd-run -q --collect --unit=lab-customers --uid=nobody $here/customers.sh
systemd-run -q --collect --unit=lab-sales --uid=nobody $here/sales.sh
echo
echo "CALL: The sales team says: our report, Quiet customers, was quick yesterday. Today it takes very long. Please investigate."
