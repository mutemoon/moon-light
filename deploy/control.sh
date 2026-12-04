#!/bin/sh
# Control plane on Node + SQLite + systemd: build here, then sync and restart on the server. deploy/control.sh SSH_HOST
# Needs /etc/moba-server.env there (deploy/setup.sh).
set -eu
host=$1
cd "$(dirname "$0")/../web/server"
pnpm run build
COPYFILE_DISABLE=1 tar czf - dist/server.mjs dist/argon2.wasm migrations | ssh "$host" 'set -eu
  mkdir -p /opt/moba-server/dist /opt/moba-server/migrations /var/lib/moba-server
  cd /opt/moba-server
  rm -rf dist/server.mjs dist/argon2.wasm migrations
  tar xzf -
  chown -R root:root dist migrations
  chmod -R a+rX dist migrations
  systemctl restart moba-server
  for i in 1 2 3 4 5 6 7 8 9 10; do
    if curl -fsS --max-time 2 http://127.0.0.1:8786/health >/dev/null; then
      exit 0
    fi
    sleep 1
  done
  exit 1'
