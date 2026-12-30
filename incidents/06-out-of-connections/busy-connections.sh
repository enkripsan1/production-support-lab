#!/bin/bash
# Tests the alert. For 28 seconds, the products table is locked, so 6 requests each hold a database connection and wait.
# It is shorter than the app's limit of 30 seconds, so nobody gets an error.
# The practice customers pause during the test. Otherwise they would take the other 4 connections.
[ "$(id -u)" = 0 ] || { echo "Run this with sudo."; exit 1; }
if systemctl is-active -q lab-customers; then
  systemctl stop lab-customers; sleep 2
  trap 'systemd-run -q --collect --unit=lab-customers --uid=nobody /opt/lab/incidents/06-out-of-connections/customers.sh' EXIT
fi
echo "For 28 seconds, 6 of the 10 database connections are busy. A customer who opens the shop now has to wait."
cd /; runuser -u postgres -- psql -q -d orders -c "BEGIN; LOCK TABLE products; SELECT pg_sleep(28); COMMIT" > /dev/null &
lock=$!; sleep 1
for _ in 1 2 3 4 5 6; do curl -s -m 60 -o /dev/null http://127.0.0.1:8080/api/products & asks+=($!); done
wait "$lock" "${asks[@]}"
echo "Finished. Every connection is free again."
