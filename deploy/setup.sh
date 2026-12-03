#!/bin/sh
# Once, by the owner, in a terminal: the secrets nobody else should type. deploy/setup.sh SSH_HOST
# - the release signing key, kept on this Mac only (~/.moon-release.key). Back it up: without it no installed game can be updated.
# - the mail password, sent straight to the server's /etc/moba-server.env (root only).
set -eu
host=$1
cd "$(dirname "$0")/.."
key=$HOME/.moon-release.key
if [ ! -f "$key" ]; then
  zig build release -- keygen "$key" > deploy/release.pub
  echo "signing key: $key"
fi
printf 'mail password: '
stty -echo; IFS= read -r password; stty echo; echo
[ -n "$password" ]
printf '%s' "$password" | ssh "$host" 'set -eu; umask 077
  p=$(cat)
  f=/etc/moba-server.env
  k=$(sed -n "s/^FLEET_KEY=//p" $f 2>/dev/null || true)
  [ -n "$k" ] || k=$(od -An -tx1 -N32 /dev/urandom | tr -d " \n")
  printf "FLEET_KEY=%s\nMAIL_PASSWORD=%s\n" "$k" "$p" > $f
  echo "server secrets: $f"'
