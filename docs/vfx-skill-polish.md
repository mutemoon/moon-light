# 技能特效对齐与规模化打磨规范

按参考视频（`docs/heros/<hero>/<S>.webm`）四拍闭环对齐模拟判定与 `.zon` 表现。**全程使用原生视频理解（`read_file` 直读视频），禁止用 `ffmpeg` 抽静态帧或拼图接触表（`tile=`）理解或复核视频。**

## 1. 四步打磨闭环（双段原生视频法）

| 步骤 | 动作 | 命令 / 产物 |
| --- | --- | --- |
| **1. 原速 + 慢放直读参考视频** | ① 用 `read_file` **直接看** `docs/heros/<hero>/<S>.webm`（1x 原速画面 + 原生音频 + 逐秒时间戳），定位起手/预警/爆发窗口 `[ss, to]`；<br>② 将 `[ss, to]`（1.5–2.5s）转成 6–8× 慢放 MP4，再用 `read_file` **直读慢放视频** 看清 0.2–0.4s 瞬发爆发与衰减细节 | `ffmpeg -y -loglevel error -ss <ss> -to <to> -i docs/heros/<hero>/<S>.webm -an -vf "setpts=8*PTS" -c:v libx264 -pix_fmt yuv420p -crf 20 ref_<S>_slow.mp4` |
| **2. 对齐模拟层** | 修改 `src/sim/heroes/<hero>.zig`：补齐前摇/锁定延迟，使用 `g.fx(.telegraph_rect/.telegraph_ring/.telegraph_cone)` 画预警，在真实命中帧 `g.emit(.area ...)`，删去与 `.beam_fx` 重复的旧平贴 `g.fx(.beam)`，更新单测 | `src/sim/heroes/<hero>.zig` |
| **3. 编写 `.zon` 配方** | 修改 `assets/vfx/<hero>.zon`：严守色板槽位（`.a`/`.b`/`.c`/`.d`）；`windup = 0` 蓄力技留空 `.release = .{}`；激光类用 `.beam_fx`；`.on_hit` 只做受击体表爆闪，不叠多余地面圆环 | `assets/vfx/<hero>.zon` |
| **4. 导出与慢放视频对照** | 导出常规 `60fps` MP4 及同窗口 `6–8×` 慢放 MP4（`--slow=8 --ss=... --to=...`），用 `read_file` **原生直读** 我方常规与慢放 MP4，逐拍对照参考视频时间点、颜色、尺度与命中 | `zig build look-vfx -- <hero>:<S> mp4 --slow=8 --ss=<ss> --to=<to> --out=our_<S>_slow.mp4` |

## 2. 技能原型速查表

