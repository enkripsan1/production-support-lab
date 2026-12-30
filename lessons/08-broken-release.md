# Incident 08: commands from the video

**This page contains the answer.** Try the incident first: `sudo lab break 08`

It takes about two minutes to start. Your numbers will be different from the video.

Copy the commands from the page on GitHub, not from the file in your terminal.

**The `lab` folder** is where you cloned the files. In a new terminal, run `cd ~/lab` first.

## Investigate

First, do what a customer does. Open the shop and place an order. Leave the new box "Discount code" empty, like most customers. You see "Internal Server Error".

Is the shop up? Ask its health check:

```bash
curl -s http://127.0.0.1:8080/actuator/health; echo
```

It says `UP`. The app is running, and it can reach its database. But the health check never places an order, so it can't see this fault.

What changed today?

```bash
cat /opt/order-app/RELEASE-NOTES.txt
```

```bash
ls -l /opt/order-app
```

A new version went live a few minutes ago. `order-app.jar` is live now, and `order-app.jar.before` is the version before.

Read the line "Tested" again. They tested an order **with** a code. So compare the two, one after the other:

```bash
curl -s -w ' %{http_code}\n' -X POST -H 'Content-Type: application/json' -d '{"customer":"Support test","productId":3,"quantity":1,"discountCode":"WELCOME10"}' http://localhost/api/orders
```

```bash
curl -s -w ' %{http_code}\n' -X POST -H 'Content-Type: application/json' -d '{"customer":"Support test","productId":3,"quantity":1}' http://localhost/api/orders
```

With a code, `201`: the order is saved. Without a code, `500`. These are real orders, so use a clear name like "Support test", and tell the business about them.

Now the log, and the number of failed orders so far:

```bash
sudo grep -A 1 NullPointerException /data/logs/order-app.log | tail -n 2
```

```bash
sudo grep -c '^java.lang.NullPointerException' /data/logs/order-app.log
```

## Go back, or correct it?

| | Go back to the version before | Correct the new version |
|---|---|---|
| Time | About a minute | Unknown. Somebody must find it, correct it, test it and release it |
| Risk | Low. This version worked this morning | Higher. It is new code, written under pressure |
| What you lose | The new feature, for now | Orders, for as long as it takes |

**Customers can't order, so go back first.** You don't need to understand the line of code before you help them.

**But check one thing: did the release change the database?** Going back changes only the app. The database stays as it is now. Can the old version still work with it?

```bash
sudo -u postgres psql -d orders -c "\d orders"
```

There is a new column, `discount`. The old version doesn't know it. That's fine here, because the column has a default: `0`. Every order from the old version gets a 0.

**Without a default, going back makes it worse.** We tried it in our lab: with `not null` and no default, the old version could not save any order.

A new column with a default is often safe, but not always. Read every database change in the release. If it deleted or renamed something, changed the type of a column, or added a new rule, going back may not be safe. Then ask the developers first.

## Stop the problem

Save the evidence first:

```bash
sudo cp /data/logs/order-app.log /var/tmp/incident-08.log
```

```bash
sudo cp /opt/order-app/order-app.jar /var/tmp/incident-08-broken.jar
```

Get a yes from the manager. Then run this from the `lab` folder. The shop is closed for a short time while it restarts:

```bash
sudo ./release.sh undo
```

`Live.` only means that the app has started. So place an order, without a code:

```bash
curl -s -w ' %{http_code}\n' -X POST -H 'Content-Type: application/json' -d '{"customer":"Support test","productId":3,"quantity":1}' http://localhost/api/orders
```

`201`. Now tell the business: customers can order again, and discount codes are switched off for now.

**One thing to tell the business.** A customer who still has the new page open can type a code now. The old version ignores it, and saves the order at the full price. We tested that.

What about the customers who used a code while it worked? Their orders are still there:

```bash
sudo -u postgres psql -d orders -c "SELECT count(*), sum(discount) FROM orders WHERE discount > 0"
```

## Find the line

The log said which value was missing, and where: `OrderStore.java`. The change in this release is in one file. Lines with `-` went out, and lines with `+` came in:

```bash
grep -n '^[+-]' incidents/08-broken-release/discount-codes.patch
```

Find the line with `equals`. It takes the customer's code, and compares it with `WELCOME10`. But if the box is empty, there is no code. In Java, "nothing" is called `null`, and you can't ask `null` a question. That is a **NullPointerException**.

## The question we ask the AI

The first question in the video is short:

~~~text
We released a new version of our Java web shop (Spring Boot, PostgreSQL) on an Ubuntu server today. Now customers see "Internal Server Error" when they place an order. The health check is green. What do I do?
~~~

