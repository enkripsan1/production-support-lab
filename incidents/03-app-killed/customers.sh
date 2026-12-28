#!/bin/bash
# Busy-hour traffic: people browse, order and open receipts. Stopped by "lab reset 03".
app=http://127.0.0.1:8080; . /run/lab-03.conf
while true; do
  first=$((RANDOM * 32768 % (ORDERS - 600) + 1))
  curl -s -Z --parallel-max 6 -m 20 -o /dev/null "$app/api/orders/[$first-$((first + 599))]/receipt" 2>/dev/null
  timeout 20 ab -q -r -s 10 -n 200 -c 4 $app/api/products >/dev/null 2>&1
  timeout 20 ab -q -r -s 10 -n 10 -c 2 -p /run/order.json -T application/json $app/api/orders >/dev/null 2>&1
  sleep 3
done
