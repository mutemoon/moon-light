#!/bin/sh
# Control plane on ocd: build here, then migrate and deploy on the server. deploy/control.sh SSH_HOST
# Needs /etc/moon-server.env there (deploy/setup.sh).
set -eu
host=$1
db=9b938612267681d2ee6873dd543ce701
cd "$(dirname "$0")/../web/server"
rm -rf .cloudflare/output
CI=1 npx cf build </dev/null
tar czf - .cloudflare/output cloudflare.config.ts migrations | ssh "$host" 'set -eu
  cd /opt/moon-server && rm -rf .cloudflare migrations && tar xzf - && chown -R root:root . && chmod -R a+rX .'
ssh "$host" "sh -s" <<EOF
set -eu
cd /opt/moon-server
secrets=\$(mktemp)
trap 'rm -f "\$secrets"' EXIT
cp /etc/moon-server.env "\$secrets"
chown ocd04 "\$secrets"
ocd() { sudo -u ocd04 -H env CI=1 /opt/ocd-0.4.0/bin/ocd cf --target clean8790 "\$@" </dev/null; }
ocd d1 migrations apply $db
ocd deploy --prebuilt --secrets-file "\$secrets"
EOF