| 技能原型 | 模拟层 (`src/sim/heroes/<id>.zig`) | `.zon` (`assets/vfx/<id>.zon`) |
| --- | --- | --- |
| **蓄力/延迟直线光束**（如 Xerath Q、Lux R、Senna R） | 蓄力或锁定阶段发 `g.fx(.telegraph_rect, .{ .dur = delay, .radius = range, .width = half_w, .dir = ang, .to = end, .team = team, .color = col })`；真实引爆帧调 `rectHit` + `g.emit(.area ...)`；移除旧 `g.fx(.beam)` | `.cast` 起手微闪；`windup = 0` 时 `.release = .{}`；`.area` 用 `.beam_fx`（`.h_mul = 1.0`, `.count = 0..6`, 可配 `.ground_strip`/`.no_white_core`/`.dark_core`；`bolt_zig` 支持 `.tile_x = true`）+ 炮口 `.ring_band`/`.halo`/`.flash`；`.on_hit` 用 `.pt = .chest` 电/光星芒 |
| **延迟落点圆阵 / 天降雷柱**（如 Xerath W、Brand W、Veigar W、Blitzcrank R） | 施放时发 `g.fx(.telegraph_ring, .{ .dur = delay, .radius = outer_r, .inner = inner_r, .team = team, .color = col })`；延迟结束发 `g.emit(.area ...)`；高空天雷劈落用 `g.fx(.sky_bolt)` | `.cast` 施法手部微光；`.area` 用 `.shell(.pillar)`/`stamp`/`shock`/`emit` 表现中心与外圈差异；`.on_hit` 仅体表受击 |
| **多形态 / 强化 / 召唤物 / 恐惧表现**（如 Karma R+Q、Malzahar W、Akshan P/W、Fiddlesticks Q/W/R） | 弹道与 `.area` 可传 `.vfx_variant` / `.variant = 1, 2...`；强化普攻 `BasicAttackMod` 可设 `instant`/`vfx_slot`/`vfx_variant`/`extra_visual_shots`；召唤物 `.pet` 走 `.tag` | `BeatDef` 用 `.when_variant`/`dark_core`/`hold_strip_a`/`return_only_wake`/`inward`/`swirl_tan`、`proj_variants` 独立路由；`PalColor` 含 `.violet`/`.magenta`；`TetherVfx`/`FieldVfx`/`HitVfx` 支持 `.k`；`HeroVfx.summons` 配 `.body`（可为 `null`）/ `.up` / `.spin_mesh`；`OrbitItem` 支持 `.shell_r`/`.dyn_u_idx`/`.dyn_u_val`/`.dark_core`；`FieldVfx` 支持 `.ground_a`/`.ground_add`/`.emit_add`/`.orbit_flat`/`.center_up`/`.center_orbit_r`/`.center_dark_core`；`LiveRule` 支持 `.on_buffed_allies`/`.stack_orbit` 等 |
| **蓄力扇形冲击**（如 Sion Q） | 蓄力期间发 `g.fx(.telegraph_cone/.telegraph_rect)`（`.dur` 对齐蓄力或锁定窗）；释放帧 `g.emit(.area ...)` | `.cast` 蓄力气旋/火花；`.area` 扇形重击 `.arc` + `.fissure` + `.tiles`/`.shards` + `.shake`；重击区追加闪光 |
| **直线 / 回旋 / 环绕 / 钩锁弹道**（如 Ahri Q/W/E、Jinx W/R、Thresh Q、Nautilus Q、Akshan Q） | 有前摇预警发短时 `telegraph_rect`；`spawnLinear`/回旋/环绕绑定 `.ability = a`；撞击按需补 `.area`；重装冲刺可设顶层 `.dash_afterimage = false` 关闭透明残影 | `.cast` 蓄势；`.proj` 配 `.shell_kind`（含 `.flat_quad`）+ `.tex`/`.mask` + `.add`/`.fixed_rot` + `.anchor`/`.crow_silhouette` + `.tether_to_src`（配独立 `.tether_tex`/`.tether_mask`/`.tether_r`/`.tether_src_pt`/`.tether_dark`）；`.on_hit` 配专属爆裂与火花 |
| **多段重施 / 炮台大招**（如 Xerath R、Ahri R、Jinx Q） | 每发/每段各自发落点 `telegraph_ring` 并延迟触发 `.area`（或 `proj`）；避免一次按下全发完 | `.cast` 升华/启阵环；`.proj` 高空坠落光束；`.area` 冲击坑纹+天降光柱+烟尘；配合 `--recast=t1,t2,...` 验证多发 |
| **墙体 / 链条 / 持久场域**（如 Brand E、Lux E、Thresh W/R、Swain R） | 场域走 `field.Pool` 并填 `.slot = <0..3>`；直线墙可用 `spawnTerrainWallSegment`；火药桶可用 `detonateBarrelEx` 支持链式延迟与 `.area`；内部物理链设 `.no_vfx = true`；汲取/锁链设 `.resolve_pull = false`；抓墙静态锚点设 `.static_target = true`；清理用 `g.fields.clearSlot(g, e, slot)` | `.tether = .{ ... }` 独立 3D 链条槽；`.field` 支持 `.shell_kind = null`/`.wall`/`.spire`（尖锥 `spire_count`）、`ring_col`/`ground_col`/`emit_col`/`prop_tint_*` 独立配色、`prop_kind`/`center_prop`/`grid_prop`（3D 雕像 `PropKind` 含 `banner`/`barrel`/`turret`/`apex_turret`）+ `rise_dur`/`sink_dur`/`respect_radius`、`.charge_dial`/`.center_after_charge`、`.portal_endpoints`/`.entry_ground_tex`/`.tunnel_beam`、`.perimeter_rect`、`.hp_tick_ring`、`.chain_radius_mul`/`.chain_trail_tex` |
| **持续形态 / 护盾 / 蓄力饰品 / 分身**（如 Karma E、Leona Q、Swain R、Pyke W/E、Akshan W/R） | 隐身设 `.stealth` / `unit.stealth` 自动半透；击飞 `.knockup` 自动 3D 抛物线浮空；`stasis` 自动金色雕塑定格与碎裂；`DashOpts` 支持 `arc_h`/`hide_body`/`surf_y`；召唤物 `.attack_vfx_slot`/`attack_explode` 支持自定义弹道；恐惧/沉默/魅惑/嘲讽自动头顶图标 | 顶层 `.live_vfx = .{ ... }` 支持 `when_buff`/`when_dashing`/`freeze_pose`/`stone_tint`/`hide_body`/`surf_y`/`surf_prop`、`on_shielded_allies`、`dyn_u_idx`/`dyn_u_val`、`count_from_dyn_u`、`when_channel`、`target_reticle`、`body_glow`；`HeroVfx.summons` 与 `.proj` 支持 `.prop_asset`/`.pitch_to_vel`（`.pet` 支持 `.apex_turret`） |
| **弧线投掷 / 天降轰炸 / 渐进裂地**（如 Thresh W、Nautilus E/R、Fiddlesticks E、Rumble R） | 弧线弹道设 `arc_h` + `no_collide = true`；弧形月牙预警用 `.telegraph_crescent`；高空导弹轰炸用 `g.fx(.sky_drop)` | `.proj` 支持 `follow_arc`、`target_tex`、`step_dist`/`step_tex`/`step_shell` 与 `trail_strip = false`；`.shell`/`.stamp` 支持 `.radial = true` + `.ring_r`；`.on_hit` 支持 `when_target_buff`；跨色板可用 `pal`/`pal2` 覆盖 |

