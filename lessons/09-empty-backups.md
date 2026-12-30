# Incident 09: commands from the video

**This page contains the answer.** Try the incident first: `sudo lab break 09`

It starts in less than a minute. Your dates and numbers will be different from the video. The two weeks of backups are made on purpose, with the real backup script.

Copy the commands from the page on GitHub, not from the file in your terminal.

## Investigate

There is no alert, and the shop works. The manager asks a question: "We change the database server next week. Please confirm that we have a good backup from last night."

```bash
ls -l /var/backups/shop
```

There is a file for every night. But look at the size, the number before the date. The first five files grow a little every night. The last nine have 20 bytes. That is an empty file, packed.

**The usual checks don't help here.** This one tests if the packed file is damaged:

```bash
gunzip -t "$(ls /var/backups/shop/*.gz | tail -n 1)"; echo "result: $?"
```

`0` means "no problem". The file is not damaged. There is just nothing in it:

```bash
gunzip -c "$(ls /var/backups/shop/*.gz | tail -n 1)" | wc -c
```

**Tell the manager now.** The honest answer is: "No. The last good backup is nine days old." Do this before you know the cause, because they may want to stop other work. And copy the last good file, so that nobody cleans it up. This command finds your last big file:

```bash
sudo cp -p "$(find /var/backups/shop -name '*.gz' -size +2k | sort | tail -n 1)" /var/tmp/
```

**This is not a second backup.** The copy is on the same server. It helps if somebody deletes a file, but not if the disk or the server is lost.

Now look at the job. `cron` is the program that starts jobs at a fixed time:

```bash
cat /etc/cron.d/shop-backup
```

| Part | Meaning |
|---|---|
| `0 2 * * *` | Minute 0, hour 2, every day |
| `shopbackup` | The user that runs the job |
| `/opt/shop/backup.sh` | The script |
| `> /dev/null 2>&1` | Throw away every message, and every error |

So nobody could see an error. Read the script:

```bash
cat /opt/shop/backup.sh
```

`pg_dump` reads the database, and `gzip` packs it. Run only the first part yourself, as the same user, and keep the error messages:

```bash
cd /tmp && sudo -u shopbackup pg_dump orders > /dev/null
```

`permission denied for table loyalty_points`. One table that the backup user can't read, and the whole backup stops.

What changed on the day of the last good backup?

```bash
cat /opt/order-app/RELEASE-NOTES.txt
```

A release added that table.

**Why did the script say nothing?** In a pipe like `pg_dump | gzip`, the shell only looks at the last program. `gzip` packed "nothing" without a problem. So the script ended with "Backup finished".

## The question we ask the AI

The first question in the video is short:

~~~text
Our nightly PostgreSQL backup on an Ubuntu server still makes a new file every night. But since nine days, each file is only 20 bytes. How do I fix it?
~~~

This is the full second question. Use your own dates. Never paste passwords, customer data or internal names.

~~~text
I support a shop with a PostgreSQL 18 database on an Ubuntu server. The nightly backup still makes a file every night, but the last nine files are only 20 bytes.

What I saw: the last good backup is from 20 December. On that day, a release added a new table, loyalty_points. The database user of the app owns it.
What I checked: this is the job in /etc/cron.d:

0 2 * * * shopbackup /opt/shop/backup.sh > /dev/null 2>&1

This is the script:

day=${1:-$(date +%F)}
file=/var/backups/shop/orders-$day.sql.gz
pg_dump orders | gzip > "$file"
echo "Backup finished: $file"

The script ends with exit code 0. When I run pg_dump as the same user, I see: "ERROR: permission denied for table loyalty_points".

Customers are ordering while I work. Explain the cause in simple words. Tell me the safest fix, so the next new table doesn't break the backup again. Tell me what to change in the script, how to prove that a backup is good, and how to notice a missing backup next time.
~~~

## Fix

Get the change approved. First, let the backup user read every table:

```bash
sudo -u postgres psql -d orders -c "GRANT pg_read_all_data TO shopbackup"
```

**Why not only the new table?** We tried that in our lab. The backup worked again, until the next new table. This role can read all tables, also the ones that don't exist yet. It can't change anything. We tried to delete an order with it, and got "permission denied".

**It's a trade-off.** This is more than the backup needs today: it can read all customer data. You get a backup that doesn't break with the next new table. The manager should know this before they approve. And protect this user and its backup files.

Then put the corrected script in place. Compare the two versions first. Lines with `-` go out, and lines with `+` come in. Run these from the `lab` folder:

```bash
cd ~/lab && diff -u /opt/shop/backup.sh solutions/09-empty-backups/backup.sh
```

```bash
sudo install -m 755 solutions/09-empty-backups/backup.sh /opt/shop/backup.sh
```

| New line | What it does |
|---|---|
| `set -euo pipefail` | Stops at the first error, also inside a pipe |
| `umask 077` | Only the backup user can open the new files. They hold all customer data |
| `"$file.part"` | An unfinished backup doesn't get the real name |
| `trap 'rm -f ...' EXIT` | Removes the unfinished file at the end, also after an error |
| `grep -q 'PostgreSQL database dump complete'` | `pg_dump` writes this at the end. If it is missing, the backup is not complete |
| `metric=...` and `chmod 644` | Tells the monitoring when the last good backup was made |

Keep the messages. This creates a log file, and changes the job:

