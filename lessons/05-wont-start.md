# Incident 05: commands from the video

**This page contains the answer.** Try the incident first: `sudo lab break 05`

**Your practice server restarts after three minutes, and your connection closes.** That is part of the incident. Wait two minutes after that, then connect again. Do you want to stop before the restart? Run `sudo lab reset 05`. Your numbers will be different from the video.

- **On your own computer:** run `multipass shell order-lab`, then `sudo lab logins`, because the address can change after a restart.
- **On a rented server:** connect again, and open the SSH connection from the README again. The browser may show a different message there, so trust the `curl` command below.

Copy the commands from the page on GitHub, not from the file in your terminal.

**The `lab` folder** is where you cloned the files. You don't need it for this incident's commands, but `git pull` and `release.sh` run there. In a new terminal, run `cd ~/lab` first.

## Investigate

First, do what a customer does: open the shop. The browser says it can't connect.

| Command | What to look for |
|---|---|
| `curl -m 10 http://localhost/api/products` | `Failed to connect`. In lesson 4 the shop took the request and never answered. This time, nobody takes the request at all |
| `curl -m 10 http://127.0.0.1:8080/api/products` | A list of products. The order app itself is fine. That is why the monitoring is green |
| `systemctl --failed` | The services that failed. Look for `nginx.service`. A service that is only switched off is not in this list, so always open the shop too |
| `systemctl status nginx` | `failed`, and the last lines of its log. Long lines are cut, so read the full reason with `journalctl` below. Press `q` if you get stuck |
| `sudo systemctl start nginx` | It fails again. The same settings give the same result |
| `sudo journalctl -u nginx -b --no-pager` | The reason. `-u` means one service, and `-b` means only since the last start of the server |

**Do you also see `systemd-networkd-wait-online` in the failed list?** That can happen on a virtual machine. It has nothing to do with this incident. When a list has two names, ask which one the customer needs.

Nginx is the web server. It is the front door of the shop: every customer reaches Nginx first, and Nginx passes the request to the order app.

Now read the file. The error gives you a file and a line number:

```bash
grep -n "" /etc/nginx/sites-enabled/order-app
```

**Two paths, one file.** `sites-enabled/order-app` is only a link to `sites-available/order-app`. Nginx reads the link, and we edit the real file.

**The line in the error is where Nginx noticed the problem.** The mistake can be just before it. In this file, a setting like `proxy_pass` ends with a semicolon. Only the lines with curly brackets are different.

## Why did it work before the restart?

| Command | What to look for |
|---|---|
| `stat -c '%y' /etc/nginx/sites-available/order-app` | When somebody last changed the file |
| `sudo journalctl -u nginx -b -1 --no-pager` | Find the last line that says `Started`. It is older than the change. The `Stopped` lines are the planned restart |

Nginx reads its settings when it starts, or when we tell it to reload. Then it keeps them in memory. So the mistake waited in the file until the next start. The restart didn't break the shop. It showed a fault that was already there.

## The question we ask the AI

This is the full second question from the video. Use your own numbers. Never paste passwords, customer data or internal names.

~~~text
I support a web shop on an Ubuntu server. Nginx passes requests to a Java app on port 8080. After a planned restart of the server, nobody can open the shop.

What I saw: the browser says "refused to connect". The Java app answers on port 8080. Only nginx failed to start.
What I checked: the log of nginx says: unexpected "}" in /etc/nginx/sites-enabled/order-app:21. These are lines 13 to 21:

    location / {
        limit_req zone=orders burst=20 nodelay;
        limit_req_status 429;
        proxy_pass http://127.0.0.1:8080;
        proxy_set_header Host $host;
        proxy_set_header X-Forwarded-For $remote_addr;
        proxy_set_header X-Forwarded-Proto $scheme;
        proxy_read_timeout 120s
    }

The file was changed at 17:38 today. The server restarted at 17:41. Before that, nginx was last started at 09:48.

Explain the cause in simple words, and why the shop worked until the restart. Give me the smallest correct change, and how to test it before I start nginx. Say how we can prevent this.
~~~

## Fix

Get the change approved first. Ask your colleague what the new line is for. Finance is planning a much bigger report, which may need more than a minute. Nginx normally waits 60 seconds for the next part of the app's answer, so your colleague raised that to 120. Keep the line, and correct it.

Save a copy, add the missing semicolon, and compare. This copy still has the mistake, so to undo the change, remove the new line. Don't put the copy back:

