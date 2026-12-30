#!/bin/bash
dir=/var/backups/shop; fail=0; cd /
report() { if [ "$1" = 0 ]; then echo "PASS  $2"; else echo "TO DO $2"; fail=1; fi; }
pg() { runuser -u postgres -- "$@"; }
[ -f /run/lab-09.conf ] || { echo "Incident 09 is not running. Start it with: sudo lab break 09"; exit 1; }
runuser -u shopbackup -- pg_dump orders > /dev/null 2>&1; report $? "The backup user can read every table"
new=$(ls -t $dir/*.sql.gz 2>/dev/null | head -n 1); trap 'pg dropdb --if-exists lab_check 2>/dev/null' EXIT
pg dropdb --if-exists lab_check 2>/dev/null; pg createdb lab_check
gunzip -c "$new" 2>/dev/null | pg psql -q -v ON_ERROR_STOP=1 -d lab_check > /dev/null 2>&1
got=$(pg psql -d lab_check -Atc "SELECT (SELECT count(*) FROM orders) || ' orders, ' || (SELECT count(*) FROM loyalty_points) || ' loyalty rows'" 2>/dev/null)
[ "${got%% *}" -ge 14000 ] 2>/dev/null; report $? "The newest backup can be restored (${got:-nothing in it})"
[ -n "$(find "$new" -mmin -720 2>/dev/null)" ]; report $? "The newest backup is from today"
# Port 1 has no database, so this backup must fail, and must say so
runuser -u shopbackup -- env PGPORT=1 /opt/shop/backup.sh lab-check > /dev/null 2>&1; code=$?
[ $code != 0 ] && [ ! -e $dir/orders-lab-check.sql.gz ]; report $? "A failed backup reports an error, and leaves no file that looks good"
rm -f $dir/orders-lab-check.sql.gz $dir/orders-lab-check.sql.gz.part
grep -Eq '^0 2 \* \* \* +shopbackup +/opt/shop/backup.sh' /etc/cron.d/shop-backup && ! grep -v '^#' /etc/cron.d/shop-backup | grep -q '/dev/null'; report $? "The job still runs at 02:00, and its messages are kept"
at=$(curl -s -m 5 http://127.0.0.1:9100/metrics | awk '/^shop_backup_last_success_timestamp_seconds/ {printf "%d", $2}')
[ $(( $(date +%s) - ${at:-0} )) -lt 43200 ]; report $? "The monitoring knows when the last good backup was made"
[ $fail = 0 ] && echo "Incident resolved." || echo "Not finished yet."
exit $fail
