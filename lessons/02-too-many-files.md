# Incident 02: commands from the video

**This page contains the answer.** Try the incident first: `sudo lab break 02`

Your numbers will be different from the video.

**The `lab` folder** is where you cloned the files. In a new terminal, run `cd ~/lab` first.

Run `reset` on the same day. The export keeps making files until you stop it.

## Investigate

| Command | What to look for |
|---|---|
| `systemctl is-active nginx order-app postgresql@18-main` | Three times `active` |
| `sudo grep 'invoice' /data/logs/order-app.log \| tail -n 1` | "No space left on device" |
| `df -h / /data` | The data disk has free space |
| `sudo touch /data/test-file` | Even an empty file fails |
| `df -i /data` | 100% of the inodes are used |
| `sudo du --inodes --summarize /data/postgresql /data/invoices /data/exports/warehouse` | The warehouse folder has almost all the files |
| `sudo ls -l /data/exports/warehouse \| head -n 5` | Tiny files, one order each |
| `sudo ls /data/exports/warehouse \| grep -c '^order-1-'` | Order 1 was exported many times |
| `systemctl list-timers warehouse-export.timer --no-pager` | The job runs every minute |
| `cat /opt/warehouse-export/export.sh` | It exports every order, every time |

## The question we ask the AI

This is the full question from the video. Use your own numbers. Never paste passwords, customer data or internal names.

~~~text
I support a Java app on an Ubuntu server. It can't save new files.

What I saw: the app log says "No space left on device". An empty file made with touch fails with the same error.
What I checked: df -h shows /data at 39%, with 527 MB free. df -i shows /data at 100%, with 0 free.

Give me the most likely cause, and one read-only command to find where the files are. Do not suggest deleting anything yet.
~~~

Claude gave us this command. It counts the files in every folder:

```bash
sudo du --inodes -xS /data | sort -rn | head -20
```

## Fix

The files belong to the warehouse team. Ask first, and get the change approved. Then stop the job:

```bash
sudo systemctl stop warehouse-export.timer
```

```bash
systemctl is-active warehouse-export.timer
```

Back up the files on the main disk, and check the backup:

```bash
sudo tar -czf /var/tmp/warehouse-exports.tar.gz -C /data/exports warehouse
```

```bash
sudo find /data/exports/warehouse -type f | wc -l
```

```bash
sudo tar -tzf /var/tmp/warehouse-exports.tar.gz | grep -c json
```

```bash
sudo tar --compare -zf /var/tmp/warehouse-exports.tar.gz -C /data/exports && echo 'Backup matches'
```

Only delete when the backup matches:

```bash
sudo find /data/exports/warehouse -name 'order-*.json' -delete
```

```bash
df -i /data
```

**Undo:** if the warehouse needs the files, put them back on the main disk, not on `/data`. Keep the old job stopped:

```bash
sudo mkdir -p /var/tmp/restore && sudo tar -xzf /var/tmp/warehouse-exports.tar.gz -C /var/tmp/restore
```

Place an order in the shop, then check the order and its invoice. Change `1` to your order number:

```bash
sudo -u postgres psql -d orders -c "SELECT id, customer, total FROM orders WHERE id = 1"
```

```bash
sudo cat /data/invoices/invoice-1.txt
```

Did the database have a problem during the incident?

```bash
sudo grep -E 'PANIC|ready to accept' /var/log/postgresql/postgresql-18-main.log | tail -n 10
```

`PANIC` means that the database crashed. `ready to accept` means that it started again. There can be more than one pair. **No `PANIC` on your server?** That's fine. The crash doesn't happen every time.

At work, send the update to the business as soon as orders work. Don't wait for the prevention work.

## Prevent

The corrected job and the clean-up rule are new changes, so at work they need their own approval. Run these from the `lab` folder. First, the corrected job. Read it before you install it: [export.sh](../solutions/02-too-many-files/export.sh)

```bash
sudo install -m 755 solutions/02-too-many-files/export.sh /opt/warehouse-export/export.sh
```

```bash
sudo systemctl start warehouse-export.service; ls /data/exports/warehouse
```

```bash
journalctl -u warehouse-export -n 20 -o cat --no-pager | grep Export | tail -n 1
```

One file, with all the orders. The corrected job has no memory of the old one, so its first run starts from order 1. The warehouse must ignore repeats. After that, it sends only new orders.

The video also makes one run fail on purpose, to show that no order gets lost. You don't need to repeat that test.

Now start the timer again:

```bash
sudo systemctl start warehouse-export.timer
```

Next, the clean-up rule. It removes export files after seven days:

```bash
sudo install -m 644 solutions/02-too-many-files/warehouse-export.tmpfiles /etc/tmpfiles.d/warehouse-export.conf
```

Test it with an empty file that is eight days old:

```bash
sudo touch -d '8 days ago' /data/exports/warehouse/orders-old-test.json
```

```bash
sudo systemd-tmpfiles --clean /etc/tmpfiles.d/warehouse-export.conf; ls -l /data/exports/warehouse
```

Then the new alert. In Grafana, duplicate the disk alert from incident 01, and change:

| Box | Value |
|---|---|
| Name | `Disk has used over 80% of its inodes` |
| Query | see below |
| Summary | `{{ $labels.mountpoint }} is running out of inodes. Find the folder with the most files.` |

The summary in the video is a little different. This one also names the disk.

```text
100 - 100 * node_filesystem_files_free{fstype="ext4"} / node_filesystem_files
```

Test the alert. Remove the test files as soon as the email arrives, because the export is still making files. The video uses 50,000 files. This uses 53,000, so it goes over 80% even on a clean lab:

```bash
sudo sh -c "mkdir /data/alert-test && cd /data/alert-test && seq 53000 | xargs touch"
```

```bash
sudo find /data/alert-test -type f -empty -delete; sudo rmdir /data/alert-test; df -i /data
```

## The records

These are the texts from the video. Write your own, with your own times and numbers.

| Record | Text |
|---|---|
| Ticket | **New orders are failing for all customers.** Alert: Orders are failing, 07:39 UTC. Our test order failed: "We could not complete your request." Dashboard: failed orders are rising, saved orders are at zero. No workaround |
| Change | **EMERGENCY: pause the warehouse export and clear its files.** What: stop the export, back up its files, delete them. Risk: the warehouse gets no new orders until the job is corrected. Undo: restore the files on another disk, keep the old job stopped. Check: place an order |
| Solution | An export job used every inode. We stopped it, and cleared its files. Test order [number] is saved. |
| Problem | **Export job can use every inode and stop orders.** Root cause: every run sent every order again, one file each. Nobody checked the file count. No inode alert. Action: check the file count of every new job before it goes live. Owner: warehouse team. Due: 3 January |

## Finish

```bash
sudo lab check 02
```

```bash
sudo lab reset 02
```

`reset` also removes the corrected job and the clean-up rule, so you can practise again.
