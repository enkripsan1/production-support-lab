#!/bin/bash
case ${1:-1} in
  1) echo "The monitoring says the order app is up. But customers don't talk to the order app directly. Which program do they reach first? Ask Linux what failed to start: systemctl --failed";;
  2) echo "The web server, Nginx, writes the reason in its log. Read this start only: sudo journalctl -u nginx -b";;
  3) echo "The error names a file and a line. Nginx noticed the problem there, but the mistake can be just before it. Compare the end of each line. Somebody added the new line for a reason, so correct it, and don't delete it. Then test before you start: sudo nginx -t";;
  *) echo "There are 3 hints. Example: sudo lab hint 05 2";;
esac