## 3. `look-vfx` 参数化 CLI 规范

所有场景调度均通过 `zig build look-vfx` 命令行参数完成，**禁止修改 `src/vfx_look_main.zig`**：

```sh
zig build look-vfx -- <hero>:<A|Q|W|E|R|hit> mp4 \
  [--dur=2.4] [--zoom=12.5] [--cam=3.5,0] \
  [--target=4.5,0;7.2,0] [--aim=8.0,0] \
  [--recast=0.8,1.3,1.8] [--slow=8] [--ss=1.2] [--to=2.6] \
  [--out=zig-out/look/vfx_hero_Q.mp4]
```

| 参数 | 含义（坐标均以玩家出生点 `u(arena, 39)` 为原点，单位：米） |
| --- | --- |
| `--dur=<f32>` | 总模拟录制时长（秒，60Hz） |
| `--zoom=<f32>` | 相机距离（默认 Q/W/E `10.5`，R `14`，超远光束建议 `13.5–16.0`） |
| `--cam=<dx>[,<dy>]` | 相机注视点相对玩家偏移（米） |
| `--target=<dx0>,<dy0>[;<dx1>,<dy1>]` | 摆放敌方 1 号/2 号木桩位置 |
| `--aim=<dx>,<dy>` | 施法与 `--recast` 瞄准偏移（默认取 1 号目标或 `5,0`） |
| `--recast=<t1>[,<t2>...]` | 最多 8 个二次/多次重施时间点（秒） |
| `--slow=<f32>` | 慢放倍率（默认 `1`，如 `--slow=8` 以 `7.5fps` 封装 MP4，供 `read_file` 原生逐帧细看） |
| `--ss=<f32>` / `--to=<f32>` | 仅截取 `[ss, to]` 窗口（模拟秒）写入输出视频，配合 `--slow` 控制慢放片段长度 |
| `--attack=<f32>` | 在指定秒数自动触发对敌方 1 号木桩的普攻（用于强化普攻 Buff 类 Q/E 展示） |
| `--ally=<dx>,<dy>` | 摆放友方 2 号英雄（偏移米），用于友方目标护盾/灯笼联动验证 |
| `--combo=<Q\|W\|E\|R>@<f32>[,...]` | 最多 8 个跨槽位连招施放时间点（如 `karma:R` 用 `--combo=Q@0.8` 展示 R→Q 梵咒灵焰） |
| `--out=<path>` | 自定义输出文件路径 |

## 4. 铁律与常见坑

