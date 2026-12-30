#!/bin/bash
LAB_SITE=; . /etc/practice-server; site=${LAB_SITE:-http://localhost}; fail=0
report() { if [ "$1" = 0 ]; then echo "PASS  $2"; else echo "TO DO $2"; fail=1; fi; }
sql() { (cd / && runuser -u postgres -- psql -d orders -Atc "$1" 2>/dev/null); }
if [ ! -f /run/lab-07.conf ]; then echo "Incident 07 is not running. Start it with: sudo lab break 07"; exit 1; fi
answer=$(mktemp); trap 'rm -f "$answer"' EXIT
read -r code time < <(curl -s -m 110 -o "$answer" -w '%{http_code} %{time_total}\n' "$site/api/reports/quiet-customers")
[ "$code" = 200 ] && awk -v t="$time" 'BEGIN {exit !(t < 2)}'; report $? "The sales report is ready in less than 2 seconds (it took ${time:-?})"
# The same ten customers, found in a different way: one read of the whole table
right=$(sql "SELECT string_agg(customer || ' ' || day, ',' ORDER BY at) FROM (SELECT customer, max(created_at) AS at, max(created_at)::date AS day FROM orders WHERE customer IN (SELECT name FROM business_customers) GROUP BY customer ORDER BY at LIMIT 10) q")
shown=$(python3 -c 'import json,sys; print(",".join(r["customer"] + " " + r["lastOrder"] for r in json.load(open(sys.argv[1]))))' "$answer" 2>/dev/null)
[ -n "$right" ] && [ "$right" = "$shown" ]; report $? "The report still shows the right customers"
broken=$(sql "SELECT string_agg(indexrelid::regclass::text, ', ') FROM pg_index WHERE indrelid = 'orders'::regclass AND NOT indisvalid")
[ -z "$broken" ]; report $? "There is no unfinished index on the orders table${broken:+ (found: $broken)}"
old=$(sql "SELECT count(*) FROM orders WHERE created_at < now() - interval '15 days'")
[ "${old:-0}" -ge 1490000 ]; report $? "The old orders are still there (${old:-0})"
name="check-$(date +%s%N)"
for _ in 1 2 3 4 5; do
  curl -s -m 15 -o /dev/null -X POST -H 'Content-Type: application/json' -d "{\"customer\":\"$name\",\"productId\":1,\"quantity\":1}" "$site/api/orders" &
done; wait
saved=$(sql "SELECT count(*) FROM orders WHERE customer='$name'")
[ "$saved" = 5 ]; report $? "All 5 test orders are saved in the database (${saved:-0} saved)"
[ $fail = 0 ] && echo "Incident resolved." || echo "Not finished yet."
exit $fail
