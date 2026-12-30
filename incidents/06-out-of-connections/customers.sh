#!/bin/bash
# Normal traffic: people browse, order, and ask where their order is. Stopped by "lab reset 06".
# Now and then, somebody types a wrong order number.
app=http://127.0.0.1:8080
ask() { curl -s -m 40 -o /dev/null "$@"; }
buy() { while true; do ask -X POST -H 'Content-Type: application/json' -d @/run/order.json $app/api/orders; ask $app/api/products; sleep 2; done; }
track() { while true; do ask $app/api/delivery/$((RANDOM % 50 + 1)); sleep 1; done; }
typo() { while true; do sleep 15; ask $app/api/delivery/$((RANDOM + 9000000)); done; }
buy & buy & buy & buy & track & typo & wait
