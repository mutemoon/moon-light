#!/bin/sh
# Runs on the server as root, next to moba-gamed and gamed.service. Keeps the room code across upgrades.
set -eu
cd "$(dirname "$0")"
wait=$1
env=/etc/moba-gamed.env
if [ ! -f $env ]; then
  code=$(head -c 10 /dev/urandom | base32 | tr -d '=\n')
  (umask 077 && echo "ARGS=\"--port 27600 --wait $wait --code $code\"" > $env)
fi
# Matches arranged by the control plane, once it is installed here.
if [ -f /etc/moba-server.env ] && ! grep -q MOON_FLEET_KEY $env; then
  (umask 077 && sed 's#"$# --control http://127.0.0.1:8786 --name jd --host 117.72.214.5 --max-rooms 20"#' $env > $env.new \
    && sed -n 's/^FLEET_KEY=/MOON_FLEET_KEY=/p' /etc/moba-server.env >> $env.new && mv $env.new $env)
fi
mkdir -p /opt/moba-gamed && chmod 755 /opt/moba-gamed
install -m 755 moba-gamed /opt/moba-gamed/moba-gamed.new
mv /opt/moba-gamed/moba-gamed.new /opt/moba-gamed/moba-gamed
install -m 644 gamed.service /etc/systemd/system/moba-gamed.service
systemctl daemon-reload
systemctl enable -q moba-gamed
systemctl restart moba-gamed
sleep 2
systemctl is-active --quiet moba-gamed || { journalctl -u moba-gamed -n 20 --no-pager; exit 1; }
if command -v ufw >/dev/null && ufw status | grep -q "Status: active" && ! ufw status | grep -q 27600/udp; then
  echo "ufw is active; also run: sudo ufw allow 27600/udp"
fi
sed -n 's/.*--code \([A-Z0-9]*\).*/CODE \1/p' $env
