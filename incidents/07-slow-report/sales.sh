#!/bin/bash
# One person in the sales team opens the report again and again. Stopped by "lab reset 07".
while true; do curl -s -m 110 -o /dev/null http://127.0.0.1:8080/api/reports/quiet-customers; sleep 5; done
