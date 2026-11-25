#!/bin/sh
# Rebuild clips/*.wav from the original CC0 packs (macOS: afconvert). Only needed when cues.zig names a new clip.
# Prefix says which pack a clip came from; the rest is its name inside the pack.
set -eu
cd "$(dirname "$0")"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
base=https://opengameart.org/sites/default/files
pack() { # prefix zip sha256 (an empty prefix keeps the pack's own)
  mkdir "$tmp/$2"
  curl -fsSL -m 300 "$base/$2.zip" -o "$tmp/$2.zip"
  echo "$3  $tmp/$2.zip" | shasum -a 256 -c - >/dev/null || { echo "$2: checksum differs" >&2; exit 1; }
  unzip -oqj "$tmp/$2.zip" '*.ogg' -d "$tmp/$2"
  for f in "$tmp/$2"/*.ogg; do mv "$f" "$tmp/$1$(basename "$f")"; done
}
pack p1_ 100-CC0-SFX_0 a5c135878c132f1c59cca54e60061c296cd0ac27ad031ca2c41b8cd5cab3c706
pack '' sfx_100_v2 0fc61b4494e2e893c0c015ced4877b3f689c7d84a48cb61daecd7ddb52db797b
pack rpg_ 80-CC0-RPG-SFX_0 1c2f06ff4e8563b5b8b745b23cf213c1474142a69bb82bd8f5e10d9b3f7a7bbd
pack mw_ 100-CC0-wood-metal-SFX be6eba63b03409ac0c77787a956b1503a7c186403d04aef9725c52644a4b7878
pack '' sfx_breaking_and_falling e6ee04d91c5f4d30cfda1260d2c9d1faf96fda36319287215fbd07bcb1a80451
pack loop_ sfx_loops 9c013474c7e56192a0d1b2840535a1e1d8b93166948d4a9f7136bb6c3d5421cd
rm -f ./*.wav
grep -oE '"(p1|rpg|mw|loop|sfx100v2|bfh1)_[a-z0-9_]+"' ../cues.zig | tr -d '"' | sort -u | while read -r n; do
  [ -f "$tmp/$n.ogg" ] || { echo "no such clip: $n" >&2; exit 1; }
  afconvert -f WAVE -d LEI16@44100 -c 1 "$tmp/$n.ogg" "$n.wav"
done
echo "$(ls ./*.wav | wc -l | tr -d ' ') clips"
