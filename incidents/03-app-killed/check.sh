#!/bin/bash
LAB_SITE=; . /etc/practice-server; site=${LAB_SITE:-http://localhost}; app=http://127.0.0.1:8080
fail=0
report() { if [ "$1" = 0 ]; then echo "PASS  $2"; else echo "TO DO $2"; fail=1; fi; }
if [ ! -f /run/lab-03.conf ]; then echo "Incident 03 is not running. Start it with: sudo lab break 03"; exit 1; fi
for _ in $(seq 60); do curl -fs -m 2 -o /dev/null $app/actuator/health && break; sleep 1; done   # the app may be starting again
total=$(free -m | awk '/^Mem/{print $2}')
heap=$(curl -s -m 5 $app/actuator/prometheus | awk '/^jvm_memory_max_bytes.*area="heap"/ && $NF > 0 {s += $NF} END {printf "%d", s / 1048576}')
[ "$heap" -ge 256 ] && [ "$heap" -le $((total / 2)) ]; report $? "Java's own limit (-Xmx) is at most half of the server's memory: 256 to $((total / 2)) MB. Now $heap MB"
max=$(systemctl show -p MemoryMax --value order-app); [[ $max =~ ^[0-9]+$ ]] && max=$((max / 1048576)) || max=0
[ "$max" -ge $((heap + 300)) ] && [ "$max" -le $((total * 6 / 10)) ]; report $? "The service has a hard limit (MemoryMax=): at least 300 MB more than -Xmx, and at most $((total * 6 / 10)) MB. Now $([ $max = 0 ] && echo none || echo "$max MB")"
before=$(systemctl show -p MainPID --value order-app); kills=$(awk '/^oom_kill /{print $2}' /proc/vmstat)
echo "      Testing with busy traffic for 45 seconds"
timeout 45 runuser -u nobody -- /opt/lab/incidents/03-app-killed/customers.sh >/dev/null 2>&1
[ "$before" = "$(systemctl show -p MainPID --value order-app)" ] && [ "$kills" = "$(awk '/^oom_kill /{print $2}' /proc/vmstat)" ]; report $? "The app was not killed or restarted during the test"
name="check-$(date +%s%N)"
for _ in 1 2 3 4 5; do
  curl -s -m 35 -o /dev/null -X POST -H 'Content-Type: application/json' -d "{\"customer\":\"$name\",\"productId\":1,\"quantity\":1}" "$site/api/orders" &
done; wait
ids=$(cd / && runuser -u postgres -- psql -d orders -Atc "SELECT id FROM orders WHERE customer='$name'" 2>/dev/null)
[ "$(wc -w <<< "$ids")" = 5 ]; report $? "All 5 test orders are saved in the database ($(wc -w <<< "$ids") saved)"
good=0; for i in $ids; do curl -s -m 10 "$site/api/orders/$i/receipt" | grep -q "$name" && good=$((good + 1)); done
[ $good = 5 ]; report $? "Customers can still open their receipts ($good of 5)"
[ "$max" = 0 ] && echo "      MemoryMax= goes under [Service] in the service's own settings file. Then run: sudo systemctl daemon-reload, and restart the app"
[ $fail = 0 ] && echo "Incident resolved." || echo "Not finished yet."
exit $fail
