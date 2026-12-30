# Production support practice lab

A small company system that you can break and repair: a Java shop, a PostgreSQL database, monitoring, a ticket system and an email inbox. It is the same system you see in the course videos.

**Use it only for practice.** It runs on a separate machine, so your own computer and files are not touched.

**Where we tested it:** on a Mac with an Apple chip. It is not yet tested on Windows, on an Intel or AMD computer, or on a rented server.

**The whole plan:** create the machine, copy the files into it, run one script, sign in from your browser, then break it and repair it.

## Before you start

You don't need to be a Linux expert. You should be able to:

- open a terminal, paste a command and read what it prints
- move between folders (`cd`) and list files (`ls`)
- read a file (`cat`, `less`, `tail`)

You don't need to know Java, databases or Docker.

## What you need

| | |
|---|---|
| Computer | Mac (macOS 14 or later), Windows 10 (version 1809 or later) or Windows 11, or Linux |
| Memory | 8 GB or more in your computer. The lab uses 4 GB of it |
| Disk | 20 GB free |
| Internet | Needed for the setup |

If your computer is too small, use a rented server. See [Use a rented server](#use-a-rented-server).

## 1. Create the machine

Install [Multipass](https://canonical.com/multipass/install). It is free, and it runs Ubuntu in a virtual machine on your computer.

**On Windows, do this first:** open "Turn Windows features on or off", tick **Virtual Machine Platform**, and restart. If Multipass still can't start a machine, virtualisation may be switched off in your computer's BIOS or UEFI settings. Search for your computer's model and "enable virtualization".

Then open Terminal (Mac, Linux) or PowerShell (Windows):

```bash
multipass launch 26.04 --name order-lab --cpus 2 --memory 4G --disk 20G
```

```bash
multipass shell order-lab
```

The start of the line now says `ubuntu@order-lab`. You are inside the practice machine. Run the commands in steps 2 to 4 there.

## 2. Install the lab

```bash
git clone https://github.com/enkripsan1/production-support-lab.git lab
```

```bash
cd lab
```

Read the script before you run it. That is a good habit with any script from the internet.

```bash
less setup.sh
```

Press the space bar to move down. **Press `q` to leave.**

```bash
sudo ./setup.sh this-computer
```

When it finishes, all six lines should say `OK`. If it stops halfway, run the same command again.

**Stuck at `Cloning into 'lab'...`, or a download that never moves?** The usual cause is a VPN on your computer. Press `Ctrl` and `C`, turn the VPN off, and run the command again. If you must keep the VPN on, run this inside the practice machine first. It sends smaller network packets, and it lasts until the machine restarts:

```bash
sudo ip link set dev $(ip route show default | awk '{print $5; exit}') mtu 1380
```

## 3. Sign in

```bash
sudo lab logins
```

This shows the four addresses, the usernames and the passwords. The passwords were created on your machine, and nobody else has them. Open the addresses in the normal browser on your own computer.

### What the addresses mean

Yours will look like `http://192.168.252.3:3000`. It has two important parts:

- **`192.168.252.3` is the machine.** It is a private address for your practice machine. It doesn't work from the internet.
- **`3000` is the port.** Think of the machine as a building, and each port as a numbered door. A different program answers at each door.

| Door (port) | What answers | Opens in your browser? |
|---|---|---|
| none shown, so 80 | The shop | Yes |
| 3000 | Grafana, the monitoring | Yes |
| 8090 | GLPI, the tickets | Yes |
| 8025 | The email inbox | Yes |
| 8080, 5432, 9090, 9100, 1025 | The Java app, the database, Prometheus, server figures and incoming email | No. They only answer inside the machine |

**`localhost` means "this computer", the one you are using right now.** So the same word points to different places:

| Where you use `http://localhost` | What it means | Do you see the shop? |
|---|---|---|
| Inside the practice machine | The practice machine | Yes |
| In the browser on your own computer | Your own computer | No. Use the addresses from `sudo lab logins` |
| On your own computer, with a [rented server](#use-a-rented-server) | Your computer, but the SSH connection passes it on to the server | Yes, at `http://localhost:8088` |

`127.0.0.1` means the same as `localhost`.

### The accounts

These are for the ticket system. `glpi` is its administrator. You don't need it for the lessons.

| Account | Role in the lessons |
|---|---|
| `service.desk` | Registers the incident and closes it |
| `support.engineer` | Finds the cause and fixes it. That's you |
| `it.manager` | Assigns the ticket and approves changes |

Tip: open each account in a different browser, or in a private window, so you can stay signed in to all three.

## 4. Run an incident

| Command | What it does |
|---|---|
| `sudo lab break 01` | Starts the incident. Wait for the word ALERT, or for a customer's call |
| `sudo lab hint 01 1` | Shows a hint. There are three |
| `sudo lab check 01` | Checks your fix |
| `sudo lab reset 01` | Makes the server healthy again. Deletes the test orders |
| `sudo lab status` | Shows if everything is running |

### Your first incident

1. Run `sudo lab break 01` and wait for the word ALERT. (Incident 03 starts with a customer's call. Incident 05 restarts your machine, so connect again after two minutes.)
2. Open the shop and place an order. See what the customer sees.
3. Open the inbox and the Grafana dashboard. Read the alert.
   - Can't find the dashboard? In Grafana, open Dashboards, and look for the one with the `orders` tag.
   - The buttons in an email use `localhost`, so they don't open on your own computer. Open Grafana with the address from `sudo lab logins`.
4. Look around the server for 15 minutes. Write down what you find.
5. Stuck? Use the hints, one at a time. That's normal, and it isn't cheating.
6. Still stuck? Watch the lesson, and repair your own server with it.
7. Run `sudo lab check 01`. When every line says PASS, run `sudo lab reset 01`.

Finish one incident with `reset` before you start the next. During an incident, `sudo lab status` can say FAILED. That is part of the incident.

| Incident | Commands from the video | Solution files |
|---|---|---|
| 01 The disk is full | [lessons/01-disk-full.md](lessons/01-disk-full.md) | [solutions/01-disk-full](solutions/01-disk-full) |
| 02 Nothing can be written | [lessons/02-too-many-files.md](lessons/02-too-many-files.md) | [solutions/02-too-many-files](solutions/02-too-many-files) |
| 03 The app keeps stopping | [lessons/03-app-keeps-stopping.md](lessons/03-app-keeps-stopping.md) | [solutions/03-app-killed](solutions/03-app-killed) |
| 04 The shop doesn't answer | [lessons/04-no-answer.md](lessons/04-no-answer.md) | On the lesson page. You correct the code yourself |
| 05 The shop won't open | [lessons/05-wont-start.md](lessons/05-wont-start.md) | On the lesson page. You correct the settings yourself |
| 06 Every request waits, then fails | [lessons/06-out-of-connections.md](lessons/06-out-of-connections.md) | [solutions/06-out-of-connections](solutions/06-out-of-connections) |
| 07 The slow report | [lessons/07-slow-report.md](lessons/07-slow-report.md) | On the lesson page |
| 08 A release breaks the shop | [lessons/08-broken-release.md](lessons/08-broken-release.md) | [solutions/08-broken-release](solutions/08-broken-release) |
| 09 The empty backups | [lessons/09-empty-backups.md](lessons/09-empty-backups.md) | [solutions/09-empty-backups](solutions/09-empty-backups) |
| 10 The wrong orders deleted | [lessons/10-wrong-delete.md](lessons/10-wrong-delete.md) | [solutions/10-wrong-delete](solutions/10-wrong-delete) |

**Try each incident before you open the lesson or solution files.** They contain the answer.

**Did you install the lab before the newest incident came out?** Reset any running incident first. Then run these in the `lab` folder. The second one builds the newest shop, and adds the new incidents:

```bash
git pull
```

```bash
sudo ./release.sh
```

## Stop, start and remove

Reset a running incident first. Then leave the machine:

```bash
exit
```

Run these on your own computer, not inside the machine.

| Command | What it does |
|---|---|
| `multipass stop order-lab` | Stops the machine and frees its memory |
| `multipass start order-lab` | Starts it again. Give it two minutes |
| `multipass delete --purge order-lab` | Deletes the machine and everything in it |

**Coming back another day?** Start the machine, go inside, and go to the lab folder:

```bash
multipass start order-lab
```

```bash
multipass shell order-lab
```

```bash
cd lab
```

You don't run the setup again. The address can change after a restart. `sudo lab logins` always shows the current one.

## Use a rented server

Rent a **new, empty** Ubuntu 26.04 server with at least 4 GB of memory and 20 GB of disk. Never use a server that does other work.

Connect to it, follow step 2, but run this instead:

```bash
sudo ./setup.sh cloud-server
```

In this mode, the lab opens nothing to the internet. You reach it through your SSH connection. Run this on your own computer, with your server's username and address, and leave it open. Each `-L` connects one door on your computer to one door on the server, so here you do use `localhost`:

```bash
ssh -N -L 8088:127.0.0.1:80 -L 3000:127.0.0.1:3000 -L 8090:127.0.0.1:8090 -L 8025:127.0.0.1:8025 USER@SERVER_ADDRESS
```

Your shop is then at http://localhost:8088. When you finish the course, delete the server, or you will keep paying for it.

## What is different from the videos

- The videos use a public website address. Your shop has a private address on your own computer.
- Order numbers, times and file sizes change on every run.
- Email addresses end in `shop.example`. No email leaves your machine.

## How it works, end to end

**One order**

![One order: your browser, port 80 to Nginx, port 8080 to the Java shop, port 5432 to the PostgreSQL database. The answer comes back the same way.](images/one-order.jpg)

The answer goes back the same way. If one part stops, the customer sees an error.

**One incident**

![One incident: the shop and server are checked by Prometheus every 10 seconds. Grafana compares the numbers with its alert rules and sends an email. Then the service desk registers a ticket, the support engineer fixes the cause, and the ticket is closed.](images/one-incident.jpg)

The email is automatic. The ticket is not: a person reads the alert and registers it. That person is you.

**Where things are**

| Part | Where |
|---|---|
| Shop (Java, Spring Boot) | Source in `app/`, runs as `order-app` |
| Log and settings | `/data/logs/order-app.log`, `/etc/order-app/settings.conf` |
| Database (PostgreSQL 18) | `/data/postgresql` |
| Web server (Nginx) | `/etc/nginx/sites-available/order-app` |
| Monitoring, tickets, inbox | Docker containers, `/opt/ops` |
| Data disk | `/data`, 1 GB, kept small so it fills quickly |
