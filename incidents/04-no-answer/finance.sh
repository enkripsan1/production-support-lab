#!/bin/bash
# Month end: eight people have the finance page open. Like the real page (/report.html), each one
# gives up after 5 seconds and tries again, until it gets the report or hears that reports are off.
page() {
  while true; do
    code=$(curl -s -m 5 -o /dev/null -w '%{http_code}' 'http://127.0.0.1:8080/api/reports/weekly-sales?from=2026-11-01&to=2026-12-01')
    case $code in 200|404) return;; esac
    sleep 1
  done
}
for _ in 1 2 3 4 5 6 7 8; do page & done; wait