```bash
sudo cp /etc/nginx/sites-available/order-app /var/tmp/order-app.nginx.before
```

```bash
sudo sed -i 's/proxy_read_timeout 120s$/proxy_read_timeout 120s;/' /etc/nginx/sites-available/order-app
```

```bash
diff /var/tmp/order-app.nginx.before /etc/nginx/sites-available/order-app
```

Only one line is different, and the new line ends with a semicolon.

**Test before you start it.** This reads the settings, and changes nothing:

```bash
sudo nginx -t
```

Only when it says `test is successful`:

```bash
sudo systemctl start nginx
```

```bash
systemctl is-active nginx; systemctl is-enabled nginx
```

`enabled` means Linux will try to start it next time. It was enabled before, too, so it is the test above that tells you the settings are good.

Then open the shop, and place an order.

At work, send the update to the business as soon as orders work. Don't wait for the prevention work.

## Prevent

**1. After every change, test and reload.** A reload reads the new settings without closing the shop. If there is a mistake, Nginx refuses the new settings and keeps working with the old ones:

```bash
sudo nginx -t && sudo systemctl reload nginx
```

**Try it yourself, but only in your lab.** Make the same mistake again, with the shop open:

```bash
sudo sed -i 's/proxy_read_timeout 120s;/proxy_read_timeout 120s/' /etc/nginx/sites-available/order-app
```

```bash
sudo systemctl reload nginx
```

The reload fails, and the shop still opens. But the broken file is waiting for the next restart. So put the semicolon back with the command from "Fix", and run the test and reload again.

**2. Before every planned restart,** run `sudo nginx -t` and `systemctl --failed`. After it, place an order like a customer.

**3. Add an alert for missing orders.** None of our alerts asks if customers can reach the shop. In Grafana, duplicate the alert "Orders are failing", and change the boxes below. The video duplicates the busy workers alert from lesson 4. Both ways work, but check the no-data box. Grafana asks if you want to copy a "provisioned" rule. That only means that it came with the lab. Choose **Copy**.

| Box | Value |
|---|---|
| Name | `No orders for three minutes` |
| Query (choose Code) | see below |
| Condition | Is below `1` |
| Folder | Order platform |
| Evaluation group | The box is empty. Click **New evaluation group**: name `missing-orders`, every `10s` |
| Pending period | `2m` |
| Configure no data and error handling | Alert state if no data: `Alerting` |
| Notifications | Leave "Default policy". It already sends to On-call email |
| Summary | `Nobody can order, even if the lights are green. Open the shop like a customer.` |

The query counts the orders of the last minute. The pending period adds two more minutes, so the alert comes after about three.

```text
sum(increase(http_server_requests_seconds_count{uri="/api/orders",method="POST",status=~"2.."}[1m])) or vector(0)
```

**Choose your own time at work.** A small shop can have no orders for hours at night. **Add a second check from outside too:** a program on another server that opens your shop every minute, like a customer. Our monitoring runs on the same server as the shop. If the whole server is down, it can't send an email.

Test the alert. Stop the web server, wait three to four minutes for the email, and start it again:

```bash
sudo systemctl stop nginx
```

```bash
sudo systemctl start nginx
```

## The records

These are the texts from the video. Write your own, with your own times and numbers.

| Record | Text |
|---|---|
| Ticket | **Customers can't open the shop.** It started after the planned restart at 17:41 UTC. The browser says: This site can't be reached. Refused to connect. We tested it too. Every customer is affected |
| Change | **Emergency: add a missing semicolon to the Nginx settings.** What: add one semicolon, test the settings, start Nginx. Why: Nginx can't start, so nobody can open the shop. Risk: low. The shop is already closed. Undo: remove the new line, and test again |
| Solution | One semicolon was missing in the Nginx settings. We added it and tested it. Order [number] is saved. |
| Problem | **A settings mistake can wait until the next restart.** 1. Record every change, even one line. Support, 5 January. 2. Test the settings after every change. Support, 5 January. 3. Checklist for every planned restart. Operations, 12 January. 4. Check the shop from outside. Monitoring, 12 January |

## Finish

At work, close every record too: the ticket, the planned change and the emergency change.

```bash
sudo lab check 05
```

```bash
sudo lab reset 05
```

The incident must still be running, so use `check` before `reset`. `reset` stops the practice customers, so the new alert will send you an email. Pause or delete it when you have finished.
