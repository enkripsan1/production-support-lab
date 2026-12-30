# Incident 07: commands from the video

**This page contains the answer.** Try the incident first: `sudo lab break 07`

It takes about a minute to start. Your numbers will be different from the video. On a slower computer, the report can take more than 60 seconds. Then the browser shows error 504, but the cause is the same.

Copy the commands from the page on GitHub, not from the file in your terminal.

**The `lab` folder** is where you cloned the files. In a new terminal, run `cd ~/lab` first.

## Investigate

There is no alert this time. The sales team calls: their report was quick yesterday, and today it is very slow. The report is at `/quiet.html`, after your shop's address. On most setups, that is `http://localhost:8088/quiet.html`.

Is everything slow, or only the report? Measure both, twice:

```bash
curl -s -o /dev/null -w '%{http_code} %{time_total}s\n' http://localhost/api/products
```

```bash
curl -s -o /dev/null -w '%{http_code} %{time_total}s\n' http://localhost/api/reports/quiet-customers
```

Only the report is slow. A program is working hard:

```bash
top
```

One `postgres` process uses about 100% of one processor core. Press `q` to leave. Ask the database what it is doing:

```bash
sudo -u postgres psql -d orders -c "SELECT pid, state, date_trunc('second', now() - query_start) AS runs_for, left(query, 60) AS query FROM pg_stat_activity WHERE usename = 'order_app' AND state = 'active'"
```

**No rows?** The report was finished at that moment. Run it again after ten seconds. In lesson 6, the connections were `idle`. This one is `active`, so the database is really working.

What changed? Not the code. Look at the table:

```bash
sudo -u postgres psql -d orders -c "SELECT count(*), min(created_at)::date AS oldest, max(created_at)::date AS newest FROM orders"
```

Last night, two years of old orders were imported. The table went from 5,000 orders to 1.5 million.

## Ask the database for its plan

`EXPLAIN` before a query shows how the database will do the work. It doesn't run the query. The report's query is in the file `report.sql`. Run this from the `lab` folder:

```bash
(echo EXPLAIN; cat incidents/07-slow-report/report.sql) | sudo -u postgres psql -d orders
```

Look for two things:

| Words in the plan | Meaning |
|---|---|
| `Seq Scan on orders` | It reads the whole table, from the first order to the last |
| `Nested Loop`, and `rows=400` for `business_customers` | It does that again for each of the 400 business customers |

The database checks 1.5 million orders for each of the 400 business customers. That is about 600 million checks, and then it shows only the ten oldest.

**A `Seq Scan` is not always bad.** For a small table, it is the fastest way. This one also reads `business_customers` that way, and that's fine.

**Be careful with `EXPLAIN ANALYZE`.** It really runs the statement. With `INSERT`, `UPDATE` or `DELETE`, it really changes the data. Some people run it inside a transaction and take it back with `ROLLBACK`. Then the data is safe, but the database still does all the work, and other people may have to wait for it. So use a test database for that.

Which indexes does the table have?

```bash
sudo -u postgres psql -d orders -c "\d orders"
```

Only one, on the order number. Nothing helps the database to find a customer.

## Why not just restart?

We tried it. After a restart, the report was still slow. The table is still big, and the index is still missing.

**Don't let many people open the report at the same time.** We tested ten. Each one kept a database connection, and then the shop itself showed errors. If a person closes the browser, the query still runs until it is finished.

## The question we ask the AI

The first question in the video is short:

~~~text
A report in my Java web shop on an Ubuntu server is very slow. It takes 30 seconds. The database is PostgreSQL. How do I fix it?
~~~

This is the full second question. Use your own numbers. Never paste passwords, customer data or internal names.

~~~text
I support a Java shop with a PostgreSQL 18 database. One report is slow.

What I saw: yesterday the report took less than 0.1 seconds. Today it takes about 30 seconds, every time. The rest of the shop answers in milliseconds.
What changed: last night, two years of old orders were imported. The orders table went from 5,000 to 1.5 million rows. The code did not change.
What I checked: pg_stat_activity shows one active query while the report runs. One postgres process uses a whole processor core. The only index on orders is the primary key on id. This is the query:

SELECT b.name AS customer, last.created_at::date AS last_order, last.total
FROM business_customers b
CROSS JOIN LATERAL (
    SELECT created_at, total FROM orders
    WHERE customer = b.name
    ORDER BY created_at DESC LIMIT 1
) last
ORDER BY last.created_at LIMIT 10

The plan shows a Seq Scan on orders inside a Nested Loop, with 400 rows from business_customers.

Customers are ordering while I work. Give me the most likely cause, the safest fix, how to undo it, and how to prove that it worked. Is a restart useful?
~~~

## Fix

Save the report's answer first, so you can compare it later:

```bash
curl -s http://localhost/api/reports/quiet-customers > ~/report-before.json
```

**An index is like the index at the back of a book.** You look up the name, and go straight to the page. This one is sorted by customer first, because the report looks for one customer at a time. Then it is sorted by date, with the newest order first, because the report needs only the last order.

An index needs disk space, so check it. In our lab, the table has 125 MB, and the new index needs 62 MB:

```bash
df -h /data
```

Get the change approved. Then create the index:

```bash
sudo -u postgres psql -d orders -c "CREATE INDEX CONCURRENTLY orders_customer_date ON orders (customer, created_at DESC)"
```

