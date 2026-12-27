#!/bin/bash
# Sends new orders to the warehouse: one file per run. Runs every minute.
# If a run fails, the next run sends the same orders again, so the warehouse must ignore repeats.
set -euo pipefail
out=/data/exports/warehouse; mark=/var/lib/warehouse-export/last-order
last=$(cat "$mark" 2>/dev/null || echo 0)
run=$(date +%Y%m%d-%H%M%S)
# The newest 30 seconds wait for the next run, because an order may still be saving.
psql -d orders -AtF ' ' -c "SELECT o.id, json_build_object('order', o.id, 'product', p.name, 'quantity', o.quantity) FROM orders o JOIN products p ON p.id = o.product_id WHERE o.id > $last AND o.created_at < now() - interval '30 seconds' ORDER BY o.id" > "$out/.new"
count=$(wc -l < "$out/.new")
if [ "$count" -gt 0 ]; then
  next=$(tail -n 1 "$out/.new" | cut -d' ' -f1)
  cut -d' ' -f2- "$out/.new" > "$out/.part"
  mv "$out/.part" "$out/orders-$run.json"   # the warehouse only ever sees a finished file
  echo "$next" > "$mark"
fi
echo "Export $run finished: $count new orders"
