#!/bin/bash
LAB_SITE=; . /etc/practice-server; site=${LAB_SITE:-http://localhost}
fail=0
report() { if [ "$1" = 0 ]; then echo "PASS  $2"; else echo "TO DO $2"; fail=1; fi; }
used=$(df --output=pcent /data | tail -1 | tr -dc 0-9)
[ "$used" -lt 80 ]; report $? "Data disk is below 80% (now $used%)"
! lsof -nP -a +L1 /data 2>/dev/null | grep -q order-app.log; report $? "No deleted log is still open"
pid=$(systemctl show -p MainPID --value order-app)
[ "$pid" -gt 0 ] && tr '\0' '\n' < /proc/"$pid"/environ 2>/dev/null | grep -qx LOG_LEVEL=info; report $? "The running app uses the info log level"
[ -f /etc/logrotate.d/order-app ] && logrotate --debug /etc/logrotate.d/order-app >/dev/null 2>&1; report $? "Log rotation is set up"
name="check-$(date +%s%N)"
for _ in 1 2 3 4 5; do
  curl -s -m 35 -o /dev/null -X POST -H 'Content-Type: application/json' -d "{\"customer\":\"$name\",\"productId\":1,\"quantity\":1}" "$site/api/orders" &
done; wait
saved=$(cd / && runuser -u postgres -- psql -d orders -Atc "SELECT count(*) FROM orders WHERE customer='$name'" 2>/dev/null)
[ "$saved" = 5 ]; report $? "All 5 test orders are saved in the database (${saved:-0} saved)"
[ $fail = 0 ] && echo "Incident resolved." || echo "Not finished yet."
exit $fail