```bash
sudo install -o shopbackup -g shopbackup -m 640 /dev/null /var/log/shop-backup.log
```

```bash
sudo sed -i 's|> /dev/null 2>&1|>> /var/log/shop-backup.log 2>\&1|' /etc/cron.d/shop-backup
```

Make a good backup now. Don't wait for the night:

```bash
cd /tmp && sudo -u shopbackup /opt/shop/backup.sh
```

## Prove it

**A backup is only proven when you have restored it.** Never restore into the live database. Make an empty test database:

```bash
sudo -u postgres createdb restore_test
```

```bash
(set -o pipefail; sudo gunzip -c "$(ls /var/backups/shop/*.gz | tail -n 1)" | sudo -u postgres psql -q -v ON_ERROR_STOP=1 -d restore_test > /dev/null; echo "result: $?")
```

`0` means that both programs worked: the file was unpacked, and every line was loaded. Without `set -o pipefail`, you would only see the result of the last program. That is the same trap as in the backup script. Now compare the two databases:

```bash
for db in orders restore_test; do sudo -u postgres psql -d $db -Atc "SELECT current_database(), (SELECT count(*) FROM orders), (SELECT sum(total) FROM orders), (SELECT count(*) FROM loyalty_points)"; done
```

The numbers are the same. On a busy shop, the live database can have a few newer orders. Then remove the test database. **Check the name twice before you press Enter:**

```bash
sudo -u postgres dropdb restore_test
```

**Does the job work at night, too?** `cron` starts it in a different way than you do. So look at the log and the files again the next morning, before you close the ticket. In the lab, you don't have to wait.

**Only do this on your practice machine.** On a real server, wait for the night, or ask for a change. First, keep a copy of the file:

```bash
sudo cp -p /etc/cron.d/shop-backup /var/tmp/shop-backup.cron
```

This lets the job run every minute:

```bash
sudo sed -i 's|^0 2 |* * |' /etc/cron.d/shop-backup
```

Wait a minute or two, and read the log. You should see "backup finished" with the new time:

```bash
sudo tail -n 4 /var/log/shop-backup.log
```

Then put the copy back, and check that the line starts with `0 2` again:

```bash
sudo cp -p /var/tmp/shop-backup.cron /etc/cron.d/shop-backup && cat /etc/cron.d/shop-backup
```

## Prevent

**1. An alert for the backup that did not happen.** An error message is not enough. If the job never starts, there is no error. So ask the other way round: how old is the last **good** backup?

In Grafana, duplicate the alert "Orders are failing". Grafana asks if you want to copy a "provisioned" rule. That only means that it came with the lab. Choose **Copy**. Then change the boxes below.

| Box | Value |
|---|---|
| Name | `The last good backup is too old` |
| Query (choose Code) | `(time() - shop_backup_last_success_timestamp_seconds) / 3600` |
| Condition | Is above `26` |
| Folder | Order platform |
| Evaluation group | The box is empty. Click **New evaluation group**: name `backups`, every `10s` |
| Pending period | None |
| Configure no data and error handling | Alert state if no data: `Alerting` |
| Notifications | Leave "Default policy". It already sends to On-call email |
| Summary | `No good backup for more than 26 hours. Look in /var/log/shop-backup.log.` |

**Why 26 hours?** One day, and two hours for a slow night.

**Why "Alerting" for no data?** In the other lessons, we used "Keep Last State". Here, no number means that nobody knows if there is a backup. That is already a problem.

Test it. This says that the last good backup is 30 hours old:

```bash
echo "shop_backup_last_success_timestamp_seconds $(( $(date +%s) - 108000 ))" | sudo tee /var/lib/node-exporter/shop-backup.prom
```

The email arrives in about a minute. Then make a new backup, and the alert ends by itself after some minutes:

```bash
cd /tmp && sudo -u shopbackup /opt/shop/backup.sh
```

**2. Restore a backup every month,** into a test database, and write down how long it takes. Then you also know how long the business has to wait on a bad day.

**3. Keep a copy somewhere else.** Our backups are on the same server as the shop. If the server is lost, both are gone. This lab has only one server, but your company needs a second place.

## The records

Example texts. Write your own, with your own times and numbers.

| Record | Text |
|---|---|
| Ticket | **No good database backup since [date].** Found during a check for the server change. A file is made every night, but the last nine are empty. Customers are not affected. If we lose the database today, we lose every order since [date] |
| Change | **Repair the nightly backup.** What: let the backup user read all tables, and replace the backup script. Risk: more reading on the database for a short time. This user can now read all customer data. Undo: take the role away, and put the old script back |
| Solution | A release added a table that the backup user couldn't read. The script hid the error. Both are corrected. The backup from [time] is restored in a test database, and [number] orders match. The job also ran by itself on [date] at 02:00 |
| Problem | **Backups failed for nine nights, and nobody knew.** 1. Alert when the last good backup is older than 26 hours. Monitoring, [date]. 2. Restore test every month. Database team, [date]. 3. Copy every backup to a second place. Infrastructure, [date]. 4. Check all other jobs that send their errors to `/dev/null`. Support, [date] |

## Finish

```bash
sudo lab check 09
```

**Did you add the alert? Delete it now in Grafana.** After the reset, there is no backup job any more, so the alert would send emails.

```bash
sudo lab reset 09
```

`reset` deletes all practice orders, the backups and the backup job.
