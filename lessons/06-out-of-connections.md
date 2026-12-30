# Incident 06: commands from the video

**This page contains the answer.** Try the incident first: `sudo lab break 06`

It takes about five minutes to start. Your numbers will be different from the video.

Copy the commands from the page on GitHub, not from the file in your terminal.

**The `lab` folder** is where you cloned the files. In a new terminal, run `cd ~/lab` first.

## Investigate

First, do what a customer does: open the shop. The page itself opens, but the list of products stays empty. After about 30 seconds, you see an error.

The new page is at `/delivery.html`, after your shop's address. On most setups, that is `http://localhost:8088/delivery.html`.

| Command | What to look for |
|---|---|
| `systemctl is-active nginx order-app postgresql@18-main` | Three times `active` |
| `df -h /data; free -h; uptime` | Nothing is full, and the processor is quiet. In lesson 4 it was very busy |
| `curl -m 45 -s -w ' %{http_code} %{time_total}s\n' http://localhost/api/products` | Code `500` after about 30 seconds. The same time again and again usually means that something waits for a fixed limit |
| `sudo grep 'Connection is not available' /data/logs/order-app.log \| tail -n 1` | `total=10, active=10, idle=0`. The app has 10 database connections, and it says that all 10 are in use |

**What is a connection?** The app can't talk to the database without one. Opening a connection takes time, so the app opens 10 and shares them. That group is called a **pool**. A request takes one, asks its question, and gives it back. If none is free, the request waits for 30 seconds, and then gives up.

So is the database too slow, or broken? Ask it directly:

```bash
sudo -u postgres psql -d orders -c "SELECT count(*) FROM orders"
```

It answers at once. Now ask what the app's connections are doing:

```bash
sudo -u postgres psql -d orders -c "SELECT pid, state, date_trunc('second', now() - state_change) AS idle_for, left(query, 60) AS last_query FROM pg_stat_activity WHERE usename = 'order_app' ORDER BY state_change"
```

**The app says "all in use". The database says "all idle".** Both are true. The app took the connections and never gave them back, so nobody can use them. This is called a **connection leak**.

`idle` alone is normal, because a healthy app also keeps free connections open. Here, three things together show the leak: the app says 10 are active, they have done nothing for minutes, and they all have the same last query.

## Why not just raise the limit?

It is a common quick answer. We tried it in our lab with 20 connections. The shop stopped again. It only took longer.

## Stop the problem first

You know enough: the new delivery page takes the connections. Save the evidence, switch the page off, and restart. Write this plan in the ticket, with the risk: customers can't check their delivery date for a while. Get a yes from the manager first:

```bash
sudo -u postgres psql -d orders -c "SELECT pid, state, now() - state_change AS idle_for, query FROM pg_stat_activity WHERE usename = 'order_app'" > ~/incident-06-connections.txt
```

This list is gone after the restart. The log stays, but copy it too, because other people may empty it:

```bash
sudo cp /data/logs/order-app.log /var/tmp/incident-06.log
```

```bash
sudo sed -i 's/^DELIVERY=.*/DELIVERY=off/' /etc/order-app/settings.conf
```

```bash
sudo systemctl restart order-app
```

The restart can take about 30 seconds, because Java waits for the requests that are still open. During the restart, the shop shows error 502. In our test, that was about 30 seconds. When the command finishes, wait 15 seconds, and then open the shop. At work, send the update to the business now. Customers can order again.

## Find the line

All 10 connections had the same last query. Find it in the code. Run this from the `lab` folder:

```bash
grep -rn 'arrives FROM orders' app/src/main/java/online/ordering/
```

```bash
grep -n -A 14 'Optional<Delivery> find' app/src/main/java/online/ordering/DeliveryStatus.java
```

Read what happens when the order number is wrong. The code leaves at `return Optional.empty();`, and never reaches `connection.close();`. So every wrong order number loses one connection. After ten, nobody can use the shop.

## The question we ask the AI

The first question in the video is short:

~~~text
My Java web shop on an Ubuntu server shows an error to every customer. The log says: HikariPool-1 - Connection is not available, request timed out after 30000ms. How do I fix it?
~~~

The answer is a good list, but it can't know which cause is ours. This is the full second question. Use your own numbers. Never paste passwords, customer data or internal names.

~~~text
I support a Java web shop (Spring Boot, PostgreSQL) on an Ubuntu server. Every request waits 30 seconds, and then fails.

What I saw: the app's log says "HikariPool-1 - Connection is not available, request timed out after 30023ms (total=10, active=10, idle=0, waiting=2)". Disk, memory and processor are fine.
What I checked: the database answers me at once, and it allows 100 connections. pg_stat_activity shows 10 connections from the app. All 10 are "idle", for 4 to 6 minutes, and one more got stuck about every 15 seconds. They all have the same last query, "SELECT created_at::date + 3 AS arrives FROM orders WHERE id = $1". It comes from a page that went live today, where customers type an order number. This is the code:

private Optional<Delivery> find(long order) throws SQLException {
    Connection connection = database.getConnection();
    PreparedStatement query = connection.prepareStatement(
            "SELECT created_at::date + 3 AS arrives FROM orders WHERE id = ?");
    query.setLong(1, order);
    ResultSet found = query.executeQuery();
    if (!found.next()) {
        return Optional.empty();
    }
    Delivery delivery = new Delivery(order, found.getObject("arrives", LocalDate.class));
    connection.close();
    return Optional.of(delivery);
}

