#!/bin/bash
case ${1:-1} in
  1) echo "Is the whole shop slow, or only the report? Measure both with curl. Then, while the report runs, ask the database what it is doing: sudo -u postgres psql -d orders -c \"SELECT pid, state, now() - query_start AS runs_for, left(query, 60) AS query FROM pg_stat_activity WHERE usename = 'order_app'\"";;
  2) echo "The database is busy with one long query. Ask it for its plan: put the word EXPLAIN before the query from app/src/main/java/online/ordering/QuietCustomers.java. Look for the words Seq Scan. How many orders are in that table today?";;
  3) echo "For each of the 400 business customers, the database reads the whole orders table. An index on the customer and the date lets it go straight to the last order. Which kind of CREATE INDEX does not make new orders wait?";;
  *) echo "There are 3 hints. Example: sudo lab hint 07 2";;
esac
