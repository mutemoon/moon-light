#!/bin/sh
# Build, sign and publish both clients from a clean main: deploy/release.sh SSH_HOST
# Installed games pick it up by themselves and must install it. Publish before restarting the game server.
set -eu
host=$1
cd "$(dirname "$0")/.."
[ -z "$(git status --porcelain)" ] || { echo "commit first"; exit 1; }
build=$(git rev-list --count HEAD)
key=$HOME/.moon-release.key
base=https://117.72.214.5/light
export ZIG_FLAGS="-Dcontrol=$base -Dupdate-url=$base/update -Dupdate-key=$(tr -d '\n' < deploy/release.pub) -Dbuild=$build"
deploy/mac.sh
deploy/win.sh
deploy/ios.sh
out=zig-out/update
mkdir -p $out
zig build release -- pack zig-out/月光.app macos-aarch64 "$build" "$key" $out
zig build release -- pack zig-out/moon-light windows-x86_64 "$build" "$key" $out
# Contents first, lists last, so that nobody sees a list whose files are missing.
rsync -a --ignore-existing $out/f/ "$host:/var/www/moba/update/f/"
rsync -a zig-out/月光.zip "$host:/var/www/moba/download/moon-light-mac.zip.new"
rsync -a zig-out/moon-light-windows.zip "$host:/var/www/moba/download/moon-light-windows.zip.new"
rsync -a zig-out/moon-light-ios.ipa "$host:/var/www/moba/download/moon-light-ios.ipa.new"
scp -q $out/macos-aarch64.json $out/macos-aarch64.json.sig $out/windows-x86_64.json $out/windows-x86_64.json.sig "$host:/var/www/moba/"
ssh "$host" 'set -eu; cd /var/www/moba
  mv download/moon-light-mac.zip.new download/moon-light-mac.zip; mv download/moon-light-windows.zip.new download/moon-light-windows.zip; mv download/moon-light-ios.ipa.new download/moon-light-ios.ipa
  mv macos-aarch64.json macos-aarch64.json.sig windows-x86_64.json windows-x86_64.json.sig update/
  chmod -R a+rX .'
echo "published build $build"
