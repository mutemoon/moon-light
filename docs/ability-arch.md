# 技能与机制底层架构（Ability Architecture）

所有模拟状态必须为定容 POD（零堆分配、30Hz 确定性、可整局快照 `Game.save/load` 与 `hash.zig` 摘要）。`src/sim` 禁止引入表现层。

## 模块职责总览

| 模块 | 核心类型 / 接口 | 职责 |
| --- | --- | --- |
| `src/sim/effect.zig` | `RecastWindow`, `StackCounter`, `ChargeBank`, 空间查询, 统一写状态原语 | 重施窗口、叠层/充能计数、确定性几何查询、统一治疗/护盾/位移/控场与 CC 判定 |
| `src/sim/field.zig` | `field.Pool` (`max_fields = 48`), `Field`, `FieldKind` | 场域生命周期、弹道拦截/反弹、地形/决斗囚笼、异界隔离、尸体拾取、锁链、地面区域 |
| `src/sim/projectile.zig` | `Projectile` 扩展 (`Mode`: `.homing`/`.linear`/`.boomerang_out`/`.boomerang_back`/`.orbit`) | 统一弹道推进；碰撞顺序：**先碰墙止步 → 再过 `field` 拦截/反弹 → 最后单位命中** |
| `src/sim/spellbook.zig` | `spellbook.State`（嵌入 `comp.Hero`：`form`, `alt_cd`, `overrides`, `charges`, `morph`） | 双形态/多套技能切槽、临时槽位覆盖（含 AD→AP 折算与次数/时限）、尸体附身变身 |
| `src/sim/kit_api.zig` | `kit_api.VTable`, `kit_api.build(Mod)`, `CastCtx` | 编译期生成各英雄能力分发表；凭 `ctx.spell.owner_kind` 跨英雄调度（供偷取/附身复用原技能） |

## 1. `src/sim/effect.zig` — 状态原语与空间查询

- **窗口与计数（POD）**：
  - `RecastWindow { active: bool, stage: u8, t: f32, max_t: f32 }`：推进计时、超时自动收尾/进 CD。
  - `StackCounter { count: u8, max: u8, t: f32, decay: bool }`：增减层数、刷新或逐层衰减。
  - `ChargeBank { charges: u8, max: u8, t: f32, recharge: f32 }`：独立充能计时与消耗，技能急速按 `recharge / (1 + haste/100)` 缩放。
- **确定性空间查询**（按 `Entity` 句柄升序输出到调用方栈缓冲，禁止浮点排序抖动）：
  - `queryCircle(g, center, r, filter, out)` / `queryCone(g, origin, dir, r, half_angle, filter, out)`
  - `queryRect(g, start, dir, len, half_w, filter, out)` / `queryRing(g, center, r_in, r_out, filter, out)`
  - `nearestTarget(g, origin, r, filter) -> Entity`（同距取最小 `Entity` ID）。
- **统一状态原语与 CC 谓词**：
  - `healUnit(g, src, dst, raw, flags)`（自动叠加 `kits.healAmp`、重伤折减与治疗统计）、`shieldUnit(g, dst, amt, dur, kind)`。
  - `dashUnit(g, e, target_p, speed, wall_mode)` / `displaceUnit(g, src, dst, delta, kind)`（击飞/击退/拉拽统一走碰撞与地形边界）。
  - `applyCc(g, src, dst, cc, dur, amt)`；谓词 `isAirborne(b)`、`isImmobilized(b)`、`canCast(b, kind)`、`canMove(b)`、`isUntargetable(b)`。

## 2. `src/sim/field.zig` — 场域池（`max_fields = 48`）

`field.Pool` 为定长数组 `[48]Field`，每 tick 在 `projectileSystem` 之前推进并清理过期场域。

