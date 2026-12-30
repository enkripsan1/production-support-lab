#!/bin/bash
# Two thousand orders, a backup at 02:00, new orders in the morning. Then a cleanup deletes too much.
set -euo pipefail
here=/opt/lab/incidents/10-wrong-delete; app=http://127.0.0.1:8080; dir=/var/backups/shop; inv=/data/invoices
systemctl is-active -q postgresql@18-main && systemctl is-active -q order-app || { echo "Stopped: the server is not healthy. Run: sudo lab reset 10"; exit 1; }
[ ! -f /run/lab-10.conf ] || { echo "Incident 10 is already running. To start again, run: sudo lab reset 10"; exit 1; }
[ ! -d $dir ] || { echo "Stopped: incident 09 is still here. Run: sudo lab reset 09"; exit 1; }
[ ! -d $inv ] || { echo "Stopped: incident 02 is still here. Run: sudo lab reset 02"; exit 1; }
cd /; sql() { runuser -u postgres -- psql -q -v ON_ERROR_STOP=1 -d orders "$@"; }
touch /run/lab-10.conf
echo "Making orders, invoices and last night's backup. This takes about ten seconds."

install -d -o orderapp -g orderapp $inv
grep -q '^INVOICE_DIR=' /etc/order-app/settings.conf || echo "INVOICE_DIR=$inv" >> /etc/order-app/settings.conf
night=$(date -u -d '02:00' +%s); [ $(( $(date +%s) - night )) -ge 3600 ] || night=$((night - 86400))
day=$(date -u -d "@$night" +%F)

# orders <how many> <from> <until>: customers buy all four products
orders() { sql -c "SELECT setseed(0.$1)" -c "INSERT INTO orders (customer, product_id, quantity, total, created_at)
  SELECT 'Customer ' || c, p.id, q, p.price * q, to_timestamp($2 + ($3 - $2) * n / ($1 + 1.0))
  FROM (SELECT n, (random() * 5000)::int AS c, 1 + floor(random() * 4)::int AS pid, 1 + floor(random() * 3)::int AS q FROM generate_series(1, $1) n) x
  JOIN products p ON p.id = x.pid ORDER BY n" > /dev/null; }
sql -c 'TRUNCATE orders RESTART IDENTITY'
orders 1200 $((night - 20 * 86400)) $((night - 6 * 86400))
# A developer tested the shop with many orders: 20 chairs and 20 lamps
sql -c "INSERT INTO orders (customer, product_id, quantity, total, created_at) SELECT 'Load test', p.id, 1, p.price, to_timestamp($night - 5 * 86400 + n) FROM generate_series(1, 40) n JOIN products p ON p.id = CASE WHEN n % 2 = 0 THEN 3 ELSE 1 END ORDER BY n"
orders 800 $((night - 5 * 86400 + 60)) $((night - 60))
install -d -m 755 $dir
runuser -u postgres -- pg_dump orders | gzip > $dir/orders-"$day".sql.gz; touch -d "@$((night + 2))" $dir/orders-"$day".sql.gz
orders 150 $((night + 60)) $(( $(date +%s) - 300 ))

# The same invoice files that the shop writes, with the time of the order
sql -AtF '|' -c "SELECT o.id, extract(epoch FROM o.created_at), o.customer, o.quantity, p.name, o.total FROM orders o JOIN products p ON p.id = o.product_id" | python3 -c '
import sys, os
for line in sys.stdin:
    n, at, customer, quantity, product, total = line.rstrip("\n").split("|")
    f = sys.argv[1] + "/invoice-" + n + ".txt"
    open(f, "w").write(f"Invoice {n}\n{customer}\n{quantity} x {product}\nTotal: ${total}\n")
    os.utime(f, (float(at), float(at)))' $inv
chown orderapp:orderapp $inv/*
systemctl restart order-app
for _ in $(seq 60); do curl -fs -m 2 -o /dev/null $app/actuator/health && break; sleep 1; done
sql -At -c "SELECT id, customer, product_id, quantity, total, floor(extract(epoch FROM created_at)) FROM orders WHERE customer <> 'Load test' ORDER BY id" > /run/lab-10.truth
old=$(sql -At -c "SELECT id FROM orders WHERE product_id = 3 AND customer <> 'Load test' AND id > 1500 ORDER BY id LIMIT 1")
new=$(sql -At -c "SELECT id FROM orders WHERE product_id = 3 AND id > 2060 ORDER BY id LIMIT 1")

# The cleanup, and the note about it
install -D -m 644 $here/cleanup.sql /opt/shop/changes/cleanup.sql
{ echo "Change: delete the 40 orders of the load test (20 office chairs, 20 desk lamps)"
  echo "Run at: $(date -u '+%F %T') UTC"; echo "Result:"
  runuser -u postgres -- psql -d orders -f $here/cleanup.sql; } > /opt/shop/changes/cleanup.log
systemd-run -q --collect --unit=lab-customers --uid=nobody $here/customers.sh
deleted=$(sed -n 's/^DELETE //p' /opt/shop/changes/cleanup.log)
[ "${deleted:-0}" -gt 400 ] || { echo "The incident did not start. Run: sudo lab reset 10, then try again."; exit 1; }
echo
echo "CALL TO THE SERVICE DESK: Two customers can't find their orders. The order numbers are $old and $new. Please investigate."
