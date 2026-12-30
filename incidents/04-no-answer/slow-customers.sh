#!/bin/bash
# Tests the alert: 60 customers with a very slow connection. Each one keeps a worker busy for up to 20 seconds.
# The shop has 200 workers, so real customers can still order. It stops by itself after about a minute.
for _ in 1 2 3; do
  for _ in $(seq 60); do
    sleep 19 | curl -s -m 19 -o /dev/null -X POST -H 'Content-Type: application/json' -T - http://127.0.0.1:8080/api/orders &
  done; wait
done
