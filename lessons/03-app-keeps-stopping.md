# Incident 03: commands from the video

**This page contains the answer.** Try the incident first: `sudo lab break 03`

Your numbers will be different from the video. This incident starts with a customer's call, not with an alert email. The server can be slow for up to 20 seconds each time the app is killed. If your terminal stops, wait.

Copy the commands from the page on GitHub, not from the file in your terminal.

**The `lab` folder** is where you cloned the files. In a new terminal, run `cd ~/lab` first.

**Stopping early?** Run `sudo lab reset 03`. Did the machine restart during the incident? The memory setting stays, but the practice customers stop. Run `reset`, then `break` again.

**Only in our lab:** `break` changes one Linux setting (`min_ttl_ms`), so Linux acts sooner when memory runs out, and your machine doesn't freeze for minutes. A real server can be slow for much longer.

## Investigate

| Command | What to look for |
|---|---|
| `systemctl is-active nginx order-app postgresql@18-main` | Usually three times `active` |
| `systemctl status order-app --no-pager -n 0` | Look at `Active: ... ago`. It started a very short time ago |
| `systemctl show -p NRestarts order-app` | How many times systemd started it again. Run it again after four minutes |
| `sudo grep -B 14 'Starting OrderApp' /data/logs/order-app.log \| tail -n 15` | The lines before the last start. There is no error and no `Shutdown completed`. If you see it, the app is still starting: wait 10 seconds and try again |
| `sudo grep -c 'OutOfMemoryError' /data/logs/order-app.log` | `0`. Java itself did not report a problem |
| `sudo journalctl -u order-app -n 20 --no-pager` | `code=killed, status=9/KILL` and `Failed with result 'oom-kill'` |
| `sudo journalctl -k --grep 'Killed process' --no-pager \| tail -n 3` | Linux killed `java`. `anon-rss` is the memory it was using, in kB |
| `free -h` | The server's total memory, and what is available now |
| `systemctl cat order-app --no-pager` | The original setting is `-Xmx384m`. A second file, `memory.conf`, changes it to `-Xmx3g` |
| `ps -eo rss,comm --sort=-rss \| head -n 8` | What else uses memory, in kB. If Java has just started, it is still small |

**How does Linux choose?** Every program has a score. It comes mostly from the memory it uses, but a setting (`oom_score_adj`) can move it up or down. So it is usually the biggest program, but not always.

To watch the memory run out, run this for a minute or two. Stop it with Ctrl+C:

```bash
free -m -s 5 | grep Mem
```

**How much does everything else use?** Run these two together. The first shows `used` for the whole server. The second shows only Java. `used` minus Java is everything else, in MB. In the video, the answer is about 1.3 GB:

```bash
free -m; ps -C java -o rss= | awk '{s+=$1} END {print int(s/1024) " MB used by Java"}'
```

## The question we ask the AI

This is the full second question from the video. Use your own numbers. Never paste passwords, customer data or internal names.

~~~text
I support a Java app on an Ubuntu server with 4 GB of memory. It stops about once a minute when it is busy, then systemd starts it again.

What I saw: the app's log has no error and no shutdown message before each stop. The kernel log says "Out of memory: Killed process (java)", with about 2.7 GB in use by Java.
What I checked: Java runs with -Xmx3g. The database, monitoring and ticket system on the same server use about 1.3 GB. There is no swap.

Give me the most likely cause, and one read-only command to confirm it. Then say if I should raise or lower -Xmx, and why. Do not suggest restarting anything yet.
~~~

Java used about 2.7 GB in one kill and about 2.6 GB in another. Small differences like this are normal.

## Fix

Get the change approved first. Save a copy of the old setting, so you can compare. Don't put it back, because the kills come back too:

```bash
sudo cp /etc/systemd/system/order-app.service.d/memory.conf /var/tmp/memory.conf.before
```

Run this from the `lab` folder. Read the new file before you install it: [memory.conf](../solutions/03-app-killed/memory.conf)

```bash
sudo install -m 644 solutions/03-app-killed/memory.conf /etc/systemd/system/order-app.service.d/memory.conf
```

```bash
sudo systemctl daemon-reload
```

This restarts the shop, so customers can see an error for about 15 seconds:

```bash
sudo systemctl restart order-app
```

This time we stopped the app ourselves, so it says goodbye:

```bash
sudo grep 'Shutdown completed' /data/logs/order-app.log | tail -n 1
```

