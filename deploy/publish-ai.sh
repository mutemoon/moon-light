#!/bin/sh
set -eu
if [ "$#" -lt 3 ]; then
  echo "usage: deploy/publish-ai.sh <model.pt|file.moonai> <version> <tag> [SSH_HOST]"
  exit 1
fi
src=$1
ver=$2
tag=$3
host=${4:-jd-server}
key=${AI_KEY:-$HOME/.moon-release.key}
cd "$(dirname "$0")/.."

if [ ! -f "$key" ]; then
  echo "missing release private key: $key"
  exit 1
fi

mkdir -p zig-out/ai
out_moonai=zig-out/ai/duel.moonai
case "$src" in
  *.pt)
    PYTHONPATH=python python/.venv/bin/python python/export_weights.py \
      --ckpt "$src" --out "$out_moonai" --version "$ver" --tag "$tag" --fp16
    ;;
  *)
    abs_src=$(cd "$(dirname "$src")" && pwd)/$(basename "$src")
    abs_out=$(pwd)/$out_moonai
    if [ "$abs_src" != "$abs_out" ]; then
      cp "$src" "$out_moonai"
    fi
    ;;
esac

out=zig-out/update-ai
rm -rf "$out"
mkdir -p "$out"
zig build release -- pack-ai "$out_moonai" "$key" "$out"

rsync -a --ignore-existing "$out/f/" "$host:/var/www/moba/update/f/"
scp -q "$out/ai-duel.json" "$host:/var/www/moba/ai-duel.json.new"
scp -q "$out/ai-duel.json.sig" "$host:/var/www/moba/ai-duel.json.sig.new"
ssh "$host" 'set -eu; cd /var/www/moba
  mv ai-duel.json.new update/ai-duel.json
  mv ai-duel.json.sig.new update/ai-duel.json.sig
  chmod -R a+rX update/f update/ai-duel.json update/ai-duel.json.sig'
echo "published ai-duel v$ver ($tag) to $host"
