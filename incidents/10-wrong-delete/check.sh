#!/bin/bash
LAB_SITE=; . /etc/practice-server; site=${LAB_SITE:-http://localhost}; fail=0; cd /
report() { if [ "$1" = 0 ]; then echo "PASS  $2"; else echo "TO DO $2"; fail=1; fi; }
q() { runuser -u postgres -- psql -d orders -At "$@" 2>/dev/null; }
[ -f /run/lab-10.conf ] || { echo "Incident 10 is not running. Start it with: sudo lab break 10"; exit 1; }
now=$(mktemp); q -c "SELECT id, customer, product_id, quantity, total, floor(extract(epoch FROM created_at)) FROM orders" > "$now"
# How many of the orders from before the cleanup are missing or different? The time may differ by one second
read -r before after <<< "$(python3 - /run/lab-10.truth "$now" <<'P'
import sys
def rows(f): return {r[0]: r for r in (l.rstrip("\n").split("|") for l in open(f))}
truth, now = rows(sys.argv[1]), rows(sys.argv[2]); bad = [0, 0]
for i, t in truth.items():
    n = now.get(i)
    if not n or n[1:5] != t[1:5] or abs(int(n[5]) - int(t[5])) > 1: bad[int(i) > 2040] += 1
print(*bad)
P
)"; rm -f "$now"
[ "$before" = 0 ]; report $? "Every customer order from before the backup is back ($before missing or different)"
[ "$after" = 0 ]; report $? "Every customer order from after the backup is back ($after missing or different)"
n=$(q -c "SELECT count(*) FROM orders WHERE customer = 'Load test'"); [ "$n" = 0 ]; report $? "The load test orders are still deleted ($n found)"
lost=0; for f in $(find /data/invoices -name 'invoice-*.txt' -mmin +0.1 -newer /opt/shop/changes/cleanup.log); do i=${f##*-}; i=${i%.txt}; echo "$i"; done | sort -n > /run/lab-10.ids
lost=$(q -c "SELECT id FROM orders" | sort > /run/lab-10.live; sort /run/lab-10.ids | comm -23 - /run/lab-10.live | wc -l); rm -f /run/lab-10.ids /run/lab-10.live
[ "$lost" = 0 ]; report $? "No order from after the cleanup is lost ($lost missing)"
code=$(curl -s -m 15 -o /dev/null -w '%{http_code}' -H 'Content-Type: application/json' -d '{"customer":"Check","productId":3,"quantity":1}' "$site/api/orders"); [ "$code" = 201 ]; report $? "Customers can order (answer $code)"
[ $fail = 0 ] && echo "Incident resolved." || echo "Not finished yet."
exit $fail
