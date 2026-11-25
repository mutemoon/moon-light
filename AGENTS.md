# 月境 — 自研 MOBA（Zig 0.17 + ECS + Vulkan，无引擎、无外部资产）

一切画面由代码生成：SDF 雕刻 → 烘焙网格 → 单一管线渲染。卖点是**高度统一的原创世界**，不是功能堆叠。

## 开场（每个 session）
1. 读本文件 + `docs/backlog.md` 的「进行中 / 下一步」。**只做一条**。
2. 按该条的「读」列表读文件，别通读仓库。
3. 动手前先 `zig build look -- <主题>` 看现状。

## 命令
```
zig build run -Doptimize=fast        # 玩；加 -- --train 直接进训练场
zig build check                      # 编译+测试+lint，收工必过
zig build look -- <主题>             # 出图 zig-out/look/<主题>.png 并打印指标
   主题: smoke map props ui train bench hero:K anim:K fx:K cast:K:A|Q|W|E|R metrics:K   K=warden
zig build sketch                     # 剪影方案 → zig-out/look/sketch.png
zig build sim -- 40 60 warden        # 无头对局：平衡与崩溃
```
构建约：改代码 4s，改 shader 4s，改雕刻 12s。

## 铁律
1. 颜色/材质/光照只写在 `src/style.zig`（自动生成 GLSL）。lint 会拦。
2. 所有网格走 `src/sculpt` + `assets.zig`；所有不透明表面走 `shaders/lit.glsl`。不加第二条管线。
3. 特效只用 `vfx.zig` 的词汇，通用写 `recipes.zig`，英雄写 `recipes_<id>.zig`；动作写 `clips_<id>.zig`；图标只画在 `icons.glsl`。
4. 模拟层 `src/sim` 不 import 表现层，保持确定性；机制写在 `kits.zig`，数值写在 `data.zig`。
5. 美术规则以 `docs/art.md` 为准，英雄以 `docs/heroes.md` 为准：**先改文档再改代码**。
6. 不平均（art.md 第一原则）：你习惯循环/镜像/复用，造型里这是错误。
7. 原创：不复刻任何现有游戏的角色、技能组合、名字、地图。
8. 只打磨磐；`docs/standard.md` 全勾之前不开新英雄。
9. 没看过图不算完成；指标超出 art.md 区间要修或说明。

## 收工
`zig build check` 过 → 看 `smoke` + 受影响主题 → 更新 `docs/backlog.md`（划掉、补新发现）→ 一句话结论。

## 文档
| 文件 | 何时读 |
| --- | --- |
| docs/backlog.md | 总是（头部） |
| docs/workflow.md | 加英雄/技能/道具/小兵的步骤；验证方法 |
| docs/art.md | 动任何画面 |
| docs/heroes.md | 动英雄或玩法（只读对应一节） |
| docs/standard.md | 英雄验收条目与审阅流程 |
| docs/arch.md | 动渲染/ECS/构建 |

文档写法：祈使句、表格、不写历史和理由散文。行数预算由 lint 强制，超了就删旧的。
