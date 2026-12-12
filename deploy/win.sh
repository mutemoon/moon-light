#!/bin/sh
# Windows package: zig-out/moon-light-windows.zip (x86_64, Windows 10 or newer). Cross-compiles from macOS or Linux; needs glslc and Vulkan headers under $PREFIX.
set -eu
prefix=${PREFIX:-/opt/homebrew}
zig build -Dtarget=x86_64-windows -Doptimize=fast -Dforge=true ${ZIG_FLAGS:-} -Ddeps-prefix="$prefix" --prefix zig-out/win
out=zig-out/moon-light
rm -rf "$out" zig-out/moon-light-windows.zip
mkdir -p "$out"
cp zig-out/win/bin/moba.exe zig-out/win/sounds.bin "$out/"
mkdir -p "$out/assets"
cp -R assets/vfx "$out/assets/vfx"
if [ -f zig-out/ai/duel.moonai ]; then
  mkdir -p "$out/ai"
  cp zig-out/ai/duel.moonai "$out/ai/duel.moonai"
fi
# A byte-order mark, so that Notepad reads it as UTF-8.
printf '\357\273\277' > "$out/readme.txt"
cat deploy/win-readme.txt >> "$out/readme.txt"
(cd zig-out && zip -q -r moon-light-windows.zip moon-light)
echo "zig-out/moon-light-windows.zip"
