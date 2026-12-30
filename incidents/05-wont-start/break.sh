#!/bin/bash
# A colleague changes the web server's settings, but doesn't test them. Then the server restarts for maintenance.
set -euo pipefail
here=/opt/lab/incidents/05-wont-start; state=/var/lib/lab-05; LAB_SITE=; . /etc/practice-server
conf=$(readlink -f /etc/nginx/sites-enabled/order-app)
systemctl is-active -q postgresql@18-main order-app nginx && nginx -t -q 2>/dev/null || { echo "Stopped: the server is not healthy. Run: sudo lab reset 05"; exit 1; }
[ ! -e $state ] || { echo "Incident 05 is already running. To start again: sudo lab reset 05, then sudo lab break 05"; exit 1; }
grep -q 'proxy_set_header X-Forwarded-Proto $scheme;' "$conf" || { echo "Stopped: the web server's settings are not the lab's own. Nothing was changed."; exit 1; }
mkdir -m 755 $state; cp -p "$conf" $state/order-app.before

# Customers who keep coming, also after the restart
cat > /etc/systemd/system/lab-customers-05.service <<U
[Unit]
Description=Practice customers for incident 05
After=network.target
[Service]
User=nobody
Environment=SITE=${LAB_SITE:-http://localhost}
ExecStart=$here/customers.sh
Restart=always
[Install]
WantedBy=multi-user.target
U
systemctl daemon-reload; systemctl enable -q --now lab-customers-05
echo "Customers are ordering. In three minutes, this server restarts for planned maintenance."
echo "After the restart, the service desk calls: \"Nobody can open the shop.\" Then your work starts."
echo "Your connection will close. That is normal. Wait two minutes, then connect again."
# The change: more time for a bigger finance report. Look closely at the end of the line.
sed -i 's|^\( *\)proxy_set_header X-Forwarded-Proto $scheme;|&\n\1proxy_read_timeout 120s|' "$conf"
# The shop keeps working for three minutes, with the mistake already in the file.
# A timer does the restart, so it also happens if this window is closed.
systemd-run -q --unit=lab-restart-05 --on-active=180 --timer-property=AccuracySec=1s systemctl reboot
sleep 180
echo; echo "Restarting now."
