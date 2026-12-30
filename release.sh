#!/bin/bash
# Builds the shop from the source code in app/ and puts it live. Takes a minute or two.
#
#   sudo ./release.sh          build, install and restart
#   sudo ./release.sh test     the same, then place test orders. If one fails, go back to the version before
#   sudo ./release.sh undo     go back to the version before
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")"
[ -f /etc/practice-server ] || { echo "Stopped: this is not a practice server."; exit 1; }
[ "$(id -u)" = 0 ] || { echo "Run this with sudo: sudo ./release.sh"; exit 1; }
live=/opt/order-app/order-app.jar; build=/var/tmp/order-app-build; log=/var/log/lab-release.log
if [ "${1:-}" = undo ]; then
  [ -f $live.before ] || { echo "There is no earlier version to go back to."; exit 1; }
  mv $live.before $live
else
  echo "Building the shop. The first time also downloads the build tools."
  rm -rf $build; cp -r app $build
  docker run --rm -v $build:/src -v lab-maven:/root/.m2 -w /src maven:3.9-eclipse-temurin-25 mvn -q -B package > $log 2>&1 \
    || { grep -m 5 ERROR $log || tail -n 5 $log; echo; echo "The build failed. Nothing was changed on the live shop."; exit 1; }
  # Get every new file ready first. If something fails here, nothing has changed on the live shop.
  new=/opt/lab/incidents.new; rm -rf $new
  cp -r incidents $new && install -D -m 644 $build/target/order-app.jar $live.new \
    || { rm -rf $new $live.new; echo "The new files could not be copied. Nothing was changed on the live shop."; exit 1; }
  chown -R root:root $new; find $new -name '*.sh' -exec chmod 755 {} +
  # Then swap them in. The version before stays in order-app.jar.before.
  # The same version again? Then keep the older copy, so undo still goes back to something different.
  if [ -f $live ] && ! cmp -s $live $live.new; then cp -p $live $live.before; fi
  mv $live.new $live
  rm -rf /opt/lab/incidents; mv $new /opt/lab/incidents   # new incidents, after a git pull
  rm -rf /opt/lab/app; cp -r app /opt/lab/app      # incident 08 builds its new version from this
  rm -rf $build
fi
echo "Restarting the shop."
systemctl restart order-app
for _ in $(seq 60); do curl -fs -m 2 -o /dev/null http://127.0.0.1:8080/actuator/health && { echo "Live."; live_now=yes; break; }; sleep 1; done
[ "${live_now:-}" = yes ] || { echo "The shop did not start. Look in /data/logs/order-app.log, or go back: sudo ./release.sh undo"; exit 1; }
[ "${1:-}" = test ] || exit 0
# "Live" only means that the app has started. So do what customers do: place an order, and check what was really saved.
# A desk lamp costs 45.50. WELCOME10 takes 4.55 off.
order() {   # $1 = more fields for the order, $2 = the total and discount that we expect in the database
  local id saved
  id=$(curl -s -m 15 -X POST -H 'Content-Type: application/json' -d "{\"customer\":\"Release test\",\"productId\":3,\"quantity\":1$1}" http://127.0.0.1:8080/api/orders \
    | python3 -c 'import json,sys; print(int(json.load(sys.stdin)["id"]))' 2>/dev/null) || { echo "FAILED, not saved"; return 1; }
  saved=$(cd /; runuser -u postgres -- psql -d orders -AtF ' ' -c "SELECT total, to_jsonb(o)->>'discount' FROM orders o WHERE id = $id")
  [ "${saved% }" = "$2" ] || { echo "FAILED, order $id has the wrong total or discount: $saved"; return 1; }
  echo "OK, order $id is saved with the right total"
}
codes=no; if grep -q WELCOME10 app/src/main/java/online/ordering/OrderStore.java; then codes=yes; fi
bad=0; expect=45.50; if [ $codes = yes ]; then expect="45.50 0.00"; fi
echo "Test order without a discount code: $(order '' "$expect")" | tee /run/release-test
if [ $codes = yes ]; then echo "Test order with a discount code: $(order ',"discountCode":"WELCOME10"' '40.95 4.55')" | tee -a /run/release-test; fi
if grep -q FAILED /run/release-test; then bad=1; fi
[ $bad = 1 ] || { echo "The release test passed."; exit 0; }
# Going back changes only the app, not the database. In this lab, we checked before that the old version works with the new column.
echo "The release test failed. Going back to the version before."
"./$(basename "$0")" undo || exit 1
if curl -fs -m 15 -o /dev/null -X POST -H 'Content-Type: application/json' -d '{"customer":"Release test","productId":3,"quantity":1}' http://127.0.0.1:8080/api/orders; then
  echo "Customers can order again, with the version before."
else
  echo "WARNING: the version before can't save an order either. Did the release change the database? Call the developers now."
fi
exit 1
