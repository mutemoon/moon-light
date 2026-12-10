#!/bin/sh
# Website and web server rules: deploy/site.sh SSH_HOST
set -eu
host=$1
cd "$(dirname "$0")/.."
(cd web/site && SITE_BASE=/light/ npx vite build)
COPYFILE_DISABLE=1 tar czf - -C web/site/dist . | ssh "$host" 'set -eu
  mkdir -p /var/www/moba/update/f /var/www/moba/download /var/www/moba/site.new
  tar xzf - -C /var/www/moba/site.new && chmod -R a+rX /var/www/moba
  rm -rf /var/www/moba/site.old; [ ! -d /var/www/moba/site ] || mv /var/www/moba/site /var/www/moba/site.old
  mv /var/www/moba/site.new /var/www/moba/site'
scp -q deploy/nginx-moba.conf "$host:/etc/nginx/moba.inc.new"
ssh "$host" 'set -eu
  conf=/etc/nginx/conf.d/ip-tls.conf
  cp -p $conf /root/ip-tls.conf.before-moba
  [ ! -f /etc/nginx/moba.inc ] || cp -p /etc/nginx/moba.inc /root/moba.inc.before
  mv /etc/nginx/moba.inc.new /etc/nginx/moba.inc
  grep -q moba.inc $conf || sed -i "0,/client_max_body_size 100m;/s//client_max_body_size 100m;\n    include \/etc\/nginx\/moba.inc;/" $conf
  if nginx -t 2>/tmp/nginx-test; then systemctl reload nginx; echo reloaded; else
    cat /tmp/nginx-test; cp -p /root/ip-tls.conf.before-moba $conf; exit 1; fi'