| `FieldKind` | 几何 / 绑定 | 模拟语义 |
| --- | --- | --- |
| `block_proj` | 线段/弧墙（锚点+朝向+半宽+漂移速） | 阻挡敌方非必中飞行道具并销毁（可选提供周围视野） |
| `intercept_first_proj` | 附着施法者朝向扇面/前墙 | 拦截敌方飞行道具；首个来自前方英雄的伤害实例减免 100%，后续按比例减伤 |
| `reflect_proj` | 附着施法者或定向护盾半径 | 销毁敌方飞行道具并在原地生成**归属反射者**、敌我反转的镜像弹道（保留原速度/射程并按反射者属性重算伤害） |
| `arena_cage` | 环形围栏（圆心+半径） | 阻止敌方或双方单位通过边界（覆盖 `movement` 推离/截断位移），可设为可破坏 |
| `realm_isolate` | 双单位异界标记（领域 ID + 圆心 + 半径） | 仅同领域 ID 单位互可见/可命中/可碰撞，屏蔽外部弹道与场域直到超时或任一方阵亡 |
| `corpse` | 阵亡英雄坐标残留（`owner_kind`, `t`, `consumed`） | 供交互触发拾取并启动 `spellbook.morph` |
| `tether` | 源与目标实体句柄（`max_dist`, `t`） | 超距立即断开；未断且到期时触发二段伤害/拉拽/眩晕并显形目标 |
| `ground_zone` | 圆形/矩形持久区（`tick_dt`, `slow`, `dmg`） | 周期性伤害、减速或遮蔽/加速 |

## 3. `src/sim/projectile.zig` — 统一弹道管线

- **弹道模式（`Mode`）**：`.homing`（追踪单位）、`.linear`（定速直线）、`.boomerang_out`（去程：达最大射程或条件触发后转为 `.boomerang_back`）、`.boomerang_back`（回程：每 tick 追踪 `src` 当前坐标直至重合回收，单独记录 `hit_mask` 防止单程重复命中）、`.orbit`（环绕 `src` 角速度公转，按优先索敌半径自动离轨转为 `.homing` 发射）。
- **每 tick 固定管线**（严格有序）：
  1. 推进坐标/角度；若 `.linear`/`.boomerang_out` 撞不可通行墙且未标记穿墙 → 触发 wall-stop 回调或转回程。
  2. 遍历活跃 `field.Pool`：命中敌方 `block_proj` / `intercept_first_proj` 直接销毁并触发字段回调；命中 `reflect_proj` 则反转 `team`、`src` 与 `dir` 重新入池。
  3. 仅对未在 `field` 阶段被拦截/反弹且未被 `realm_isolate` 隔离的弹道，执行单位碰撞检测与伤害/CC 结算。

## 4. `src/sim/spellbook.zig` — 多形态、槽位覆盖与附身

`spellbook.State` 作为 POD 嵌入 `comp.Hero`：

| 字段 | 含义 | 规则 |
| --- | --- | --- |
| `form: u8` | 当前形态索引（0=主形态，1=副形态…） | 切换时同步更新攻击距离/普攻模式，独立保留两套技能冷却 |
| `alt_cd: [4]f32` | 非激活形态各槽位后台剩余冷却 | 每 tick 与主 `cd[4]` 同步递减 |
| `overrides: [4]?OverrideSlot` | 临时覆盖槽（`owner_kind`, `src_slot`, `uses_left`, `expire_t`, `convert_ad_to_ap`） | `abilities.cast` 优先读取 `overrides[slot]`；用尽 `uses_left` 或超时立即还原原槽并启动原技能 CD |
| `charges: [4]ChargeBank` | 槽位充能栈（最大层数 + 单层充能计时） | 有充能配置时替代单一 `cd[slot]` 判定 `ready` |
| `morph: ?MorphState` | 临时变身（`target_kind`, `t`, `saved_hp_pct`, `allow_ult`） | 覆盖基础 Q/W/E 与外观/普攻（禁用或替换 R），期间或结束时解锁免费一段原英雄 R |

- **AD → AP 折算（Steal/Override 统一公式）**：若技能原始系数含纯额外 AD/总 AD 且施法者走 AP 体系（`overrides[slot].convert_ad_to_ap == true`），按固定比值把目标技能 AD 加成折算为 AP 加成（保证偷取物理大招仍具法强收益）。

