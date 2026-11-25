#!/bin/sh
# Website and web server rules: deploy/site.sh SSH_HOST
set -eu
host=$1
cd "$(dirname "$0")/.."
(cd web/site && SITE_BASE=/moon/ npx vite build)
tar czf - -C web/site/dist . | ssh "$host" 'set -eu
  mkdir -p /var/www/moon/update/f /var/www/moon/download /var/www/moon/site.new
  tar xzf - -C /var/www/moon/site.new && chmod -R a+rX /var/www/moon
  rm -rf /var/www/moon/site.old; [ ! -d /var/www/moon/site ] || mv /var/www/moon/site /var/www/moon/site.old
  mv /var/www/moon/site.new /var/www/moon/site'
scp -q deploy/nginx-moon.conf "$host:/etc/nginx/moon-game.inc.new"
ssh "$host" 'set -eu
  conf=/etc/nginx/conf.d/ip-tls.conf
  cp -p $conf /root/ip-tls.conf.before-moon
  [ ! -f /etc/nginx/moon-game.inc ] || cp -p /etc/nginx/moon-game.inc /root/moon-game.inc.before
  mv /etc/nginx/moon-game.inc.new /etc/nginx/moon-game.inc
  grep -q moon-game.inc $conf || sed -i "0,/client_max_body_size 100m;/s//client_max_body_size 100m;\n    include \/etc\/nginx\/moon-game.inc;/" $conf
  if nginx -t 2>/tmp/nginx-test; then systemctl reload nginx; echo reloaded; else
    cat /tmp/nginx-test; cp -p /root/ip-tls.conf.before-moon $conf; exit 1; fi'
