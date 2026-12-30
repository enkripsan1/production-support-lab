#!/bin/bash
# Normal traffic: an order every few seconds. Stopped by "lab reset 10".
while true; do
  curl -s -m 20 -o /dev/null -H 'Content-Type: application/json' -d "{\"customer\":\"Customer $((RANDOM % 5000))\",\"productId\":$((RANDOM % 4 + 1)),\"quantity\":1}" http://127.0.0.1:8080/api/orders
  sleep 5
done
