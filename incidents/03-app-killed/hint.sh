#!/bin/bash
case ${1:-1} in
  1) echo "The service says active. But for how long has it been running? Compare that with the last restart you know about.";;
  2) echo "The app wrote no error before it stopped. Something outside the app stopped it. The kernel, the centre of Linux, has its own log: sudo journalctl -k";;
  3) echo "How much memory does the server have, how much may Java use, and what else is running there? The fix needs two settings on the service: -Xmx for Java, and MemoryMax= for the whole service.";;
  *) echo "There are 3 hints. Example: sudo lab hint 03 2";;
esac
