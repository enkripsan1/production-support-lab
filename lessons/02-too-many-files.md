# Incident 02: commands from the video

**This page contains the answer.** Try the incident first: `sudo lab break 02`

Your numbers will be different from the video.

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

Place an order in the shop, then check the order and its invoice. Change `1` to your order number:

```bash
sudo -u postgres psql -d orders -c "SELECT id, customer, total FROM orders WHERE id = 1"
```

```bash
sudo cat /data/invoices/invoice-1.txt
```

Did the database have a problem during the incident?

```bash
sudo grep -E 'PANIC|ready to accept' /var/log/postgresql/postgresql-18-main.log | tail -n 2
```

## Prevent

Run these from the `lab` folder. First, the corrected job. Read it before you install it: [export.sh](../solutions/02-too-many-files/export.sh)

```bash
sudo install -m 755 solutions/02-too-many-files/export.sh /opt/warehouse-export/export.sh
```

```bash
sudo systemctl start warehouse-export.service; ls /data/exports/warehouse
```

```bash
journalctl -u warehouse-export -n 20 -o cat --no-pager | grep Export | tail -n 1
```

One file, with all the waiting orders. Now start the timer again:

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

```text
100 - 100 * node_filesystem_files_free{fstype="ext4"} / node_filesystem_files
```

Test the alert, wait for the email, then remove the test files. The video uses 50,000 files. This uses 53,000, so it goes over 80% even on a clean lab:

```bash
sudo sh -c "mkdir /data/alert-test && cd /data/alert-test && seq 53000 | xargs touch"
```

```bash
sudo find /data/alert-test -type f -empty -delete; sudo rmdir /data/alert-test; df -i /data
```

## Finish

```bash
sudo lab check 02
```

```bash
sudo lab reset 02
```

`reset` also removes the corrected job and the clean-up rule, so you can practise again.
