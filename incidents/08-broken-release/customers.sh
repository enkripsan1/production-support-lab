#!/bin/bash
# Normal traffic: people browse and order. One order in six has a discount code. Stopped by "lab reset 08".
app=http://127.0.0.1:8080
order() { curl -s -m 20 -o /dev/null -X POST -H 'Content-Type: application/json' -d @"$1" $app/api/orders; }
while true; do
  for _ in 1 2 3 4 5; do order /run/order.json; curl -s -m 20 -o /dev/null $app/api/products; sleep 2; done
  order /run/order-code.json; sleep 2
done
