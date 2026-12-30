#!/bin/bash
case ${1:-1} in
  1) echo "Some orders work, and some fail. Place one order with the discount code WELCOME10, and one without a code. What is different? And what changed today? Read: cat /opt/order-app/RELEASE-NOTES.txt";;
  2) echo "The log names the line: sudo grep -A 1 NullPointerException /data/logs/order-app.log | tail -n 2. But customers can't order now. Do you need to understand the line before you help them? The version before is still there: ls -l /opt/order-app";;
  3) echo "Before you go back, ask one question: did the new version change the database, and can the old version live with that? Then, in the lab folder: sudo ./release.sh undo. After that, correct the code, and test both kinds of order.";;
  *) echo "There are 3 hints. Example: sudo lab hint 08 2";;
esac
