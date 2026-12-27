#!/bin/bash
# Light, steady customer traffic: some browsing, some orders. Stopped by "lab reset 02".
app=http://127.0.0.1:8080
while true; do
  timeout 40 ab -q -r -s 35 -n 60 -c 2 $app/api/products >/dev/null 2>&1
  timeout 40 ab -q -r -s 35 -n 5 -c 1 -p /run/order.json -T application/json $app/api/orders >/dev/null 2>&1
  sleep 2
done
