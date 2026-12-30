#!/bin/bash
# Builds the practice server from the course on a FRESH Ubuntu 26.04 machine.
#
#   sudo ./setup.sh this-computer    a virtual machine on your own computer
#   sudo ./setup.sh cloud-server     a rented server. Nothing is opened to the internet
#
# It is safe to run again if it stops halfway. To remove the lab, delete the machine.
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")"
mode=${1:-}
stop() { echo; echo "Stopped: $*"; exit 1; }
step() { echo; echo "[$(date +%H:%M:%S)] $*"; }
trap 'echo; echo "Setup did not finish. The full log is /var/log/lab-setup.log. You can run the same command again."' ERR

# --- 1. Is this the right machine? Nothing is changed before these checks pass
[[ $mode =~ ^(this-computer|cloud-server)$ ]] || stop "choose one: sudo ./setup.sh this-computer   or   sudo ./setup.sh cloud-server"
[ "$(id -u)" = 0 ] || stop "run this with sudo."
. /etc/os-release
[ "$ID $VERSION_ID" = "ubuntu 26.04" ] || stop "this needs Ubuntu 26.04. You have $PRETTY_NAME."
[ -d /run/systemd/system ] || stop "this needs a full virtual machine or server, not a container."
if [ ! -f /etc/practice-server ]; then
  for c in psql nginx docker java apache2 mysql; do
    command -v $c >/dev/null && stop "$c is already installed. Use a new, empty machine, so nothing of yours can break."
  done
  if [ -e /data ]; then stop "/data already exists. Use a new, empty machine."; fi
  [ "$(df --output=avail -m / | tail -1)" -ge 12000 ] || stop "this needs at least 12 GB of free disk space."
fi
[ "$(free -m | awk '/Mem/{print $2}')" -ge 3400 ] || stop "this needs at least 4 GB of memory."
ip=$(ip -4 route get 1.1.1.1 | sed -n 's/.* src \([0-9.]*\).*/\1/p')
if [ "$mode" = this-computer ]; then
  # In this mode the tools can be opened from outside the machine, so a public address is refused.
  [[ $ip =~ ^(10\.|192\.168\.|172\.(1[6-9]|2[0-9]|3[01])\.) ]] || stop "this machine has a public address. Use: sudo ./setup.sh cloud-server"
  [[ $(cloud-id 2>/dev/null || true) =~ ^(aws|azure|gce|digitalocean|hetzner|oracle|vultr|akamai|openstack)$ ]] && stop "this is a cloud server. Use: sudo ./setup.sh cloud-server"
  bind=0.0.0.0; glpi_url=http://$ip:8090
else
  bind=127.0.0.1; glpi_url=http://localhost:8090
fi
exec > >(tee -a /var/log/lab-setup.log) 2>&1
printf 'LAB_MODE=%s\nLAB_SITE=http://localhost\n' "$mode" > /etc/practice-server
started=$(date +%s)
timedatectl set-timezone UTC      # server, database and ticket times then match

# --- 2. Programs
echo "This takes about 10 to 20 minutes. Most of it is downloading, so a step can look stuck. Leave it running."
step "1 of 5  Installing Java, PostgreSQL, Nginx and Docker"
export DEBIAN_FRONTEND=noninteractive
mkdir -p /etc/postgresql-common
echo "create_main_cluster = false" > /etc/postgresql-common/createcluster.conf
apt_get() { apt-get -qq -o DPkg::Lock::Timeout=600 "$@" >> /var/log/lab-setup-apt.log 2>&1; }
dpkg --configure -a >> /var/log/lab-setup-apt.log 2>&1   # repairs an install that was interrupted
apt_get update
apt_get install -y --no-install-recommends openjdk-25-jre-headless postgresql nginx \
  logrotate lsof curl openssl apache2-utils docker.io docker-compose-v2
id orderapp >/dev/null 2>&1 || useradd --system --no-create-home --shell /usr/sbin/nologin orderapp

# --- 3. The data disk: small and separate, so an incident cannot fill the whole machine
step "2 of 5  Creating the 1 GB data disk"
if [ ! -f /srv/data.img ]; then
  fallocate -l 1G /srv/data.img.new; chmod 600 /srv/data.img.new
  mkfs.ext4 -q -N 65536 -J size=64 -L labdata /srv/data.img.new; mv /srv/data.img.new /srv/data.img
fi
mkdir -p /data
grep -q '^/srv/data.img ' /etc/fstab || echo '/srv/data.img /data ext4 loop,nofail 0 2' >> /etc/fstab
systemctl daemon-reload
mountpoint -q /data || mount /data

# --- 4. The shop: built from the source code in app/
step "3 of 5  Building and starting the shop"
if [ ! -f /opt/order-app/order-app.jar ]; then
  rm -rf /var/tmp/order-app-build; cp -r app /var/tmp/order-app-build
  docker pull -q maven:3.9-eclipse-temurin-25 >/dev/null
  docker run --rm -v /var/tmp/order-app-build:/src -w /src maven:3.9-eclipse-temurin-25 mvn -q -B package
  install -D -m 644 /var/tmp/order-app-build/target/order-app.jar /opt/order-app/order-app.jar
  rm -rf /var/tmp/order-app-build; docker image rm maven:3.9-eclipse-temurin-25 >/dev/null
