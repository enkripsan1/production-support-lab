# Incident 04: commands from the video

**This page contains the answer.** Try the incident first: `sudo lab break 04`

It takes about five minutes to start. Your numbers will be different from the video.

Copy the commands from the page on GitHub, not from the file in your terminal.

**The `lab` folder** is where you cloned the files. In a new terminal, run `cd ~/lab` first.

## Investigate

| Command | What to look for |
|---|---|
| `systemctl is-active nginx order-app postgresql@18-main` | Three times `active`. The email says the app is down |
| `curl -m 10 http://localhost/api/products` | `timed out`. The shop takes the request, but never answers |
| `df -h /data; free -h` | Nothing is full |
| Open the ticket system and Grafana | They still answer. So only the shop has the problem, not the whole server |
| `uptime` | The load average: how many tasks are using the processor or waiting, on average. The first number is for the last minute. Compare it with `nproc`, the number of processors |
| `top` | Which program uses the processor. 100% means one whole processor, so with two processors the most is 200%. Press `q` to leave |

**Don't restart yet.** A restart makes the shop work again, but it deletes the evidence, and the fault comes back in a few minutes. First, ask Java what every thread is doing. A thread is one worker inside the app, and each request gets one. The answer is called a **thread dump**:

```bash
sudo systemctl kill -s QUIT order-app
```

The word `kill` looks scary, but for **Java** this signal means "write down what you are doing". The app keeps running. **Use it only for Java.** Many other programs stop when they get this signal. Wait 10 seconds, and run it two more times. That shows whether a worker moves on or is stuck. If you really can't wait, one is better than none. Then read the answers in the app's log:

| Command | What to look for |
|---|---|
| `sudo grep -A 4 'exec-3"' /data/logs/order-app.log` | One worker (`exec-3` is worker number 3), three times. It is always in the same loop, `SalesReport.weeks`, and `cpu=` grows a little each time. It never finishes |

Count the workers that are stuck in the report. This counts only your newest dump. The app has 200 workers, which is the default. Other apps can have a different number:

```bash
sudo awk '/Full thread dump/ {n=0} /SalesReport.weeklySales\(/ {n++} END {print n}' /data/logs/order-app.log
```

## Stop the problem first

You don't know the exact line yet, but you know enough: the report has every worker. Save the evidence, switch the report off, and restart. Write this plan in the ticket, with the risk: finance has no report for a while. Get a yes from the manager first. Customers can order again, but the finance team has to wait. The restart can take up to a minute and a half, because Java waits for the stuck requests to finish, and they never do:

```bash
sudo cp /data/logs/order-app.log /var/tmp/incident-04.log
```

```bash
sudo sed -i 's/^REPORTS=.*/REPORTS=off/' /etc/order-app/settings.conf
```

```bash
sudo systemctl restart order-app
```

The shop needs a few more seconds to start. Until then, `502 Bad Gateway` is normal.

Want to see Java waiting? Compare the times of these two lines. `aborted` means that Java stopped waiting for the stuck requests:

```bash
sudo grep -i 'graceful shutdown' /data/logs/order-app.log | tail -n 2
```

At work, send the first update to the business now. Customers can order again.

## Find the line

Customers can order again, so now you have time to find the cause. The dump names the file and the line. Run this from the `lab` folder:

```bash
grep -n -A 7 'List<Week> weeks(' app/src/main/java/online/ordering/SalesReport.java
```

The loop jumps forward 7 days at a time, and stops only when it lands **exactly** on the last date. The last date is not part of the report. From 2 November, up to 30 November, is 28 days, so it lands on it. From 1 November, up to 1 December, is 30 days, so it jumps over it, and never stops.

Why does it fill the whole app? Eight people have the finance page open. After 5 seconds, the page gives up and tries again. But the work on the server doesn't stop, so every try takes one more worker.

## The question we ask the AI

The first question in the video is too short, so the answer is only general advice:

~~~text
My Java web shop on an Ubuntu server has stopped answering, and the java process is using all the CPU. How do I fix it?
~~~

This is the full second question. We asked it during a test on the smaller practice machine, so some numbers are different from the video. Use your own numbers. Never paste passwords, customer data or internal names.

~~~text
I support a Java web shop (Spring Boot) on an Ubuntu server with 2 processors. It has stopped answering customers.

What I saw: the service is active. Memory and disk are fine. The java process uses about 190% CPU. A restart helped for two and a half minutes, then it stopped again.
What I checked: I took three thread dumps, 6 seconds apart. All 200 request threads are RUNNABLE in the same loop, SalesReport.weeks, and their cpu= time keeps growing. This is the code:

for (LocalDate week = from; !week.equals(to); week = week.plusWeeks(1)) {
    BigDecimal total = weekTotal(sales, week, week.plusWeeks(1));
    if (total.signum() > 0) {
        weeks.add(new Week(week, total));
    }
}

