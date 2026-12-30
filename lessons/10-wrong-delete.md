# Incident 10: commands from the video

**This page contains the answer.** Try the incident first: `sudo lab break 10`

It starts in about ten seconds. Your numbers can be different from the video. Incident 9 must be reset first: `sudo lab reset 09`

Copy the commands from the page on GitHub, not from the file in your terminal.

**The `lab` folder** is where you cloned the files. In a new terminal, run `cd ~/lab` first.

## Investigate

There is no alert. The service desk calls: two customers can't find their orders. Use the two order numbers that `break` gave you:

```bash
for id in 1508 2061; do curl -s -o /dev/null -w "order $id: %{http_code}\n" http://localhost/api/orders/$id; done
```

`404` means "not found". Is it only these two? Count the orders for each product:

```bash
sudo -u postgres psql -d orders -c "SELECT p.name, count(o.id) AS orders FROM products p LEFT JOIN orders o ON o.product_id = p.id GROUP BY p.name"
```

Three products have more than 500 orders. The desk lamp has almost none. So the lamp orders are gone, and new ones are still coming in.

What changed today?

```bash
cat /opt/shop/changes/cleanup.log
```

The cleanup should delete 40 orders. The database answered `DELETE 576`. Read the statement:

```bash
cat /opt/shop/changes/cleanup.sql
```

**`AND` comes before `OR`.** People read this as "load test orders, for chairs or lamps". The database reads it like this:

| Written | How the database reads it |
|---|---|
| `customer = 'Load test' AND product_id = 1 OR product_id = 3` | (load test orders for chairs) **or** (every order for a lamp) |
| `customer = 'Load test' AND (product_id = 1 OR product_id = 3)` | Load test orders, for chairs or lamps |

## Stop, and protect what you have

Make sure that nobody runs the cleanup again. Don't try to repair the live table yet. First, make a copy of the backup. The time is part of the new name, so the copy never overwrites an older one:

```bash
sudo cp -p "$(ls /var/backups/shop/*.gz | tail -n 1)" "/var/tmp/orders-copy-$(date +%F-%H%M%S).sql.gz" && ls -l /var/tmp/orders-copy-*
```

It stays on the same server. So it protects the file from a mistake, but it is not a second backup.

**Don't load the backup into the live database.** It is from 02:00. Customers have ordered since then, and those orders would be lost. The shop is still open, so there are more every minute.

## Look at the backup, in a separate database

```bash
sudo -u postgres createdb rescue
```

```bash
(set -o pipefail; gunzip -c "$(ls /var/backups/shop/*.gz | tail -n 1)" | sudo -u postgres psql -q -v ON_ERROR_STOP=1 -d rescue > /dev/null; echo "result: $?")
```

`0` means that the file was unpacked, and every line was loaded.

```bash
sudo -u postgres psql -d rescue -c "SELECT count(*), max(id), max(created_at)::timestamp(0) AS newest FROM orders"
```

The last order in the backup has the number 2040. How many orders in the live shop are newer?

```bash
sudo -u postgres psql -d orders -c "SELECT count(*) AS newer_orders FROM orders WHERE id > 2040"
```

Those are only the ones that are still there. The lamp orders from this morning are not in the backup, and not in the live database.

## The second source: the invoices

The shop writes a small file for every order. The cleanup deleted rows in the database, not files:

```bash
sudo cat /data/invoices/invoice-2061.txt
```

Number, customer, quantity, product and total are all there. The time isn't in the text, but the shop writes the file when the customer orders. So the time of the file is the time of the order:

```bash
sudo ls -l --time-style=long-iso /data/invoices/invoice-2061.txt
```

**Be careful with file times.** The time changes when somebody edits or copies the file. Below, we check if the invoices are complete and if their times are right.

**Your own shop may not have invoice files.** Then look for other places that saw the same order: emails, the payment company, the warehouse, or an export. Ask before you decide that data is gone.

## The question we ask the AI

The first question in the video is short:

~~~text
Someone ran a wrong DELETE on our live PostgreSQL database and hundreds of orders are gone. We have a backup from last night. How do I get the orders back?
~~~

This is the full second question. Use your own numbers. Never paste passwords, customer data or internal names.

~~~text
I support a web shop with a PostgreSQL 18 database. A cleanup deleted too many orders today.

What happened: this statement should delete 40 test orders. It deleted 576 rows, and it is committed:

DELETE FROM orders
WHERE customer = 'Load test' AND product_id = 1 OR product_id = 3;

