#!/bin/bash
case ${1:-1} in
  1) echo "The shop waits for about 30 seconds, and then says no. What is it waiting for? Read the newest errors in /data/logs/order-app.log, and look for the word: Connection";;
  2) echo "The app says that all 10 database connections are in use. Does the database agree? Ask it what each one is doing: sudo -u postgres psql -d orders -c \"SELECT pid, state, now() - state_change AS since, query FROM pg_stat_activity WHERE usename = 'order_app'\"";;
  3) echo "The connections are idle, but the app never gave them back. They all show the same last query. Find it in app/src/main/java/online/ordering/. What happens there when the order does not exist?";;
  *) echo "There are 3 hints. Example: sudo lab hint 06 2";;
esac
