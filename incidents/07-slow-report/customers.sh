#!/bin/bash
# Normal traffic: people browse and order. Stopped by "lab reset 07".
app=http://127.0.0.1:8080
while true; do
  curl -s -m 40 -o /dev/null -X POST -H 'Content-Type: application/json' -d @/run/order.json $app/api/orders
  curl -s -m 40 -o /dev/null $app/api/products; sleep 1
done
