#!/bin/sh
# Self-contained unsigned iOS .ipa for Sideloadly / AltStore: zig-out/moon-light-ios.ipa
# Sculpts meshes on first launch (-Dforge=true) so the IPA stays ~10-15MB.
set -eu
cd "$(dirname "$0")/.."
zig_bin=${ZIG:-zig}
prefix=${PREFIX:-/opt/homebrew}

# 1. Build iOS static library (forged on first launch) and sounds.bin.
"$zig_bin" build -Dtarget=aarch64-ios -Doptimize=fast -Dforge=true ${ZIG_FLAGS:-} -Ddeps-prefix="$prefix"

# 2. Bundle Zig compiler_rt for f128 runtime symbols used by std.fmt/json.
zig_ver=$("$zig_bin" version)
mkdir -p zig-out/lib
if [ ! -s zig-out/lib/libcompiler_rt.a ] || [ "$(cat zig-out/lib/.rt_ver 2>/dev/null || true)" != "$zig_ver" ]; then
  zig_lib=$("$zig_bin" env | sed -n 's/.*\.lib_dir = "\([^"]*\)".*/\1/p')
  "$zig_bin" build-lib -target aarch64-ios -O ReleaseFast -femit-bin=zig-out/lib/libcompiler_rt.a "$zig_lib/compiler_rt.zig"
  printf '%s' "$zig_ver" > zig-out/lib/.rt_ver
fi

# 3. Fetch MoltenVK.xcframework if missing.
if [ ! -d ios/Frameworks/MoltenVK.xcframework ]; then
  mkdir -p /tmp/mvk-dl ios/Frameworks
  curl -fsSL https://github.com/KhronosGroup/MoltenVK/releases/download/v1.4.2/MoltenVK-ios.tar -o /tmp/mvk-dl/MoltenVK-ios.tar
  tar -xf /tmp/mvk-dl/MoltenVK-ios.tar -C /tmp/mvk-dl MoltenVK/MoltenVK/static/MoltenVK.xcframework
  mv /tmp/mvk-dl/MoltenVK/MoltenVK/static/MoltenVK.xcframework ios/Frameworks/
  rm -rf /tmp/mvk-dl
fi

# 4. Generate Xcode project and build unsigned Release device app.
(
  cd ios
  xcodegen generate
  xcodebuild -project MoonLight.xcodeproj -scheme MoonLight -sdk iphoneos -configuration Release \
    -derivedDataPath build CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" \
    'OTHER_LDFLAGS=$(inherited) -lcompiler_rt' build
)

# 5. Package MoonLight.app + sounds.bin into Payload -> moon-light-ios.ipa.
rm -rf zig-out/Payload zig-out/moon-light-ios.ipa
mkdir -p zig-out/Payload
cp -R ios/build/Build/Products/Release-iphoneos/MoonLight.app zig-out/Payload/MoonLight.app
cp zig-out/sounds.bin zig-out/Payload/MoonLight.app/
mkdir -p zig-out/Payload/MoonLight.app/assets
cp -R assets/vfx zig-out/Payload/MoonLight.app/assets/vfx
if [ -f zig-out/ai/duel.moonai ]; then
  mkdir -p zig-out/Payload/MoonLight.app/ai
  cp zig-out/ai/duel.moonai zig-out/Payload/MoonLight.app/ai/duel.moonai
fi
(cd zig-out && zip -q -r moon-light-ios.ipa Payload)
rm -rf zig-out/Payload
echo "zig-out/moon-light-ios.ipa"
