# sim 分层（无环计划）

现状（2026-12-08）：`src/sim` 共 191 个模块、595 条 import，其中 188 个在同一个环里，只有 `hash`、`map`、`terrain` 不在环中。成环的来源：
- `game.zig` 是枢纽：它 import 全部系统，系统又 import 它；
- `data.zig` 为了取 `def` import `heroes/registry`，等于引入 149 个英雄技能文件的逻辑；
- `components.zig` 为了取状态类型 import `kits`、`items`、`spellbook`、`summon`；
- 系统之间互相 import。

下表「环内模块」一列是把计划中的边删掉后重算强连通分量得到的（模拟值，不是估计）。

## 目标层
| 层 | 模块 | 只许 import |
| --- | --- | --- |
| L0 数据 | math ecs style terrain map data_types heroes/defs/<id> data data_items data_heroes | L0 |
| L1 状态类型 | hero_state（kit/spell/item/summon 状态、DynState）match_state（Camp、Ward/Pool、Field/Pool、Pit、Vote、Eyes）components types | L0–L1 |
| L2 对局状态 | state.zig：Game 字段、纯数据方法（emit fx hit aliveUnit hollow seatHero spawn* inFountain flash giveGold giveXp save load destroy）、钩子表 `hooks` | L0–L2 |
| L3 系统 | 按此顺序：effect < spellbook < movement < dash < detour < items < summon < field < projectile < abilities < combat < jungle objectives wards sight surrender < kit_api | 顺序在前的系统 + L0–L2 |
| L4 英雄 | kit_<id> heroes/<id> heroes/common kits（注册表） | L0–L3 |
| L5 指挥 | ai ai_kits orders（command） | L0–L4 |
| L6 门面 | schedule（tick）setup（create、switchHero）game.zig（给表现层、net、rl 再导出） | 全部 |

## 阶段
| # | 做什么 | 断开的边 | 规模 | 环内模块 |
| --- | --- | --- | --- | --- |
| 0 ✓ | `zig build deps [-- edges]` 打印 `src/sim` 的环（及环内的边）；lint 的 `sim_cycle_budget` 必须等于环内模块数，只许下调 | — | 小 | 188 |
| 1 | data.zig 里的类型移到 data_types.zig；每个英雄的 `def` 及它用到的常量移到 `heroes/defs/<id>.zig`（只 import data_types、style），逻辑文件用 `pub const def = D.def` 取回；之后可以再改成 .zon（数据驱动） | data → registry | 149 个文件，脚本 | 185 |
| 2 | `kit_<id>.State`、`kits.DynState`/`ChannelState`、`effect.RecastWindow`/`StackCounter`/`ChargeBank`、`spellbook.State`、`items.State`、`summon.Comp` 移到 hero_state.zig | components → kits/items/spellbook/summon | 约 20 个类型 | 183 |
| 3 | `jungle.Camp`/`neutral`/`count`、`wards.Ward`/`Pool`、`field.Field`/`Pool`、`objectives.Pit`/`State`、`surrender.Vote`、`sight.Eyes`/`Grid` 移到 match_state.zig；纯数据方法随类型一起走，带 `*Game` 的方法改成自由函数（`field.tick(g)`、`wards.place(g, e, p)`） | 6 个系统 ↔ game | 6 个模块 | — |
| 4 | state.zig 放 Game；`command` 移到 orders.zig，`tick`/刷兵/英雄系统移到 schedule.zig，`create`/`switchHero` 移到 setup.zig，`seen`/`aimable`/`inSight`/`sightGrid` 移到 sight.zig，`targetable` 移到 combat；约 4000 处调用用脚本改写（`g.command(e, c)` → `orders.command(g, e, c)`，sim 之外经 game.zig）；lint：sim 内只有 L6 可以 import game.zig | 所有 → game | 约 4000 处调用 | 175 |
| 5 | 钩子反转：系统不再 import kits，改调 `g.hooks`（由 setup 从 `kit_api.VTable` 填入）；`realmIsolated`（245 处）、`clampPos`、`untargetable`、`displace` 也走钩子；heroes 不再 import kits | 系统 → kits、heroes → kits | 中 | 12（只剩系统间的环） |
| 6 | 按 L3 顺序断开回边：`movement.stop` 改成 Mover 的方法；`dashTo`/`dashImpact` 拆到 dash.zig；`items.tenacity`/`shieldAmp`/`healAmp` 移到状态查询；`jungle.neutral` 移进 types；`combat.shareXp` 移进经济；`abilities.strikeVar`/`circleVar` 移到 effect | 12 条回边 | 小 | 0 |

## 规则
- 每个阶段单独一个提交：只移动代码、不改逻辑；改调用用脚本，编译器兜底。
- 每个阶段都要通过：`check`、`simbench -- 1 1 verify` 与 `-- 8 0 - roster` 摘要不变、save/load 往返测试。
- Game 的字段顺序不能动：存档和 `hash.of` 都按字段顺序。
- 环内模块数只许下降：每阶段完成时把 `src/lint.zig` 的 `sim_cycle_budget` 改成 `zig build deps` 报的新数；新代码按目标层放。
