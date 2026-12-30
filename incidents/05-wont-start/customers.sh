#!/bin/bash
# Normal traffic through the shop's front door: people browse and order. Stopped by "lab reset 05".
while true; do
  curl -s -m 10 -o /dev/null "$SITE/api/products"
  curl -s -m 10 -o /dev/null -X POST -H 'Content-Type: application/json' -d '{"customer":"Test customer","productId":3,"quantity":1}' "$SITE/api/orders"
  sleep 2
done
