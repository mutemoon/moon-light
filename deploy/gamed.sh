#!/bin/sh
# Build the Linux server and install it: deploy/gamed.sh SSH_HOST PUBLIC_IP [WAIT]
# Prints the invite. Open UDP 27600 in the provider's firewall first. Restarting ends running matches.
set -eu
host=$1 ip=$2 wait=${3:-2}
zig build gamed -Dtarget=x86_64-linux-musl --prefix zig-out/linux
scp zig-out/linux/bin/moba-gamed deploy/gamed.service "$host:/tmp/"
code=$(ssh "$host" "sudo sh -s" <<EOF
set -eu
umask 077
if [ ! -f /etc/moon-gamed.env ]; then
  code=\$(head -c 15 /dev/urandom | base32 | tr -d = | head -c 16)
  echo "ARGS=\"--port 27600 --wait $wait --code \$code\"" > /etc/moon-gamed.env
fi
install -D -m 755 /tmp/moba-gamed /opt/moon-gamed/moba-gamed
install -m 644 /tmp/gamed.service /etc/systemd/system/moon-gamed.service
systemctl daemon-reload
systemctl enable -q moon-gamed
systemctl restart moon-gamed
sed -n 's/.*--code \([A-Z0-9]*\).*/\1/p' /etc/moon-gamed.env
EOF
)
echo "moon://$ip:27600/$code"
