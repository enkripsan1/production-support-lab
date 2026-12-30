#!/bin/bash
# Makes two weeks of nightly backups with the real script. After five nights, a release adds a new table.
set -euo pipefail
here=/opt/lab/incidents/09-empty-backups; dir=/var/backups/shop; metrics=/var/lib/node-exporter
systemctl is-active -q postgresql@18-main && systemctl is-active -q order-app || { echo "Stopped: the server is not healthy. Run: sudo lab reset 09"; exit 1; }
[ ! -f /run/lab-09.conf ] && [ ! -d $dir ] || { echo "Incident 09 is already running. To start again, run: sudo lab reset 09"; exit 1; }
command -v crontab > /dev/null || { echo "Installing cron, the program that starts jobs at a fixed time."; apt-get install -y -qq cron > /dev/null; }
sql() { (cd /; runuser -u postgres -- psql -q -v ON_ERROR_STOP=1 -d orders "$@"); }
touch /run/lab-09.conf

# The monitoring reads small text files from this folder. Older labs don't have it yet
id shopbackup > /dev/null 2>&1 || useradd --system --shell /usr/sbin/nologin shopbackup
install -d -o shopbackup -g shopbackup -m 755 $dir $metrics
if ! grep -q 'collector.textfile.directory' /opt/ops/compose.yaml; then
  sed -i 's|"--web.listen-address=127.0.0.1:9100"|&, "--collector.textfile.directory=/host/var/lib/node-exporter"|' /opt/ops/compose.yaml
fi
(cd /opt/ops && docker compose up -d --no-deps node-exporter) > /dev/null 2>&1

install -D -m 755 $here/backup.sh /opt/shop/backup.sh
sql <<'SQL'
TRUNCATE orders RESTART IDENTITY;
CREATE ROLE shopbackup LOGIN;
GRANT SELECT ON ALL TABLES IN SCHEMA public TO shopbackup;
GRANT SELECT ON ALL SEQUENCES IN SCHEMA public TO shopbackup;
SQL
echo "Making two weeks of orders and nightly backups. This takes about 20 seconds."
last=0; [ "$(date -u +%H)" -ge 2 ] || last=1   # before 02:00, the newest backup is from yesterday
for n in $(seq 13 -1 0); do
  ago=$((n + last))
  if [ "$n" = 8 ]; then   # the release
    sql -c "SET ROLE order_app; CREATE TABLE loyalty_points (customer text PRIMARY KEY, points int NOT NULL); INSERT INTO loyalty_points SELECT 'Customer ' || i, i % 90 FROM generate_series(1, 400) i"
    printf 'Release: loyalty points\nLive since: %s 10:00 UTC\nNew: customers collect points with every order.\nDatabase: adds the table loyalty_points.\nTested: an order adds points.\n' "$(date -u -d "$((ago + 1)) days ago" +%F)" > /opt/order-app/RELEASE-NOTES.txt
  fi
  sql -c "INSERT INTO orders (customer, product_id, quantity, total, created_at) SELECT 'Customer ' || (random() * 5000)::int, 3, 1, 45.50, date_trunc('day', now()) - ($ago + 1) * interval '1 day' + n * interval '80 seconds' FROM generate_series(1, 1000) n"
  day=$(date -u -d "$ago days ago" +%F)
  (cd /; runuser -u shopbackup -- /opt/shop/backup.sh "$day" > /dev/null 2>&1)
  touch -d "$day 02:00:02 UTC" $dir/orders-"$day".sql.gz
done
printf '# The nightly backup of the shop, at 02:00\n0 2 * * * shopbackup /opt/shop/backup.sh > /dev/null 2>&1\n' > /etc/cron.d/shop-backup; chmod 644 /etc/cron.d/shop-backup
[ "$(find $dir -size -1k -o -size 1k | wc -l)" -ge 9 ] || { echo "The incident did not start. Run: sudo lab reset 09, then try again."; exit 1; }
echo
echo "REQUEST FROM THE MANAGER: We change the database server next week. Please confirm that we have a good backup from last night."
