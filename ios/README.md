# 月光 iOS 宿主工程

## 环境要求（macOS）
- Xcode 15+（含 iOS SDK）
- Zig 0.17.1
- `vulkan-headers` + `shaderc` (`glslc`)，或 Vulkan SDK
- [XcodeGen](https://github.com/yonaskolb/XcodeGen)（`brew install xcodegen`）
- `MoltenVK.xcframework`（从 Vulkan SDK 或 MoltenVK Release 获取，放入 `ios/Frameworks/MoltenVK.xcframework`）

## 构建步骤

```bash
# 1. 在仓库根目录构建资源 (assets.bin / terrain.bin / sounds.bin)
zig build

# 2. 编译 iOS 静态库 (真机: aarch64-ios，模拟器: aarch64-ios-simulator)
zig build client -Dtarget=aarch64-ios -Doptimize=ReleaseFast
# 或模拟器:
# zig build client -Dtarget=aarch64-ios-simulator -Doptimize=ReleaseFast

# 3. 生成 Xcode 工程并打开
cd ios
xcodegen generate
open MoonLight.xcodeproj
```

## 性能优化说明
- 默认启用 `Profile.mobile_smooth`（[profile.zig](../src/gfx/profile.zig)）：
  - 主场景 0.72x 分辨率缩放（短边上限 900px），UI 与字体保持原生 Retina 分辨率
  - 1x MSAA + `TRANSIENT_ATTACHMENT`（适配 Apple GPU TBDR Tile 内存）
  - 1024 阴影图、3 级 Bloom、开启封闭网格背面剔除（`VK_CULL_MODE_BACK_BIT`）
  - 响应 `ProcessInfo.thermalState`，高热时自动下调渲染分辨率与帧率（60 -> 30fps）
