#!/bin/bash
case ${1:-1} in
  1) echo "The shop is healthy, so look at the data. Count the orders for each product. What ran on the database today? Look in /opt/shop/changes.";;
  2) echo "Don't load the backup into the live database: customers have ordered since 02:00. Load it into a new, empty database called rescue, and compare. Copy back only what is missing.";;
  3) echo "Orders from after 02:00 are not in the backup. But the shop writes a file for every order: ls /data/invoices | head. Number, customer, product, quantity and total are in the file, and the time of the file is the time of the order. The load test orders must stay deleted.";;
  *) echo "There are 3 hints. Example: sudo lab hint 10 2";;
esac