fi
install -m 755 server/lab-init server/lab /usr/local/sbin/
install -m 644 server/lab-init.service server/order-app.service /etc/systemd/system/
mkdir -p /opt/lab; rm -rf /opt/lab/incidents; cp -r incidents /opt/lab/; rm -rf /opt/lab/app; cp -r app /opt/lab/app; chown -R root:root /opt/lab
find /opt/lab/incidents -name '*.sh' -exec chmod 755 {} +
rm -f /etc/nginx/sites-enabled/default
sed "s/LAB_BIND/$bind/" server/nginx.conf > /etc/nginx/sites-available/order-app
ln -sf ../sites-available/order-app /etc/nginx/sites-enabled/order-app
nginx -t -q
systemctl daemon-reload
systemctl enable -q lab-init order-app nginx
systemctl restart lab-init order-app nginx
for _ in $(seq 90); do curl -fs -m 2 -o /dev/null http://127.0.0.1/api/products && break; sleep 1; done
curl -fs -m 5 -o /dev/null http://127.0.0.1/api/products || stop "the shop did not start. Look in /data/logs/order-app.log"

# --- 5. Monitoring, tickets and email. Every password is created here, on your machine
step "4 of 5  Downloading and starting monitoring, tickets and the email inbox. This is the longest step"
mkdir -p /opt/ops/secrets /var/lib/node-exporter; cp -r ops/. /opt/ops/; chown -R root:root /opt/ops/compose.yaml /opt/ops/grafana /opt/ops/prometheus
sed -i "s/LAB_BIND/$bind/" /opt/ops/compose.yaml
cd /opt/ops; chmod 700 secrets
if [ ! -f secrets/mariadb.list ]; then
  (umask 077
  openssl rand -hex 12 | tr -d '\n' > secrets/grafana_admin; chown 472 secrets/grafana_admin
  p=$(openssl rand -hex 16)
  printf 'GLPI_DB_HOST=glpi-db\nGLPI_DB_PORT=3306\nGLPI_DB_NAME=glpi\nGLPI_DB_USER=glpi\nGLPI_DB_PASSWORD=%s\n' "$p" > secrets/glpi-db.list
  printf 'MARIADB_DATABASE=glpi\nMARIADB_USER=glpi\nMARIADB_PASSWORD=%s\nMARIADB_RANDOM_ROOT_PASSWORD=yes\n' "$p" > secrets/mariadb.list)
fi
docker compose pull -q 2>/dev/null || docker compose pull -q
docker compose up -d --quiet-pull >> /var/log/lab-setup.log 2>&1

step "5 of 5  Creating the three ticket accounts"
glpi() { docker compose exec -T glpi php bin/console -n "$@" </dev/null; }
glpi_sql() { docker compose exec -T glpi-db sh -c 'mariadb -N -u"$MARIADB_USER" -p"$MARIADB_PASSWORD" glpi -e "$1"' sh "$1" </dev/null; }
ready=no
for _ in $(seq 120); do
  page=$(curl -fs -L -m 5 http://127.0.0.1:8090/ 2>/dev/null || true)
  if [[ $page == *login_password* ]] && [ "$(glpi_sql "select count(*) from glpi_users where name='glpi'" 2>/dev/null)" = 1 ]; then ready=yes; break; fi
  sleep 3
done
[ $ready = yes ] || stop "GLPI did not start. Run this command again in a few minutes."
if [ ! -f secrets/logins.txt ]; then
  (umask 077; : > secrets/logins.new
  # GLPI starts with well-known passwords. Change the admin's, and switch the others off.
  for u in glpi tech normal post-only; do
    p=$(openssl rand -hex 12); glpi user:reset_password -p "$p" "$u" >/dev/null
    if [ $u = glpi ]; then printf '%-9s %-18s %s\n' GLPI "$u" "$p" >> secrets/logins.new; else glpi user:disable "$u" >/dev/null; fi
  done
  # 6 = Technician, 7 = Supervisor
  for a in service.desk:6 support.engineer:6 it.manager:7; do
    u=${a%%:*}; p=$(openssl rand -hex 12)
    glpi user:create -p "$p" "$u" >/dev/null 2>&1 || glpi user:reset_password -p "$p" "$u" >/dev/null
    glpi user:grant -r -p "${a##*:}" "$u" >/dev/null
    glpi_sql "update glpi_users set profiles_id=${a##*:} where name='$u'"
    printf '%-9s %-18s %s\n' GLPI "$u" "$p" >> secrets/logins.new
  done
  printf '%-9s %-18s %s\n' Grafana admin "$(cat secrets/grafana_admin)" >> secrets/logins.new)
  mv secrets/logins.new secrets/logins.txt
fi
glpi config:set url_base "$glpi_url" >/dev/null

echo; lab status || true
took=$(( $(date +%s) - started ))
echo; echo "Finished in $((took / 60)) min $((took % 60)) s. Next: sudo lab logins"