Explain the cause in simple words. Tell me the safest way to get customers ordering again now, and the smallest correct change to the code. Say if I should raise the number of connections, and what I should test.
~~~

## Fix

Get the change approved first. In this lab, you also play the developer. Read the correction before you use it: [delivery-status.patch](../solutions/06-out-of-connections/delivery-status.patch). Lines with `-` go out, and lines with `+` come in. Then run these from the `lab` folder:

```bash
git apply solutions/06-out-of-connections/delivery-status.patch
```

```bash
git diff app
```

Press `q` to leave. **What does `try ( ... )` do?** Java gives the connection back at the end of the block, whatever happens inside: an order, no order, or an error.

At work, you test this on a test server first. The lab has only one server, so test it straight after the release. Switch the page on again, and release:

```bash
sudo sed -i 's/^DELIVERY=.*/DELIVERY=on/' /etc/order-app/settings.conf
```

```bash
sudo ./release.sh
```

**Did it say "The build failed"?** Nothing changed on the live shop, so don't use `undo`.

**Released, but something is wrong?** Switch the page off first, with the command above and `DELIVERY=off`. Then run `sudo ./release.sh undo`.

Now test exactly what broke it. Ask for 20 wrong order numbers, which is more than the pool has:

```bash
for n in $(seq 20); do curl -s -o /dev/null -w '%{http_code} ' http://localhost/api/delivery/$((9000000 + n)); done; echo
```

Twenty times `404`, which means "not found". That is the correct answer. Then count the connections in use:

```bash
curl -s http://127.0.0.1:8080/actuator/prometheus | grep '^hikaricp_connections_active'
```

It should be close to 0. Then place an order in the shop.

## Prevent

**1. Add an alert before the connections run out.** In Grafana, duplicate the alert "Orders are failing". Grafana asks if you want to copy a "provisioned" rule. That only means that it came with the lab. Choose **Copy**. Then change the boxes below.

| Box | Value |
|---|---|
| Name | `Database connections are running out` |
| Query (choose Code) | `hikaricp_connections_active` |
| Condition | Is above `5` |
| Folder | Order platform |
| Evaluation group | The box is empty. Click **New evaluation group**: name `connections`, every `10s` |
| Pending period | None |
| Configure no data and error handling | Alert state if no data: `Keep Last State` |
| Notifications | Leave "Default policy". It already sends to On-call email |
| Summary | `Over 5 of the 10 database connections are busy. Ask the database what each one is doing.` |

**Choose your own number at work.** Look at a busy but healthy day first.

Test it from the `lab` folder. For 28 seconds, 6 connections are busy. It pauses the practice customers, and starts them again at the end:

```bash
sudo ./incidents/06-out-of-connections/busy-connections.sh
```

The email arrives within a minute. **No email?** Grafana sends at most one email a minute about the same alert. Wait two minutes, and run the test again.

**2. Let the app name the line.** With this setting, the app writes a warning when a request keeps a connection for more than 20 seconds:

```bash
echo 'LEAK_WARNING_MS=20000' | sudo tee -a /etc/order-app/settings.conf
```

```bash
sudo systemctl restart order-app
```

You won't see a warning now, because your code is correct. With the old code, the warning said `Apparent connection leak detected`, and named `DeliveryStatus.java` and the line.

**The warning means "kept for a long time".** It can be a leak, or only a slow query. If the log says later that the reported connection was returned, it was not a leak.

## The records

Example texts. Write your own, with your own times and numbers.

| Record | Text |
|---|---|
| Ticket | **Customers can't order. The shop waits for 30 seconds, and then shows an error.** It started at [time] UTC, after the new page "Where is my order?" went live today. We tested it too. Every customer is affected |
| Change 1 | **Emergency: switch off the new delivery page, and restart the order app.** What: set `DELIVERY=off`, restart. Why: the page takes database connections and doesn't give them back. Risk: customers can't see their delivery date, and the shop closes for up to 90 seconds. Undo: set `DELIVERY=on`, restart |
| Change 2 | **Release the corrected delivery page.** What: always give the connection back. Test: 20 wrong order numbers, then a real order. Risk: the shop closes for a short time. Undo: switch the page off, then go back to the old version |
| Solution | A wrong order number made the app lose one database connection. After ten, nobody could order. The code is corrected. 20 wrong numbers were tested, and order [number] is saved |
| Problem | **One page can use up all database connections.** 1. Alert when more than 5 are busy. Monitoring, [date]. 2. Test wrong order numbers before every release. Developers, [date]. 3. Check other code that opens its own connection. Developers, [date] |

## Finish

```bash
sudo lab check 06
```

```bash
sudo lab reset 06
```

The incident must still be running, so use `check` before `reset`. **`reset` deletes all practice orders.** It also empties the app's log, switches the delivery page off, and removes the leak warning setting. It keeps your corrected code and your alert.

To practise again, put the fault back first. This brings back the old version of one file, and **deletes your own changes in that file**. Copy them first if you want to keep them:

```bash
git restore app/src/main/java/online/ordering/DeliveryStatus.java && sudo ./release.sh
```
