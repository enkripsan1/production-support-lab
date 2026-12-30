#!/bin/bash
# Normal traffic: people browse and order. Stopped by "lab reset 04".
app=http://127.0.0.1:8080
while true; do
  timeout 30 ab -q -r -s 30 -n 100 -c 2 $app/api/products >/dev/null 2>&1
  timeout 30 ab -q -r -s 30 -n 5 -c 1 -p /run/order.json -T application/json $app/api/orders >/dev/null 2>&1
  sleep 2
done
