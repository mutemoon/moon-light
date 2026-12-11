# 工作流

循环：**看图 → 写一句判断 → 改 → 看同一张图 → check**。一次只改一个变量组；连续三次没改善就换思路并记进 backlog。

## 选图（省 token：只看相关主题）
| 改了 | 看 |
| --- | --- |
| 剪影 | sketch |
| 雕刻/材质 | metrics:K 再 hero:K；场景件看 props |
| 姿势 | anim:K（行：跑/普攻1/普攻2/Q/W/E/R，10 帧，近景实机） |
| 单个技能 | cast:K:Q（15 帧，含特效与目标）——主力迭代图 |
| 受击 | hit:K（行：普攻/暴击/重技能/魔法/真实/小兵/背后；0.02–0.6s） |
| 全部特效 | fx:K（对局镜头；0.08–3.3s） |
| 地图布局 | plan |
| 地面/墙/植被/红方视角 | map；只动路面与河堤看 road |
| HUD/图标 | ui |
| 任何收尾 | smoke，性能相关加 bench |

加视角就改 `look.zig`，不要写一次性脚本。指标只报警，最终以图为准。

## 加英雄
1. **人设**：heroes.md 按磐的格式写全：人设、造型表、技能节拍表。先过用户。
2. **机制**：`HeroKind`+数值（含 windup/recover）→ `kits.zig` → `abilities.resolve` → `ai.combo` → 每机制一条测试。
3. **造型**：`sculpt/sketch_<id>.zig` 三个方案 → 用户选 → `sculpt/<id>.zig` 大块 → 配色过 metrics → 细节；骨位写 `skeleton.pivots`（左右可不同）。
4. **动作**：`clips_<id>.zig` 先摆命中帧与预备帧，看 anim；再补随势/收势。
5. **特效**：`recipes_<id>.zig` 按节拍表写，逐个 `cast:` 迭代；`icons.glsl` 4 技能 + 头像；`hud.kitStrip`。
6. 逐条勾 standard.md。`recipes.event`/`anim.hero` 目前直连磐，第 2 位时改成按 HeroKind 分发。

## 加/改技能
文档 → data/kits + 测试 → 预兆形状（`view.aim`、`recipes_<id>.live`）必须等于判定 → fx 图 → 图标。

## 加道具/场景件
`assets.zig` 枚举 + `props.zig` 部件（cell≈尺寸/40）→ `view.scenery` 摆放（成组构图，不撒点）→ props、map。

## 改地图
改 `src/sim/moon.map` → `zig build plan`（平面图+占比，1s）→ `look -- map` → `sim`。加新地表：`terrain.zig` 加权重场 → `view.groundMask` 通道 → ground.frag 一层。

## 雕刻要点
- 部件 = 距离场函数 + 包围盒 + cell + 骨链；`mirror` 自动左右；`loose` 不参与 AO。
- 坐标：+x 前、+y 上、+z 右；右手在 z=+shoulder_z。
- 薄片厚度 ≥ 2×cell；盒子要留 2 cell 余量；构建打印 `is empty` 说明盒子错。
- 旋转体用 `s.spline` 轮廓 + 噪声；同一手法在一个角色身上不用第二次。

## 平衡
`sim -- 100 60 <hero>` 看胜率与时长（目标 18–26 分钟）。改一个数值跑一次。

## 上下文管理
- 大文件用 grep 定位后读片段；图一次最多两张；`gfx/renderer.zig` 只在动渲染时读：初始化去 device/swapchain/pipelines，布局与拷贝去 sync。
- 发现范围外问题：写进 backlog 一行，不顺手修。
- 用户给的审美反馈：提炼成 art.md 一条规则，不留聊天记录。

## 代码规范
- 源码（`build.zig`、`src`、`studio/src`、`shaders`、`web`）严禁任何注释（`//`、`///`、`//!`、`/* */`），仅 `src/lint.zig` 必需处留裸 `// lint:ok`。
- 工程决策、非显式不变量、坐标约定与平台绕过记入 [decisions.md](decisions.md)。
