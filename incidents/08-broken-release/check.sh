#!/bin/bash
LAB_SITE=; . /etc/practice-server; site=${LAB_SITE:-http://localhost}; fail=0
report() { if [ "$1" = 0 ]; then echo "PASS  $2"; else echo "TO DO $2"; fail=1; fi; }
if [ ! -f /run/lab-08.conf ]; then echo "Incident 08 is not running. Start it with: sudo lab break 08"; exit 1; fi
# Places one order for a desk lamp (45.50), and prints its total
total() { curl -s -m 15 -X POST -H 'Content-Type: application/json' -d "{\"customer\":\"Check\",\"productId\":3,\"quantity\":1$1}" "$site/api/orders" | python3 -c 'import json,sys; print("%.2f" % json.load(sys.stdin)["total"])' 2>/dev/null; }
t=$(total ''); [ "$t" = 45.50 ]; report $? "An order without a discount code works, at the full price (${t:-failed})"
t=$(total ',"discountCode":""'); [ "$t" = 45.50 ]; report $? "An order with an empty discount code works (${t:-failed})"
t=$(total ',"discountCode":"WELCOME10"'); [ "$t" = 40.95 ]; report $? "The discount code WELCOME10 works, and takes 10% off (${t:-failed})"
name="check-$(date +%s%N)"
for _ in 1 2 3 4 5; do
  curl -s -m 15 -o /dev/null -X POST -H 'Content-Type: application/json' -d "{\"customer\":\"$name\",\"productId\":1,\"quantity\":1}" "$site/api/orders" &
done; wait
saved=$(cd / && runuser -u postgres -- psql -d orders -Atc "SELECT count(*) FROM orders WHERE customer='$name'" 2>/dev/null)
[ "$saved" = 5 ]; report $? "All 5 test orders are saved in the database (${saved:-0} saved)"
[ $fail = 0 ] && echo "Incident resolved." || echo "Not finished yet."
exit $fail