What I have:
- A pg_dump backup from 02:00. I restored it into a separate database called rescue. Its last order has the id 2040.
- The live shop is open. It has more than 100 newer orders that are not in the backup.
- The shop writes one invoice file per order, with the id, customer, quantity, product and total. The invoices are all still there.
- There is no WAL archive, so point-in-time recovery is not possible.

The id column is GENERATED ALWAYS AS IDENTITY. The 40 load test orders must stay deleted.

Explain the mistake in the statement. Give me the safest way to put back only the missing orders while customers keep ordering, how to rehearse it, and how to prove that everything is back. What should we change, so this can't happen again?
~~~

**Check the answer before you use it.** In our test, the AI wrote an insert with only these columns: number, customer, product, quantity and total. It also said "adapt the column list to your table". The time of the order was missing. We tried it on the practice machine and took it back: all 536 orders came back, but with today's date. There was no error. So compare the columns with your own table, and look at some complete orders, not only at the count.

## Prepare the repair

Get the change approved first. Then make a fresh backup of the live shop. If the repair goes wrong, you can come back to this moment:

```bash
(set -o pipefail; umask 077; sudo -u postgres pg_dump orders | gzip > ~/"orders-before-repair-$(date +%F-%H%M%S).sql.gz"; echo "result: $?")
```

`0` means that both programs worked. This file is not a replacement for the backup from 02:00: the deleted orders are not in it.

Now we put both sources next to the live orders, in two work tables. This doesn't change the orders.

From the backup:

```bash
sudo -u postgres psql -d orders -c "CREATE TABLE orders_from_backup (LIKE orders)"
```

```bash
sudo -u postgres psql -d rescue -c "COPY orders TO STDOUT" | sudo -u postgres psql -d orders -c "COPY orders_from_backup FROM STDIN"
```

From the invoices. The small script only reads the files, and stops if a file looks strange:

```bash
sudo -u postgres psql -d orders -c "CREATE TABLE orders_from_invoices (id bigint, customer text, quantity int, product text, total numeric, created_at timestamptz)"
```

```bash
sudo python3 solutions/10-wrong-delete/invoices_to_csv.py /data/invoices | sudo -u postgres psql -d orders -c "COPY orders_from_invoices FROM STDIN CSV"
```

**Can we trust the invoices?** Three checks.

First, do all the files belong to the shop's own user? This counts the files of anybody else. It should be `0`:

```bash
sudo find /data/invoices ! -user orderapp | wc -l
```

Second, is any invoice missing? In this shop, the orders are numbered without gaps. So the number of invoices and the highest number should be the same:

```bash
sudo -u postgres psql -d orders -c "SELECT count(*) AS invoices, max(id) AS highest_number FROM orders_from_invoices"
```

At work, a few numbers can be missing without a fault, for example after an order that failed. Then find out why, for each one.

Third, the older orders are in both places. So compare them, with their times:

```bash
sudo -u postgres psql -d orders -c "SELECT count(*) AS in_both, count(*) FILTER (WHERE (b.customer, b.quantity, b.total, p.name) IS DISTINCT FROM (i.customer, i.quantity, i.total, i.product)) AS different, round(max(abs(extract(epoch FROM b.created_at - i.created_at))), 3) AS seconds_apart FROM orders_from_backup b JOIN orders_from_invoices i ON i.id = b.id JOIN products p ON p.id = b.product_id"
```

2,040 orders are in both, and none is different. The times are the same, too. (In this lab, `break` sets the time of the files. At work, a second of difference is normal. Hours are not.)

## Rehearse, then repair

Read the repair before you run it:

```bash
cat solutions/10-wrong-delete/restore.sql
```

| Part | What it does |
|---|---|
| `BEGIN` | Starts a transaction. Nothing is final until `COMMIT` |
| `OVERRIDING SYSTEM VALUE` | Normally, the database chooses the order number. Here, we keep the old one, because the customer has it |
| `customer <> 'Load test'` | The test orders stay deleted |
| `NOT EXISTS` | Only adds orders that are missing. So you can run it twice without harm |
| `:finish` | You choose the end: `ROLLBACK` for the rehearsal, `COMMIT` for the real run |

The rehearsal shows the numbers, and then takes everything back:

```bash
sudo -u postgres psql -d orders -v ON_ERROR_STOP=1 -v finish=ROLLBACK < solutions/10-wrong-delete/restore.sql
```

**Do the numbers fit?** 502 from the backup, and 34 from the invoices. With the 40 test orders, that makes 576. That is exactly the number that the cleanup deleted.

If your sum is not the same, stop and find out why.

