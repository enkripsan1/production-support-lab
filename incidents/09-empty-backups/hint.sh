#!/bin/bash
case ${1:-1} in
  1) echo "A file exists for every night. But look at more than the names: ls -l /var/backups/shop. When did the size change? What else happened on that day? Read: cat /opt/order-app/RELEASE-NOTES.txt";;
  2) echo "cat /etc/cron.d/shop-backup shows where the error messages go. Run the backup yourself, as the same user, and keep the messages: cd /tmp && sudo -u shopbackup pg_dump orders > /dev/null";;
  3) echo "The backup user can't read the new table. Give it the right to read every table, now and in the future: the role pg_read_all_data. Then correct the script, so a failed backup can't look like a good one. And prove the new backup: restore it into an empty test database.";;
  *) echo "There are 3 hints. Example: sudo lab hint 09 2";;
esac