The report worked yesterday for 2 November to 30 November. Today it was asked for 1 November to 1 December.

Explain the cause in simple words. Tell me the safest way to get customers ordering again now, and the smallest correct change to the code. Say what I should test.
~~~

**Check the answer before you use it.** Claude's code also had two extra lines, to stop the last week from counting sales after the last date. It asked us to check how `weekTotal` treats its end date. So look at the query that gets the sales:

```bash
grep -n -A 6 'sales(' app/src/main/java/online/ordering/OrderStore.java
```

`created_at < :to` means that sales on or after the last date never reach the report. So the two extra lines are not wrong, but you don't need them today. The smallest change is one condition.

## Fix

Get the change approved first. In this lab, you also play the developer. Run these from the `lab` folder. Change one condition, from "is not the last date" to "is before the last date":

```bash
sed -i 's/!week.equals(to)/week.isBefore(to)/' app/src/main/java/online/ordering/SalesReport.java
```

```bash
git diff
```

One line is red, and one is green. Press `q` to leave.

At work, you test this on a test server first. The lab has only one server, so test it straight after the release. Switch the report on again, and release the new version. This restarts the shop, and the first time can take a few minutes, because it downloads the build tools:

```bash
sudo sed -i 's/^REPORTS=.*/REPORTS=on/' /etc/order-app/settings.conf
```

```bash
sudo ./release.sh
```

**Did it say "The build failed"?** Nothing changed on the live shop, so don't use `undo`. Read the error, correct the code and run `sudo ./release.sh` again. Until then, switch the report off with the first command below, and restart: `sudo systemctl restart order-app`

**Released, but something is wrong?** Switch the report off first. Then go back to the version before:

```bash
sudo sed -i 's/^REPORTS=.*/REPORTS=off/' /etc/order-app/settings.conf
```

```bash
sudo ./release.sh undo
```

Open the finance page, which is your shop's address plus `/report.html`. Make the report that failed: from 1 November 2026, up to 1 December 2026. Then compare its total with the database:

```bash
sudo -u postgres psql -d orders -c "SELECT sum(total) FROM orders WHERE created_at >= '2026-11-01' AND created_at < '2026-12-01'"
```

Test the dates that worked before too: from 2 November, up to 30 November.

## Prevent

The "down" email came after the shop had stopped. The app also tells our monitoring how many of its 200 workers are busy. On a normal day, it's only a few. An alert at 50 warns you while customers can still order. In Grafana, duplicate an alert from an earlier incident, and change the boxes below. None there? Then make a new rule with all of them:

| Box | Value |
|---|---|
| Name | `Order app has too many busy workers` |
| Query (choose Code) | see below |
| Condition | Is above `50` |
| Folder | Order platform |
| Evaluation group | If you duplicated a rule, leave it as it is. For a new rule: new group `workers`, every 10s |
| Pending period | None |
| Configure no data and error handling | Alert state if no data: `Keep Last State`. A stuck app sends no numbers, and the alert must stay on |
| Contact point | On-call email |
| Summary | `Over 50 of the 200 workers are busy. Take three thread dumps before you restart.` |

```text
tomcat_threads_busy_threads
```

**Choose your own number at work.** Look at a busy but healthy day first.

Test it with 60 slow customers. The shop still has 140 workers for everybody else. This takes about a minute. Run it from the `lab` folder:

```bash
./incidents/04-no-answer/slow-customers.sh
```

While it runs, open a second terminal, go inside the practice machine, and ask how many workers are busy. The number should be a little over 60:

```bash
curl -s 'http://localhost:9090/api/v1/query?query=tomcat_threads_busy_threads' | grep -o '"value":.*'
```

## The records

These are the texts from the video. Write your own, with your own times and numbers.

| Record | Text |
|---|---|
| Ticket | **The shop doesn't answer. Nobody can order.** Alert at 12:47 UTC: Order app is down. We tested it too. The shop takes our order, but never answers. No error. Every customer is affected |
| Change | **Correct the end date check in the finance report.** What: change one condition, switch the report on, release. Why: the report never ends for some dates. Risk: the shop stops for a few seconds. Undo: report off, go back to the old version |
| Solution | The finance report never ended for some dates. We corrected one line, and tested it. Order [number] is saved. |
| Problem | **One report can use every worker in the shop.** Root cause: the loop never ends if the dates are not full weeks. 1. Test every report with other dates. Developers, 4 January. 2. Stop every report that takes too long. Developers, 11 January |

## Finish

```bash
sudo lab check 04
```

```bash
sudo lab reset 04
```

The incident must still be running, so use `check` before `reset`. **`reset` deletes all practice orders.** It also empties the app's log and switches the report off, but keeps your corrected code.

To practise again, put the fault back first. This brings back the old version of one file, and **deletes your own changes in that file**. Copy them first if you want to keep them:

```bash
git restore app/src/main/java/online/ordering/SalesReport.java && sudo ./release.sh
```
