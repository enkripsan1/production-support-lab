#!/bin/bash
case ${1:-1} in
  1) echo "The email says the app is down, but Linux says it is active. Both can be true. What is the app busy with? Start with: top";;
  2) echo "Don't restart yet: a restart deletes the evidence. Ask Java what every thread is doing right now: sudo systemctl kill -s QUIT order-app. The answer goes to /data/logs/order-app.log";;
  3) echo "Which line of our own code (online.ordering) is on almost every thread? Read that loop in app/src/main/java/online/ordering/. When does it stop, and does that ever happen for a whole month?";;
  *) echo "There are 3 hints. Example: sudo lab hint 04 2";;
esac
