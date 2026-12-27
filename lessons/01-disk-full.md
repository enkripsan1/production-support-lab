# Incident 01: commands from the video

**This page contains the answer.** Try the incident first: `sudo lab break 01`

Your numbers will be different from the video.

## Investigate

| Command | What to look for |
|---|---|
| `systemctl is-active nginx order-app postgresql@18-main` | Usually three times `active`. On some machines the database has already stopped |
| `df -h` | `/data` is 100% full, the main disk is not |
| `sudo grep "could not extend" /var/log/postgresql/postgresql-18-main.log \| tail -n 2` | "No space left on device" |
| `sudo du -xh --max-depth=1 /data \| sort -h` | The logs folder uses the most space |
| `sudo ls -lh /data/logs` | One very large file |
| `sudo tail -n 5000 /data/logs/order-app.log \| head -n 4` | Almost every line says DEBUG |

## The wrong turn

```bash
sudo rm /data/logs/order-app.log
```

```bash
df -h /data
```

The disk is still full. The file has no name now, but Java still has it open:

```bash
sudo lsof -nP -a +L1 /data
```

## Fix

```bash
sudo sed -i 's/LOG_LEVEL=debug/LOG_LEVEL=info/' /etc/order-app/settings.conf
```

```bash
sudo systemctl restart order-app
```

```bash
df -h /data
```

Then check the database:

```bash
systemctl is-active postgresql@18-main
```

If it doesn't say `active`, start it:

```bash
sudo systemctl restart postgresql@18-main
```

```bash
sudo grep "ready to accept" /var/log/postgresql/postgresql-18-main.log | tail -n 1
```

Place an order in the shop, then find it. Change `1` to your order number:

```bash
sudo -u postgres psql -d orders -c "SELECT id, customer, total FROM orders WHERE id = 1"
```

## Prevent

Log rotation. Run this from the `lab` folder:

```bash
sudo install -m 644 solutions/01-disk-full/order-app.logrotate /etc/logrotate.d/order-app
```

```bash
sudo logrotate --debug /etc/logrotate.d/order-app
```

Disk alert in Grafana (Alerting, Alert rules, New alert rule):

| Box | Value |
|---|---|
| Name | `Disk is over 80% full` |
| Query (choose Code) | see below |
| Condition | Is above `80` |
| Folder | Order platform |
| Evaluation group | New group `disks`, every 10s |
| Pending period | 1m |
| Contact point | On-call email |
| Summary | `{{ $labels.mountpoint }} is over 80% full. Find out what is growing before it fills up.` |

```text
100 - 100 * node_filesystem_avail_bytes{fstype="ext4"} / node_filesystem_size_bytes
```

Test the alert, wait for the email, then remove the test file. The video uses 650 MB. This uses 700 MB, so it goes safely over 80%:

```bash
sudo fallocate -l 700M /data/alert-test.img
```

```bash
sudo rm /data/alert-test.img
```

## Finish

```bash
sudo lab check 01
```

```bash
sudo lab reset 01
```

`reset` also removes your log rotation file, so you can practise again.