**Why both columns?** The short AI answer gave an example with only the date. We tried it in our lab: the report took 0.7 seconds. With customer and date, it took 0.004 seconds. An index should match the question that the query asks.

**Run it as one separate command.** `CREATE INDEX CONCURRENTLY` does not work inside a transaction. Some database tools and release tools open a transaction without telling you, and then you get an error.

**Why `CONCURRENTLY`?** Without this word, new orders have to wait until the index is ready. In our small lab, that was less than two seconds. With a very big table, it can take much longer. With this word, customers can order while the database builds the index.

**Does it seem to hang?** `CONCURRENTLY` waits for older queries to finish. In our lab, it took about two seconds with nothing else running, and about 20 seconds in the video, because a report was still running. Don't stop it. Open a second terminal, and look at `active` queries with the command from "Investigate".

Is the index complete? Look for `t`, which means true:

```bash
sudo -u postgres psql -d orders -c "SELECT indexrelid::regclass AS index, indisvalid FROM pg_index WHERE indrelid = 'orders'::regclass"
```

**Do you see `f`?** The work was interrupted, and the index is not usable. If you run `CREATE INDEX` again, it says that the name already exists. Remove the unfinished index first, and then create it again. This is also how you undo the change:

```bash
sudo -u postgres psql -d orders -c "DROP INDEX CONCURRENTLY orders_customer_date"
```

## Prove it

Measure the report again, with the command from the start. Then ask for the plan again. `Seq Scan on orders` is now `Index Scan using orders_customer_date`.

Fast is not enough. Is the answer still the same? No output from `cmp` means yes:

```bash
curl -s http://localhost/api/reports/quiet-customers | cmp - ~/report-before.json
```

Then place an order in the shop.

## Prevent

**1. Let the database write down slow queries.** Every query that takes longer than 2 seconds goes into its log. First, write down the old value for your change request. `-1` means that it is switched off:

```bash
sudo -u postgres psql -Atc "SHOW log_min_duration_statement"
```


```bash
sudo -u postgres psql -c "ALTER SYSTEM SET log_min_duration_statement = '2s'" -c "SELECT pg_reload_conf()"
```

It needs no restart. You won't see the report there now, because it is fast.

```bash
sudo grep 'duration:' /var/log/postgresql/postgresql-18-main.log | tail -n 3
```

**This setting stays, also after a restart.** That's what we want at work: it should catch the next slow query. But it needs an approved change, because the lines can contain customer data, and a low limit can make the log very big. Watch the size of the log in the first days.

**In this lab, `reset` takes it out for you.** To take it out yourself:

```bash
sudo -u postgres psql -c "ALTER SYSTEM RESET log_min_duration_statement" -c "SELECT pg_reload_conf()"
```

This goes back to the value in the settings file. If somebody had already set another value with `ALTER SYSTEM`, it doesn't bring that one back. Then set the old value that you wrote down, with the first command.

**2. Add an alert for a slow page.** In Grafana, duplicate the alert "Orders are failing". Grafana asks if you want to copy a "provisioned" rule. That only means that it came with the lab. Choose **Copy**. Then change the boxes below.

| Box | Value |
|---|---|
| Name | `A page is slow` |
| Query (choose Code) | `http_server_requests_seconds_max` |
| Condition | Is above `5` |
| Folder | Order platform |
| Evaluation group | The box is empty. Click **New evaluation group**: name `pages`, every `10s` |
| Pending period | None |
| Configure no data and error handling | Alert state if no data: `Keep Last State` |
| Notifications | Leave "Default policy". It already sends to On-call email |
| Summary | `A page takes more than 5 seconds. Look for long queries in the database log.` |

To test it, remove the index with the `DROP INDEX` command above, and wait for the email. **It comes after the first slow report is finished**, usually within two minutes. Then create the index again. The alert ends about three minutes later.

**3. Test with as much data as the live system has.** With 5,000 orders, this report was fast. Do this before an import, too. And add the index to the app's own database file, so a new server has it from the first day. That is a job for the developers. Don't do it in this lab, because the incident needs a table without the index.

**Don't add an index for everything.** Each one needs space, and makes every new order a little more work.

## The records

Example texts. Write your own, with your own times and numbers.

| Record | Text |
|---|---|
| Ticket | **The sales report "Quiet customers" is very slow.** Since this morning, [date]. Yesterday it was quick. Now it takes about [number] seconds. Orders work normally. The sales team is affected |
| Change | **Add an index to the orders table.** What: `CREATE INDEX CONCURRENTLY` on customer and date. Why: the report reads 1.5 million orders 400 times. Risk: more work for the disk and processor for a short time, and [number] MB of space. New orders don't wait. Undo: `DROP INDEX CONCURRENTLY` |
| Solution | The import made the orders table 300 times bigger, and the table had no index for this report. The index is added. The report takes [number] seconds, and its answer is the same as before |
| Problem | **A report became slow after a data import.** 1. Alert when a page takes more than 5 seconds. Monitoring, [date]. 2. Test reports with live amounts of data before an import. Developers, [date]. 3. Add the index to the app's database file. Developers, [date] |

## Finish

```bash
sudo lab check 07
```

```bash
sudo lab reset 07
```

The incident must still be running, so use `check` before `reset`. **`reset` deletes all practice orders.** It also removes your index and the slow query setting, switches the report off, and empties the app's log. It keeps your alert.

To practise again, run `sudo lab break 07`.
