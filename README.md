# 月境 — Zig + ECS + Vulkan 的 5v5 MOBA

原创英雄、地图、装备与数值；所有模型和贴图程序化生成，无外部资源。

## 依赖（macOS / Homebrew）

```sh
brew install zig molten-vk vulkan-loader vulkan-validationlayers glfw shaderc
```

Zig 0.17.1。依赖装在别处时用 `-Ddeps-prefix=/path`。

## 玩

```sh
zig build run -Doptimize=fast
```

训练场：选人界面右上角「训练场」或按 T；直接进入用 `zig build run -Doptimize=fast -- --train`。
场内：Z 无冷却 / X 木桩还手 / C 裂痕拉满 / V 重置，左上面板也可点。

参数：`--train --hero warden --seed N --autoplay --skip 秒 --level N --validate --script '...'`
（`--validate` 需设 `VK_LAYER_PATH=/opt/homebrew/opt/vulkan-validationlayers/share/vulkan/explicit_layer.d`）

## 操作

| 输入 | 作用 |
| --- | --- |
| 右键 | 移动 / 攻击 |
| A + 左键 | 攻击移动 |
| S | 停止 |
| Q W E R | 按下施放（朝向光标）；Ctrl + 键升级 |
| Ctrl/Cmd + QWER，或点 `+` | 加点 |
| D / B | 相移 / 回城 |
| P | 商店（泉水内或死亡时可买，右键物品栏出售） |
| 1–6 | 使用物品 |
| Y / 空格 | 切换镜头锁定 / 按住回到英雄 |
| 滚轮 / 小地图 | 缩放 / 左键看、右键走 |
| Tab | 计分板 |
| M | 音量 100 / 55 / 25 / 静音 |

## 开发

从 [AGENTS.md](AGENTS.md) 开始。
