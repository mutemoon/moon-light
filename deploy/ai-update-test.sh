#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
zig build net-tools
R() { zig build release -- "$@"; }

t=$(mktemp -d)
port=${PORT:-8932}
trap 'kill $srv 2>/dev/null || true; rm -rf "$t"' EXIT

key=$(R keygen "$t/key")
wrong=$(R keygen "$t/key2")
mkdir -p "$t/cache" "$t/out" "$t/weights"

gen_model() {
  python3 - "$1" "$2" "$3" "$4" <<'PY'
import hashlib, struct, sys
out, ver, tag, seed = sys.argv[1], int(sys.argv[2]), sys.argv[3], int(sys.argv[4])
obs_n, hd, de, combat_in = 1808, 64, 16, 152
si = 112 + 120 + 16 + 16 + combat_in
fi = 128 + 64 + 2 * de
specs = [
    (128 * si, True), (128, False), (128, False), (128, False),
    (48 * 24, True), (48, False), (64 * 96, True), (64, False),
    (de * 48, True), (de, False), (de, False), (de, False),
    (de * 128, True), (de, False), (de * de, True), (de, False), (de * de, True), (de, False),
    (de * 2 * de, True), (de, False), (de, False), (de, False),
    (hd * fi, True), (hd, False), (hd, False), (hd, False),
    (3 * hd * hd, True), (3 * hd, False), (3 * hd * hd, True), (3 * hd, False),
    (12 * hd, True), (12, False), (12 * 32, True),
    (128 * (hd + 32), True), (128, False),
    (16 * 128, True), (16, False), (3 * 128, True), (3, False),
    (de * 128, True), (de, False), (de * de, True), (de, False), (de, False),
]
payload = bytearray()
x = seed * 0x9E3779B97F4A7C15 + 1
for n, mat in specs:
    cnt = n * (2 if mat else 4)
    target = len(payload) + cnt
    while len(payload) < target:
        x = (x * 6364136223846793005 + 1442695040888963407) & 0xFFFFFFFFFFFFFFFF
        payload.extend(struct.pack("<I", (x >> 32) & 0x3FFFFFFF))
    del payload[target:]
ph = hashlib.sha256(payload).digest()[:8]
hdr = struct.pack(
    "<8sIIIIIIIBBH32s8s",
    b"MOONAI01", 1, ver, obs_n, hd, de, 15, 2, 0, 5, combat_in,
    tag.encode("utf-8")[:32].ljust(32, b"\x00"), ph,
)
with open(out, "wb") as f:
    f.write(hdr)
    f.write(payload)
PY
}

gen_model "$t/weights/v1.moonai" 1 "v1-test" 1
gen_model "$t/weights/v2.moonai" 2 "v2-test" 2

(cd "$t/out" && exec python3 -m http.server "$port" --bind 127.0.0.1 >/dev/null 2>&1) &
srv=$!
sleep 1
url=http://127.0.0.1:$port
ai_up() { zig-out/bin/moba-net ai-update "$t/cache" "$url" "$1" "${2:-1808}" || true; }
want() { case "$1" in *"$2"*) echo "ok   $3";; *) echo "FAIL $3: $1"; exit 1;; esac; }

want "$(ai_up "$key")" offline "missing manifest reports offline"

R pack-ai "$t/weights/v1.moonai" "$t/key" "$t/out" >/dev/null
want "$(ai_up "$wrong")" '"state":"failed"' "wrong key is refused"
want "$(ai_up "$key" 1624)" '"state":"incompatible"' "incompatible obs_n is refused"

res=$(ai_up "$key")
want "$res" '"active_version":1' "v1 downloads and activates"
want "$(ai_up "$key")" '"fetched":0' "same v1 is skipped"

sha1=$(shasum -a 256 "$t/weights/v1.moonai" | cut -d' ' -f1)
sha2=$(shasum -a 256 "$t/weights/v2.moonai" | cut -d' ' -f1)

R pack-ai "$t/weights/v2.moonai" "$t/key" "$t/out" >/dev/null
mv "$t/out/f/$sha2.gz" "$t/keep2.gz"
half=$(($(wc -c < "$t/keep2.gz") / 2))
head -c "$half" "$t/keep2.gz" > "$t/out/f/$sha2.gz"
want "$(ai_up "$key")" '"state":"failed"' "truncated gz is rejected"
cmp -s "$t/weights/v1.moonai" "$t/cache/duel.moonai" && echo "ok   failed download keeps v1 intact"

head -c 50000 /dev/urandom | gzip -nc > "$t/out/f/$sha2.gz"
want "$(ai_up "$key")" '"state":"failed"' "tampered gz is rejected"
cmp -s "$t/weights/v1.moonai" "$t/cache/duel.moonai" && echo "ok   tampered gz keeps v1 intact"

cp "$t/keep2.gz" "$t/out/f/$sha2.gz"
res2=$(ai_up "$key")
want "$res2" '"active_version":2' "v2 downloads and upgrades"
want "$res2" '"state":"ready_hot"' "v2 reports ready_hot over v1"
cmp -s "$t/weights/v2.moonai" "$t/cache/duel.moonai" && echo "ok   cache updated to v2"

R pack-ai "$t/weights/v1.moonai" "$t/key" "$t/out" >/dev/null
res_down=$(ai_up "$key")
want "$res_down" '"active_version":2' "downgrade to v1 is refused"
want "$res_down" '"fetched":0' "downgrade fetches zero bytes"
cmp -s "$t/weights/v2.moonai" "$t/cache/duel.moonai" && echo "ok   downgrade attempt keeps v2"
test -z "$(find "$t/cache" -name '*.tmp')" && echo "ok   no .tmp left behind"