**Customers can order while you do this.** The repair only adds numbers that are missing, and never changes an order that is there. We tested it on the practice machine with 240 new orders during the rehearsal and the repair. All of them were saved. If it fits, run it for real:

```bash
sudo -u postgres psql -d orders -v ON_ERROR_STOP=1 -v finish=COMMIT < solutions/10-wrong-delete/restore.sql
```

## Prove it

The two customers first:

```bash
for id in 1508 2061; do curl -s http://localhost/api/orders/$id; echo; done
```

Then all of them. Is there an invoice without an order?

```bash
sudo -u postgres psql -d orders -c "SELECT i.customer, i.product, count(*) FROM orders_from_invoices i LEFT JOIN orders o ON o.id = i.id WHERE o.id IS NULL GROUP BY i.customer, i.product"
```

Only the 40 load test orders. They should be gone.

Last, the counter. The database gives every new order the next number. We added orders with their old numbers, and that doesn't move the counter. So check it:

```bash
sudo -u postgres psql -d orders -c "SELECT max(id) AS highest_order, (SELECT last_value FROM orders_id_seq) AS counter FROM orders"
```

The counter must be the same as the highest order, or higher. Here it is, because the live database already gave out all these numbers before the cleanup. (If a new order arrives at the same moment, the counter can be ahead.)

**If the counter is too low,** for example after a restore into a new database, the next order gets a number that already exists, and fails. We tried this in a copy: "duplicate key value". Before customers can order again, set the counter to the highest order:

```sql
SELECT setval('orders_id_seq', (SELECT max(id) FROM orders));
```

**Don't run this here.** It isn't needed, and customers are ordering.

## Clean up

Keep the copy of the backup until the ticket is closed. After that, delete the copy in `/var/tmp` and the `orders-before-repair` file in your home folder, because both hold customer data. Remove the work tables and the extra database, because they are full copies of customer data. **Check the names twice before you press Enter:**

```bash
sudo -u postgres psql -d orders -c "DROP TABLE orders_from_backup, orders_from_invoices"
```

## Prevent

**1. Say how many rows you expect.** This version of the cleanup stops if the number is not exactly 40:

```bash
cat solutions/10-wrong-delete/cleanup-safe.sql
```

Try it in the `rescue` database, where nothing can go wrong. First with the old condition, without the brackets:

```bash
sed 's/(product_id = 1 OR product_id = 3)/product_id = 1 OR product_id = 3/' solutions/10-wrong-delete/cleanup-safe.sql | sudo -u postgres psql -d rescue
```

`Stopped: 542 rows instead of 40. Nothing was deleted.` Now with the correct condition:

```bash
sudo -u postgres psql -d rescue < solutions/10-wrong-delete/cleanup-safe.sql
```

(542 and not 576, because the copy is from 02:00. The 34 lamp orders from this morning are not in it.)

Then remove the copy:

```bash
sudo -u postgres dropdb rescue
```

**2. Count first.** Before every `DELETE` or `UPDATE`, run a `SELECT count(*)` with the same `WHERE`. And a second person reads the statement.

**3. Make a backup directly before the change,** not only at night. We did it before the repair. The cleanup should have done it, too.

**4. Ask for point-in-time recovery.** The database can also save every change since the last backup. Then you can go back to one minute before the mistake, and you don't need invoices. PostgreSQL calls this "continuous archiving". It needs more space and more care, so it's a project, not a quick fix.

## The records

Example texts. Write your own, with your own times and numbers.

| Record | Text |
|---|---|
| Ticket | **Orders for desk lamps have disappeared.** Two customers called. Orders [number] and [number] can't be found. Orders for other products are still there. The shop is open, and new orders work |
| Change | **Put back the deleted orders.** What: add 502 orders from the 02:00 backup, and 34 from the invoice files. Existing orders are not changed. Risk: low, it runs in a transaction and was rehearsed. Undo: the work tables show exactly which order numbers were added, so keep them until the result is checked |
| Solution | A cleanup deleted 576 orders instead of 40, because of missing brackets in its condition. All 536 customer orders are back, with their old numbers and times. The 40 test orders stay deleted. All new orders from the time of the repair are there, too |
| Problem | **One wrong statement can delete live orders.** 1. Every cleanup checks the number of rows, and stops if it's wrong. Developers, [date]. 2. A second person reads every change to live data. Manager, [date]. 3. A backup directly before each data change. Support, [date]. 4. Plan point-in-time recovery. Database team, [date] |

## Finish

```bash
sudo lab check 10
```

```bash
sudo lab reset 10
```

`reset` deletes all practice orders, the invoices, the backup and the work tables.