This is the full second question. Use your own numbers. Never paste passwords, customer data or internal names.

~~~text
I support a Java web shop (Spring Boot, PostgreSQL). We released a new version today, with discount codes. Since then, most orders fail with "Internal Server Error".

What I saw: the health check says UP. An order with the code WELCOME10 works. An order without a code fails with code 500. We already went back to the version before, and customers can order again.
What I checked: the log says:

java.lang.NullPointerException: Cannot invoke "String.equals(Object)" because the return value of "online.ordering.OrderController$NewOrder.discountCode()" is null
	at online.ordering.OrderStore.create(OrderStore.java:37)

This is line 37:

BigDecimal rate = r.discountCode().equals("WELCOME10") ? new BigDecimal("0.10") : BigDecimal.ZERO;

The shop's page sends null when the box is empty. The release also added a column to the table orders: discount numeric(12,2) NOT NULL DEFAULT 0. The old version does not know this column.

Explain the cause in simple words. Give me the smallest correct change. Was it safe to go back with the new column in the database? What should we test before and after the next release?
~~~

## Fix

Now there's time to do it properly. In this lab, you also play the developer. First, bring the release into your `lab` folder, and then the correction:

```bash
git apply incidents/08-broken-release/discount-codes.patch
```

```bash
git apply solutions/08-broken-release/discount-codes-fix.patch
```

```bash
grep -n 'WELCOME10' app/src/main/java/online/ordering/OrderStore.java
```

It now asks the other way round: is `WELCOME10` the same as the customer's code? `WELCOME10` is never `null`, so the question always has an answer.

At work, you test this on a test server first. The lab has only one server, so the release tests itself. Get the change approved, and then:

```bash
sudo ./release.sh test
```

This time, it places two orders after the release: one without a code, and one with a code. It checks that both are saved, with the right total and discount. **If a test fails, it goes back to the version before, without asking.**

**That is only safe because you checked the database first.** The script takes back the app, not the database changes. At work, let a script go back by itself only when you know that the old version works with the new database, and when the manager agreed to it before the release.

**Did it say "The build failed"?** Nothing changed on the live shop, so don't use `undo`.

## Prevent

**1. After every release, place an order.** That is what `release.sh test` does. The health check says that the app runs. The test order says that customers can buy.

Do you want to see it stop a bad release? This puts the fault back, and releases it. The shop goes back by itself after a minute or two:

```bash
git apply -R solutions/08-broken-release/discount-codes-fix.patch
```

```bash
sudo ./release.sh test
```

Now put the correction in again, and release it:

```bash
git apply solutions/08-broken-release/discount-codes-fix.patch
```

```bash
sudo ./release.sh test
```

**2. Test the empty box.** For every new box on a page, test it with a good value, with a wrong value, and with nothing.

**3. Write in every release note how to go back,** what the release changes in the database, and if the old version can still work with it.

## The records

Example texts. Write your own, with your own times and numbers.

| Record | Text |
|---|---|
| Ticket | **Customers can't order. The shop says "Internal Server Error".** Since [time] UTC, a few minutes after the release "Discount codes". Orders with a discount code work. We tested both |
| Change 1 | **Emergency: go back to the version before.** What: `release.sh undo`. Why: orders without a discount code fail. Risk: no discount codes for now, and the shop closes for up to 90 seconds. Database: the new column has a default, so the old version can work with it. Undo: release the new version again |
| Change 2 | **Release the corrected discount codes.** What: accept an order without a code. Test: one order without a code and one with a code, straight after the release. Undo: automatic if a test order fails. Approved in advance, because the old version works with the new column |
| Solution | The new version could not save an order without a discount code. We went back to the version before at [time]. The correction is live since [time], and both kinds of order are tested. [number] orders failed |
| Problem | **A release stopped most orders, and no test found it.** 1. Place test orders after every release, and go back if one fails. Support, [date]. 2. Test every new box empty, too. Developers, [date]. 3. Write "how to go back" and "database changes" in every release note. Release manager, [date] |

## Finish

```bash
sudo lab check 08
```

```bash
sudo lab reset 08
```

The incident must still be running, so use `check` before `reset`. **`reset` deletes all practice orders,** and empties the app's log. Your corrected version stays live.

To practise again, take the discount codes out first. This brings back the old version of four files, and **deletes your own changes in them**. Copy them first if you want to keep them:

```bash
git restore app/src/main/java/online/ordering/OrderController.java app/src/main/java/online/ordering/OrderStore.java app/src/main/resources/schema.sql app/src/main/resources/static/index.html && sudo ./release.sh
```

```bash
sudo lab reset 08
```
