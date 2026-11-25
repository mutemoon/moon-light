#!/bin/sh
# Build the Linux server and install it: deploy/gamed.sh USER@HOST [PUBLIC_IP] [WAIT]
# Asks for the SSH password once. Prints the invite. Restarting ends running matches.
# The provider's firewall must let UDP 27600 in.
set -eu
host=$1 ip=${2:-${1#*@}} wait=${3:-2}
cd "$(dirname "$0")/.."
zig build gamed -Dtarget=x86_64-linux-musl --prefix zig-out/linux
dir=$(mktemp -d)
ctl="$dir/s"
trap 'ssh -o ControlPath="$ctl" -O exit "$host" 2>/dev/null || true; rm -rf "$dir"' EXIT
opts="-o ControlMaster=auto -o ControlPersist=60 -o ControlPath=$ctl"
ssh $opts "$host" 'test "$(uname -m)" = x86_64 && mkdir -p ~/.moon-gamed'
scp -q $opts zig-out/linux/bin/moba-gamed deploy/gamed.service deploy/install.sh "$host:.moon-gamed/"
# tee keeps a sudo prompt visible while the output is captured.
out=$(ssh -t $opts "$host" "sudo sh ~/.moon-gamed/install.sh $wait" | tee /dev/stderr | tr -d '\r')
echo "moon://$ip:27600/$(echo "$out" | sed -n 's/^CODE //p')"