## 5. `src/sim/kit_api.zig` — 编译期分发与跨英雄调用

- 定义统一上下文 `CastCtx { g: *Game, caster: Entity, hero: *comp.Hero, slot: u8, cursor: Vec2, spell: SpellRef }`，其中 `SpellRef` 携带 `owner_kind: data.HeroKind` 与 `src_slot: u8`。
- 各英雄模块（`kit_<id>.zig`）实现可选钩子：`canCast`、`onCast`、`onResolve`、`onHit`、`onTick`、`onKill`、`extraRange`。
- `kit_api.build(Mod)` 在编译期生成 `VTable` 常量表 `table[@intFromEnum(HeroKind)]`。
- **调度原则**：被动与个人状态走 `hero.kind`；主动技能的 `canCast`/`onCast`/`onResolve` 一律先解引用 `ctx.spell.owner_kind`（默认等于 `hero.kind`，被 `spellbook.overrides` 或 `morph` 改写时直接调用原作者 `VTable` 的对应槽位），从而零胶水代码复用全英雄技能逻辑。

## 6. 典型机制集成蓝图

| 英雄 / 技能 | `spellbook` | `field` | `projectile` | `effect` / `kit_api` |
| --- | --- | --- | --- | --- |
| **Sylas R (Hijack)** | `overrides[3]` 写入目标 `owner_kind` + `src_slot=3`、`uses_left=1`、`convert_ad_to_ap=true` | — | 窃取弹道沿用原 `projectile` 逻辑，归属改写为 Sylas | `CastCtx.spell.owner_kind` 直调目标 `VTable.onResolve`；对同目标写 `StackCounter`/免疫计时 |
| **Viego 被动 (Corpse + Morph)** | 交互后设 `morph` 接管阵亡者 Q/W/E（禁原 R，获 1 次免费 R 并提前退变） | 英雄阵亡生成 `corpse`（8 秒，绑定 `owner_kind`） | 继承阵亡者远程普攻/技能弹道 | 变身瞬间 `healUnit` 恢复生命并置 `isUntargetable` 短暂无敌；`VTable` 按 `morph.target_kind` 分发 Q/W/E |
| **Jayce (双形态 8 技能)** | `form` 在 0(锤)/1(炮) 切换，`alt_cd` 后台倒计时；R 切换形态并改射程 125↔500 | 炮 E 生成直线 `ground_zone`（加速门：友方加移速、己方炮 Q 穿过触发增强） | 炮 Q 过 `ground_zone` 时速度/射程/伤害倍增 | 锤 Q `dashUnit`+`queryCircle`；锤 E `displaceUnit` 击退；切形态 `RecastWindow`/移速幽灵帧 |
| **Yasuo W (Wind Wall)** | — | 生成 `block_proj` 线段场（初段 0.6s 前移后悬停 3.4s，带视野） | 敌方非必中弹道在 `field` 阶段命中即销毁 | `queryRect` / 线段求交确定阻挡判定 |
| **Braum E (Unbreakable)** | — | 随身 `intercept_first_proj`（180° 朝向盾墙，跟随施法者移动与转向） | 敌方弹道在 `field` 阶段强制拦截销毁（中断后续穿透） | 首段英雄伤害 100% 免疫 + 后续减伤状态；可与 W 位移并行施放 |
| **Mel W (Rebuttal)** | — | 短时随身 `reflect_proj` 场域（同步免疫自伤） | 销毁原敌方弹道，生成新 `Projectile`（`src=Mel`, `team=Mel.team`, 反向 `dir`, 按 Mel 属性重算伤害） | `kit_api` 结合 `StackCounter` 叠加被动印记 |
| **Ahri Q / W / E / R** | R 使用 `ChargeBank` 替代单段（基础 3 次，击杀被动回血延长窗口并 +1 次） | — | Q：`.boomerang_out`（法伤）→ `.boomerang_back`（真伤）；W：3 枚 `.orbit` 环绕转 `.homing`（优先魅惑目标）；E：`.linear` | E 命中 `applyCc(.charm)`；R `dashUnit` + `queryCircle` 最多 3 目标发弹 |
