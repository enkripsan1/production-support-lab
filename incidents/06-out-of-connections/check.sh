#!/bin/bash
LAB_SITE=; . /etc/practice-server; site=${LAB_SITE:-http://localhost}; app=http://127.0.0.1:8080; fail=0
report() { if [ "$1" = 0 ]; then echo "PASS  $2"; else echo "TO DO $2"; fail=1; fi; }
code() { curl -s -m 5 -o /dev/null -w '%{http_code}' "$1"; }
in_use() { curl -s -m 5 $app/actuator/prometheus | awk '/^hikaricp_connections_active/ {print int($2)}'; }
if [ ! -f /run/lab-06.conf ]; then echo "Incident 06 is not running. Start it with: sudo lab break 06"; exit 1; fi
[ "$(code "$site/api/products")" = 200 ]; answers=$?; report $answers "The shop answers customers"
if [ $answers = 0 ]; then
  [ "$(code $app/api/delivery/1)" = 200 ]; on=$?; report $on "The delivery page is switched on, and finds order 1"
  if [ $on = 0 ]; then
    systemctl stop lab-customers 2>/dev/null; sleep 3; before=$(in_use)
    [ "$(code $app/api/delivery/9000001)$(code $app/api/delivery/9000002)$(code $app/api/delivery/9000003)" = 404404404 ]; report $? "A wrong order number gets the answer: not found"
    sleep 1; after=$(in_use)
    [ "${after:-10}" -le "${before:-0}" ] && [ "${after:-10}" -le 1 ]; report $? "Every database connection is given back (${after:-?} in use with no customers)"
    systemd-run -q --collect --unit=lab-customers --uid=nobody /opt/lab/incidents/06-out-of-connections/customers.sh
  fi
fi
name="check-$(date +%s%N)"
for _ in 1 2 3 4 5; do
  curl -s -m 15 -o /dev/null -X POST -H 'Content-Type: application/json' -d "{\"customer\":\"$name\",\"productId\":1,\"quantity\":1}" "$site/api/orders" &
done; wait
saved=$(cd / && runuser -u postgres -- psql -d orders -Atc "SELECT count(*) FROM orders WHERE customer='$name'" 2>/dev/null)
[ "$saved" = 5 ]; report $? "All 5 test orders are saved in the database (${saved:-0} saved)"
[ $fail = 0 ] && echo "Incident resolved." || echo "Not finished yet."
exit $fail
