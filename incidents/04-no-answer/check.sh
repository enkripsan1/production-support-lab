#!/bin/bash
LAB_SITE=; . /etc/practice-server; site=${LAB_SITE:-http://localhost}; app=http://127.0.0.1:8080
fail=0
report() { if [ "$1" = 0 ]; then echo "PASS  $2"; else echo "TO DO $2"; fail=1; fi; }
if [ ! -f /run/lab-04.conf ]; then echo "Incident 04 is not running. Start it with: sudo lab break 04"; exit 1; fi
answer=$(curl -s -m 10 -o /dev/null -w '%{http_code}' "$site/api/products")
[ "$answer" = 200 ]; report $? "The shop answers customers"
if [ "$answer" = 200 ]; then
  body=$(curl -s -m 5 -w ' %{http_code}' "$app/api/reports/weekly-sales?from=2026-11-01&to=2026-12-01"); code=${body##* }
  [ "$code" != 404 ]; report $? "The report is switched on (REPORTS=on)"
  if [ "$code" != 404 ]; then
    sold=$(cd / && runuser -u postgres -- psql -d orders -Atc "SELECT sum(total) FROM orders WHERE created_at >= '2026-11-01' AND created_at < '2026-12-01'")
    [ "$code" = 200 ]; report $? "The report for the whole of November is ready in under 5 seconds"
    [ "$code" = 200 ] && [ "$(grep -o '"sales":[0-9.]*' <<< "$body" | cut -d: -f2 | awk '{s += $1} END {printf "%.2f", s}')" = "$sold" ]; report $? "Its total is the same as in the database (\$$sold)"
    rows() { curl -s -m 5 "$app/api/reports/weekly-sales?from=2026-11-$1&to=$2" | grep -o '"starts"' | wc -l; }
    [ "$code" = 200 ] && [ "$(rows 01 2026-12-01)" = 5 ] && [ "$(rows 02 2026-11-30)" = 4 ]; report $? "It still shows weeks: 5 for the whole month, and 4 for 2 to 30 November"
  fi
fi
pid=$(systemctl show -p MainPID --value order-app); ticks() { awk '{print $14 + $15}' "/proc/$pid/stat" 2>/dev/null || echo 0; }
systemctl stop lab-customers 2>/dev/null; sleep 5; before=$(ticks); sleep 10; busy=$(( ($(ticks) - before) / 10 ))
systemd-run -q --collect --unit=lab-customers --uid=nobody /opt/lab/incidents/04-no-answer/customers.sh
[ "$busy" -lt 50 ]; report $? "With no customers, the app is quiet (it uses $busy% of one processor)"
name="check-$(date +%s%N)"
for _ in 1 2 3 4 5; do
  curl -s -m 15 -o /dev/null -X POST -H 'Content-Type: application/json' -d "{\"customer\":\"$name\",\"productId\":1,\"quantity\":1}" "$site/api/orders" &
done; wait
saved=$(cd / && runuser -u postgres -- psql -d orders -Atc "SELECT count(*) FROM orders WHERE customer='$name'" 2>/dev/null)
[ "$saved" = 5 ]; report $? "All 5 test orders are saved in the database (${saved:-0} saved)"
[ $fail = 0 ] && echo "Incident resolved." || echo "Not finished yet."
exit $fail