1. **禁止抽帧拼图**：理解原视频与复核我方效果一律使用 `read_file` 原生读取视频（原速 + 关键窗慢放 MP4），严禁用 `ffmpeg` 抽静态图或 `tile=` 拼图接触表。
2. **色板铁律**：禁止在任何 `.zig` 文件写裸 RGB 浮点字面量；`src/` 只允许用 `style.*`，`.zon` 默认用 `.a`/`.b`/`.c`/`.d`/`.t`（仅多色系英雄技能局部允许 `.pal`/`.pal2` 引用预设 `PalColor` 枚举）。
3. **`windup = 0` 陷阱**：`abilities.zig` 在 `windup <= 0` 时会在按下首帧同时发出 `.cast` 与 `.release`；两段式/蓄力技必须保持 `.release = .{}`，把真正释放放在 `.area`（或 `kit` 事件）。
4. **贴图自洽**：`.zon` 中所有 `tex`/`mask`/`emit_tex` 必须声明在同文件的 `.textures` 中；严禁复制整套 `.textures` 参数导致 `check-vfx` 纹样指纹碰撞。
5. **`.on_hit` 锚点**：技能命中已由 `recipes_hit.zig` 按 `d.style` 匹配对应槽位并锚定在受击者 `d.dst`；`.on_hit` 尽量使用 `.pt = .chest` 爆闪与火花，不在每个技能上滥铺大圆地印。
6. **共享状态与线协议**：`comp.Hero.kit.dyn` 仅限 POD 字段；严禁修改 `src/net/`、`src/view.zig`、`src/vfx_zon_*.zig`。

## 5. 批量并行子 Agent 契约

1. **严格文件隔离**：每个英雄 Agent 只允许读写自己的 `src/sim/heroes/<hero>.zig`、`assets/vfx/<hero>.zon`、参考视频 `docs/heros/<hero>/*.webm` 与自身 `scratch/polish/<hero>/`。**严禁改动任何共享源码与 `docs/symbols.md`**。
2. **严禁并发构建**：并行 `Agent` 阶段**禁止执行 `zig build`**（避免 `.zig-cache` 锁冲突）；由编排脚本在同步阶段统一串行执行 `zig build symbols && zig build check-ui && zig build test -Doptimize=fast` 与批量 `zig build look-vfx`。
3. **两阶段原生视频闭环**：Phase 1（并行直读原速 + 慢放 `.webm` 并改写 `.zig`/`.zon`）→ Phase 2（编排脚本集中编译、单测、导出常规 `60fps` MP4 与关键窗 `8×` 慢放 MP4）→ Phase 3（并行原生直读常规与慢放 MP4 对照参考视频微调）→ Phase 4（编排脚本复测与重导）。
4. **结构化交付**：Phase 1 每个 Agent 须返回 JSON：`hero`、`skills`（每项含 `skill`、`args`、`fire_ss`、`fire_to`、`changes`）、`framework_gaps`、`notes`；Phase 3 返回 `needs_rerender`、`rerender_skills`、`framework_gaps`、`issues_fixed`、`verdict`。

## 6. 零妥协框架缺口上报协议（Framework Gap Reporting）

子 Agent **严禁**为了迁就现有框架限制而简化、省略、替换或伪造与原视频不符的效果。遇到单英雄文件无法实现或效果明显降级的情况，必须在 JSON 的 `framework_gaps` 中上报结构化缺口并停止妥协：

| 字段 | 要求 |
| --- | --- |
| `skill` | 受影响的技能槽位（`"Q"`/`"W"`/`"E"`/`"R"`/`"P"`） |
| `missing_capability` | 缺少的引擎/渲染/模拟原语（如：动态多点折线、自定义贴图材质变色、分身残影着色、全局屏幕滤镜、特定 3D 几何体等） |
| `reference_behavior` | 原视频中该效果的精确视觉与时机表现 |
| `proposed_primitive` | 建议在共享框架层补充的通用原语接口 |
| `blocking` | `true` = 现有原语无法忠实实现，必须由协调者重构框架后再做；`false` = 已可用现有原语实现但有进阶优化空间 |

凡任意子 Agent 返回 `blocking: true`，编排器立即在 Gap Gate 停下并汇总给规划模型重构共享框架，完成后再恢复对应英雄继续打磨。
