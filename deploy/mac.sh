#!/bin/sh
# Self-contained app: zig-out/月光.app and .zip. Ad-hoc signed, so first launch needs right-click > Open.
# Runs on the macOS version its Homebrew libraries were built for, or newer.
set -eu
prefix=${PREFIX:-/opt/homebrew}
zig build -Doptimize=fast -Dforge=true ${ZIG_FLAGS:-}
app=zig-out/月光.app/Contents
rm -rf zig-out/月光.app zig-out/月光.zip
mkdir -p "$app/MacOS" "$app/Frameworks" "$app/Resources/vulkan/icd.d"
cp zig-out/bin/moba "$app/MacOS/moba"
cp zig-out/sounds.bin "$app/"
mkdir -p "$app/assets"
cp -R assets/vfx "$app/assets/vfx"
if [ -f zig-out/ai/duel.moonai ]; then
  mkdir -p "$app/ai"
  cp zig-out/ai/duel.moonai "$app/ai/duel.moonai"
fi
cp -L "$prefix/lib/libglfw.3.dylib" "$prefix/lib/libvulkan.1.dylib" "$prefix/lib/libMoltenVK.dylib" "$app/Frameworks/"
chmod u+w "$app/Frameworks/"* "$app/MacOS/moba"
sed 's#"library_path": *"[^"]*"#"library_path": "../../../Frameworks/libMoltenVK.dylib"#' "$prefix/etc/vulkan/icd.d/MoltenVK_icd.json" > "$app/Resources/vulkan/icd.d/MoltenVK_icd.json"
for l in libglfw.3 libvulkan.1 libMoltenVK; do install_name_tool -id "@rpath/$l.dylib" "$app/Frameworks/$l.dylib"; done
install_name_tool -change "$prefix/opt/glfw/lib/libglfw.3.dylib" @executable_path/../Frameworks/libglfw.3.dylib \
  -change "$prefix/opt/vulkan-loader/lib/libvulkan.1.dylib" @executable_path/../Frameworks/libvulkan.1.dylib "$app/MacOS/moba"
install_name_tool -delete_rpath "$prefix/lib" "$app/MacOS/moba" 2>/dev/null || true
min=$(otool -l "$app/Frameworks/libglfw.3.dylib" | awk '/minos/ {print $2; exit}')
cat > "$app/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>moba</string>
<key>CFBundleIdentifier</key><string>cn.mutemoon.moba</string>
<key>CFBundleName</key><string>月光</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>0.1.0</string>
<key>LSMinimumSystemVersion</key><string>$min</string>
<key>NSHighResolutionCapable</key><true/>
<key>NSLocalNetworkUsageDescription</key><string>寻找和加入局域网里的房间</string>
</dict></plist>
EOF
codesign -s - -f --deep zig-out/月光.app
ditto -c -k --keepParent zig-out/月光.app zig-out/月光.zip
echo "zig-out/月光.zip needs macOS $min or newer"
