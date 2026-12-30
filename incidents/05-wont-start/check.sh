#!/bin/bash
LAB_SITE=; . /etc/practice-server; site=${LAB_SITE:-http://localhost}; fail=0
report() { if [ "$1" = 0 ]; then echo "PASS  $2"; else echo "TO DO $2"; fail=1; fi; }
if [ ! -d /var/lib/lab-05 ]; then echo "Incident 05 is not running. Start it with: sudo lab break 05"; exit 1; fi
nginx -t -q 2>/dev/null; good=$?; report $good "The web server's settings pass their test (nginx -t)"
systemctl is-active -q nginx; report $? "The web server is running"
# Nginx keeps its settings in memory, so its newest process must be younger than the file
conf=$(readlink -f /etc/nginx/sites-enabled/order-app); age=$(ps -C nginx -o etimes= | sort -n | head -1); changed=$(( $(date +%s) - $(stat -c %Y "$conf") ))
[ -n "$age" ] && [ "$age" -le $((changed + 1)) ]; report $? "The web server uses the newest settings (started or reloaded after the last change)"
systemctl is-enabled -q nginx; report $? "Linux tries to start it after a restart (enabled)"
[ $good = 0 ] && nginx -T 2>/dev/null | grep -Eq '^\s*proxy_read_timeout\s+(120s?|2m)\s*;'; report $? "Your colleague's change is still there: a big finance report may take 120 seconds"
[ "$(curl -s -m 10 -o /dev/null -w '%{http_code}' "$site/api/products")" = 200 ]; report $? "The shop answers customers"
name="check-$(date +%s%N)"
for _ in 1 2 3 4 5; do
  curl -s -m 15 -o /dev/null -X POST -H 'Content-Type: application/json' -d "{\"customer\":\"$name\",\"productId\":1,\"quantity\":1}" "$site/api/orders" &
done; wait
saved=$(cd / && runuser -u postgres -- psql -d orders -Atc "SELECT count(*) FROM orders WHERE customer='$name'" 2>/dev/null)
[ "$saved" = 5 ]; report $? "All 5 test orders are saved in the database (${saved:-0} saved)"
[ $fail = 0 ] && echo "Incident resolved." || echo "Not finished yet."
exit $fail
