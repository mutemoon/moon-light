#!/bin/sh
# The updater against a real HTTP server: full update, resume, tampering, forged list, rollback offer, broken install.
set -eu
cd "$(dirname "$0")/.."
zig build net-tools
R() { zig build release -- "$@"; }
t=$(mktemp -d)
port=${PORT:-8931}
trap 'kill $srv 2>/dev/null || true; rm -rf "$t"' EXIT
key=$(R keygen "$t/key")
wrong=$(R keygen "$t/key2")
mkdir -p "$t/new/Contents/MacOS" "$t/game/Contents/MacOS" "$t/out"
head -c 3000000 /dev/urandom > "$t/new/assets.bin"
cp "$t/new/assets.bin" "$t/new/twin.bin"
echo new-program > "$t/new/Contents/MacOS/moba"
echo same > "$t/new/same.txt"
echo old-program > "$t/game/Contents/MacOS/moba"
echo same > "$t/game/same.txt"
R pack "$t/new" test 7 "$t/key" "$t/out" 2>/dev/null
(cd "$t/out" && exec python3 -m http.server "$port" --bind 127.0.0.1 >/dev/null 2>&1) &
srv=$!
sleep 1
url=http://127.0.0.1:$port
up() { zig-out/bin/moba-net update "$t/game" "$url" "$@" || true; }
want() { case "$1" in *"$2"*) echo "ok   $3";; *) echo "FAIL $3: $1"; exit 1;; esac; }
want "$(up "$wrong" 1 test)" damaged "another key is refused"
want "$(cat "$t/game/Contents/MacOS/moba")" old-program "a refused list changes nothing"
want "$(up "$key" 7 test)" current "same build is current"
want "$(up "$key" 9 test)" current "older lists are never installed"
want "$(up "$key" 1 other)" unreachable "missing list is only unreachable"
sha=$(shasum -a 256 "$t/new/assets.bin" | cut -d' ' -f1)
mv "$t/out/f/$sha.gz" "$t/keep.gz"
head -c 1500000 "$t/keep.gz" > "$t/out/f/$sha.gz"
want "$(up "$key" 1 test)" network "a cut download stops"
want "$(cat "$t/game/Contents/MacOS/moba")" old-program "and changes nothing"
head -c 3000000 /dev/urandom | gzip -nc > "$t/out/f/$sha.gz"
want "$(up "$key" 1 test)" damaged "altered content is refused"
cp "$t/keep.gz" "$t/out/f/$sha.gz"
mkdir -p "$t/game/twin.bin"; echo x > "$t/game/twin.bin/held"; chmod 500 "$t/game/Contents/MacOS"
want "$(up "$key" 1 test)" read_only "an unwritable folder fails"
chmod 700 "$t/game/Contents/MacOS"
want "$(cat "$t/game/Contents/MacOS/moba")" old-program "and is rolled back"
want "$(ls -d "$t/game/twin.bin/held" 2>/dev/null)" held "down to the last file"
rm -rf "$t/game/twin.bin"
want "$(up "$key" 1 test)" ready "the update installs"
cmp "$t/new/assets.bin" "$t/game/assets.bin" && cmp "$t/new/twin.bin" "$t/game/twin.bin" && cmp "$t/new/Contents/MacOS/moba" "$t/game/Contents/MacOS/moba"
test -x "$t/game/Contents/MacOS/moba"
want "$(up "$key" 7 test)" current "the new build is current"
test -z "$(find "$t/game" -name '*.old' -o -name .update)" && echo "ok   nothing left behind"
