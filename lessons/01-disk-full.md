# Incident 01: commands from the video

**This page contains the answer.** Try the incident first: `sudo lab break 01`

Your numbers will be different from the video.

**The `lab` folder** is where you cloned the files. In a new terminal, run `cd ~/lab` first.

## Investigate

| Command | What to look for |
|---|---|
| `systemctl is-active nginx order-app postgresql@18-main` | Usually three times `active`. On some machines the database has already stopped |
| `df -h` | `/data` is 100% full, the main disk is not |
| `sudo grep "could not extend" /var/log/postgresql/postgresql-18-main.log \| tail -n 2` | "No space left on device" |
| `sudo du -xh --max-depth=1 /data \| sort -h` | The logs folder uses the most space |
| `sudo ls -lh /data/logs` | One very large file |
| `sudo tail -n 5000 /data/logs/order-app.log \| head -n 4` | Almost every line says DEBUG. `tail` takes the last 5,000 lines, and `head` shows the first four of them. The very last lines can be cut off, because the disk is full |
| `sudo grep -c DEBUG /data/logs/order-app.log` | How many lines say DEBUG. A very large number |
| `sudo cat /etc/order-app/settings.conf` | `LOG_LEVEL=debug`. This is the setting that fills the log |

Is the log still growing? Run this twice, 10 seconds apart. When the disk is completely full, it can't grow any more:

```bash
sudo ls -lh /data/logs/order-app.log
```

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

## The question we ask the AI

This is the full question from the video. Use your own numbers. Never paste passwords, customer data or internal names.

~~~text
I support a Java app on an Ubuntu server. The database can't save new orders.

What I saw: df -h shows /data at 100%. One app log was using 788 MB.
What I did: I deleted that log with rm. The app is still running.
What happened: df -h still shows 100%, but du no longer finds the file.

Give me the most likely cause, and one read-only command to prove it. Do not suggest deleting or restarting anything yet.
~~~

## Fix

Get the change approved first. The restart stops the shop for about 10 seconds. To undo it, set `LOG_LEVEL=debug` again and restart.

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

This time can be from during the incident, before your fix. That's fine. It means that the database started again by itself, and has stayed up since.

Place an order in the shop, then find it. Change `1` to your order number:

```bash
sudo -u postgres psql -d orders -c "SELECT id, customer, total FROM orders WHERE id = 1"
```

Does it also say `could not change directory`? That is harmless. The database user can't open your folder, but the answer is correct.

Check that the log now grows slowly. Run this twice, about 20 seconds apart:

```bash
sudo ls -lh /data/logs/order-app.log
```

**If you haven't deleted the log yet,** there is a better way. Save the lines you need first, because this can't be undone. Then empty the file. The app keeps running, and the space comes back at once. You still need to correct the log level:

```bash
sudo tail -n 1000 /data/logs/order-app.log | sudo tee /var/tmp/order-app-last-lines.log > /dev/null
```

```bash
sudo truncate -s 0 /data/logs/order-app.log
```

Check the file name twice. Only do this to a log, never to a database file.

At work, send the update to the business as soon as orders work. Don't wait for the prevention work.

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

The summary in the video is a little shorter. This one also names the disk.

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

## The records

These are the texts from the video. Write your own, with your own times and numbers.

| Record | Text |
|---|---|
| Ticket | **Customers cannot place orders in the shop.** Source: E-Mail. Urgency and impact: Very high |
| Change | **EMERGENCY: turn off debug logging and restart order-app.** Risk: the shop is down for about 10 seconds. Undo: set debug back, restart. Check: place an order |
| Solution | Debug logging filled the data disk. Set it to info and restarted. Test order [number] is saved. |
| Problem | **Debug log can fill the data disk and stop orders.** Every action has an owner and a date |

## Finish

```bash
sudo lab check 01
```

```bash
sudo lab reset 01
```

`reset` also removes your log rotation file, so you can practise again. It does not remove your alert in Grafana. You need that alert in the next lessons.
