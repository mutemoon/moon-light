#!/bin/sh
# Runs on the server as root, next to moba-gamed and gamed.service. Keeps the room code across upgrades.
set -eu
cd "$(dirname "$0")"
wait=$1
env=/etc/moon-gamed.env
if [ ! -f $env ]; then
  code=$(head -c 10 /dev/urandom | base32 | tr -d '=\n')
  (umask 077 && echo "ARGS=\"--port 27600 --wait $wait --code $code\"" > $env)
fi
# Matches arranged by the control plane, once it is installed here.
if [ -f /etc/moon-server.env ] && ! grep -q MOON_FLEET_KEY $env; then
  (umask 077 && sed 's#"$# --control https://117.72.214.5/moon --name jd --host 117.72.214.5 --max-rooms 20"#' $env > $env.new \
    && sed -n 's/^FLEET_KEY=/MOON_FLEET_KEY=/p' /etc/moon-server.env >> $env.new && mv $env.new $env)
fi
mkdir -p /opt/moon-gamed && chmod 755 /opt/moon-gamed
install -m 755 moba-gamed /opt/moon-gamed/moba-gamed.new
mv /opt/moon-gamed/moba-gamed.new /opt/moon-gamed/moba-gamed
install -m 644 gamed.service /etc/systemd/system/moon-gamed.service
systemctl daemon-reload
systemctl enable -q moon-gamed
systemctl restart moon-gamed
sleep 2
systemctl is-active --quiet moon-gamed || { journalctl -u moon-gamed -n 20 --no-pager; exit 1; }
if command -v ufw >/dev/null && ufw status | grep -q "Status: active" && ! ufw status | grep -q 27600/udp; then
  echo "ufw is active; also run: sudo ufw allow 27600/udp"
fi
sed -n 's/.*--code \([A-Z0-9]*\).*/CODE \1/p' $env
