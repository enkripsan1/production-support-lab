#!/bin/bash
LAB_SITE=; . /etc/practice-server; site=${LAB_SITE:-http://localhost}
fail=0
report() { if [ "$1" = 0 ]; then echo "PASS  $2"; else echo "TO DO $2"; fail=1; fi; }
used=$(df --output=ipcent /data | tail -1 | tr -dc 0-9)
[ "$used" -lt 80 ]; report $? "File slots on the data disk are below 80% (now $used%)"
if systemctl is-active -q warehouse-export.timer; then
  before=$(find /data/exports/warehouse -type f | wc -l)
  systemctl reset-failed warehouse-export.service 2>/dev/null  # allows several checks in a row
  systemctl start warehouse-export.service 2>/dev/null; sleep 1
  systemctl start warehouse-export.service 2>/dev/null; ran=$?
  after=$(find /data/exports/warehouse -type f | wc -l)
  [ $ran = 0 ] && [ $((after - before)) -le 5 ]; report $? "The export runs, and no longer creates a file for every order"
else report 0 "The export is stopped"; fi
[ "$(ls /data/invoices 2>/dev/null | wc -l)" -ge 1000 ]; report $? "The customer invoices are still there"
name="check-$(date +%s%N)"
for _ in 1 2 3 4 5; do
  curl -s -m 35 -o /dev/null -X POST -H 'Content-Type: application/json' -d "{\"customer\":\"$name\",\"productId\":1,\"quantity\":1}" "$site/api/orders" &
done; wait
saved=$(cd / && runuser -u postgres -- psql -d orders -Atc "SELECT count(*) FROM orders WHERE customer='$name'" 2>/dev/null)
[ "$saved" = 5 ]; report $? "All 5 test orders are saved in the database (${saved:-0} saved)"
files=$(grep -lsx "$name" /data/invoices/invoice-*.txt | wc -l)
[ "$files" = 5 ]; report $? "All 5 test orders have an invoice ($files found)"
[ $fail = 0 ] && echo "Incident resolved." || echo "Not finished yet."
exit $fail
