#!/bin/bash
# Sends orders to the warehouse: one small file per order. Runs every minute.
set -euo pipefail
out=/data/exports/warehouse
run=$(date +%Y%m%d-%H%M%S)
psql -d orders -AtF ' ' -c "SELECT o.id, json_build_object('order', o.id, 'product', p.name, 'quantity', o.quantity) FROM orders o JOIN products p ON p.id = o.product_id ORDER BY o.id" |
while read -r id json; do
  echo "$json" > "$out/order-$id-$run.json"
done
echo "Export $run finished"