Check that the running app has the new settings:

```bash
systemctl show -p MainPID,MemoryMax,NRestarts order-app; ps -o args= -C java
```

`MemoryMax` is shown in bytes. `1677721600` is 1600 MB.

**Why 1 GB?** The original 384 MB also passes the check. But Java keeps receipts in memory while it has room, so more room means Java makes fewer of them again. Java may drop them when it needs memory. That is not a hard limit for the whole program, so we also set `MemoryMax`. 1 GB still leaves space for everything else on this server.

Wait at least five minutes while customers are busy. `NRestarts` must stay at `0`, and the memory must stop growing:

```bash
systemctl show -p NRestarts,MemoryCurrent,MemoryPeak order-app; free -h
```

Place an order in the shop, and open its receipt. Then check the order in the database. Use the name you typed:

```bash
sudo -u postgres psql -d orders -c "SELECT id, customer, total FROM orders WHERE customer = 'YOUR NAME' ORDER BY id DESC LIMIT 1"
```

**Plan B,** only if the shop has problems with the new limit: switch off receipts, and keep the low limit. Customers can order, but they lose their receipts, so tell the business first. The check will then show TO DO for receipts.

```bash
sudo sed -i 's/^RECEIPTS=.*/RECEIPTS=off/' /etc/order-app/settings.conf
```

```bash
sudo systemctl restart order-app
```

To finish the lesson with receipts working, switch them on again:

```bash
sudo sed -i 's/^RECEIPTS=.*/RECEIPTS=on/' /etc/order-app/settings.conf
```

```bash
sudo systemctl restart order-app
```

**Don't copy these numbers, or this start command, to another server.** Measure first, and keep that app's other Java options.

**Is your server bigger than 4 GB?** Then `break` gives Java more too. The same fix still works.

At work, send the update to the business as soon as the shop is stable. Don't wait for the new alert.

## Prevent

The old alerts stayed silent, because the shop was back in less than a minute each time. In Grafana, duplicate the disk alert from incident 01, and change the boxes below. No disk alert? Then make a new rule with all of them:

| Box | Value |
|---|---|
| Name | `Linux stopped a program: out of memory` |
| Query (choose Code) | see below |
| Condition | Is above `0` |
| Folder | Order platform |
| Evaluation group | If you duplicated a rule, leave it as it is. For a new rule: new group `memory`, every 10s |
| Pending period | None |
| Contact point | On-call email |
| Summary | `Linux stopped a program because of memory. Read the kernel log to see which one.` |

```text
increase(node_vmstat_oom_kill[5m])
```

The kills from this incident also count for five minutes. Did you get a `FIRING` email straight away? Then wait for its `RESOLVED` email first. If you test sooner, no new email comes, and the five minutes start again. No email after a minute? Then the kills are old enough, and you can test now.

Test it with a small program that may use only 50 MB. The shop is not touched:

```bash
sudo systemd-run --wait --collect -p MemoryMax=50M python3 -c 'x = b"x" * 200_000_000'
```

It says `Finished with result: oom-kill`. The email usually arrives in less than a minute.

## The records

These are the texts from the video. Write your own, with your own times and numbers.

| Record | Text |
|---|---|
| Ticket | **The shop stops for about 15 seconds, again and again.** A customer called at 06:50 UTC. We placed three test orders: two worked, one failed with "The service is not responding." It came back in about 15 seconds. No alert fired. Source: Phone. Urgency and impact: High |
| Change | **Lower the order app's memory limit to 1 GB.** What: Java's limit to 1 GB, and a hard limit of 1600 MB for the service. Risk: the restart stops the shop for about 15 seconds. Undo: switch receipts off, keep the low limit. Check: no kills in ten busy minutes, and one real order |
| Solution | Java's memory limit was too high for this server. We lowered it. No kills in ten busy minutes. Test order [number] is saved. |
| Problem | **A memory limit can be too big for the whole server.** Root cause: Java's new limit did not fit with everything else on the server. Action: before raising any memory limit, add up everything on that server. Owner: operations team. Due: 4 January |

## Finish

```bash
sudo lab check 03
```

```bash
sudo lab reset 03
```

`check` sends busy traffic for 45 seconds. For `-Xmx1g` it can show a little less than 1024 MB, because Java keeps a small part for itself. The incident must still be running, so use it before `reset`. `reset` also removes `memory.conf`, so Java is back to its original 384 MB, and you can practise again. It does not remove your new alert.
