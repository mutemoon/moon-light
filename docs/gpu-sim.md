# 月境 GPU 训练模拟器：技术方案（1v1 中路自对弈）

> 交给外部工程师实施的方案。只写设计、接口与验收，不含实现代码。基线提交：`2034c43`（2026-12-01）。可分享版本：https://claude.ai/artifact/VMjjyv14JkYihU72i1MvkK

## 0. 一页摘要

| 项 | 内容 |
| --- | --- |
| 做什么 | 一个 GPU 上批量运行的**训练专用简化模拟器**：只有中路、两名英雄（隙、磐）、1v1，供自对弈强化学习用 |
| 为什么 | 现有 CPU 模拟器（Zig）在 8 核 M2 上 1v1 约 3.5 万智能体步/秒，瓶颈是模拟本身；自对弈需要数十亿步 |
| 和原版的关系 | 技能、Buff、投射物、塔、小兵、兵营、水晶、经济、经验、复活、回城、闪现、泉水规则**与原版一致**；寻路简化为直线移动加墙边滑动和身体推挤；不做机器人 AI、野区（第一版） |
| 技术路线 | JAX（推荐）：每局状态是固定槽位加掩码的定长数组，`vmap` 几万局并行，整个 PPO 循环 `jit` 在 GPU 上 |
| 接口 | 观测 1352 维、动作 MultiDiscrete [12,16,3,25]、掩码 37 维、奖励与局末统计**逐项照搬**现有环境，模型可在两边互迁 |
| 验收主线 | ① 对拍：同状态同动作，GPU 版与 CPU 版的伤害、冷却、击杀一致 ② 吞吐：单卡环境 ≥ 100 万智能体步/秒 ③ GPU 上自对弈训出的模型回到 CPU 版打机器人，胜率超过当前最好成绩 |
| 工期 | 12–15 个工作日（见第 11 节）；一周内可以出能跑的版本，对拍收敛要额外时间 |

## 1. 仓库与现有环境

| 项 | 内容 |
| --- | --- |
| 仓库 | `https://github.com/mutemoon/moon-moba-zig`（私有，向 Haoran 申请权限）；本地路径 `/Users/admin/Documents/moon-moba-zig` |
| 语言 | Zig 0.17.1（模拟器）、Python 3.12 + torch（训练） |
| 模拟器源码 | `src/sim/`（约 5000 行，下表逐文件列出）；RL 批量环境 `src/rl/env.zig`；C ABI `src/rl_capi.zig`；Python 包装 `python/moonrl/` |
| 环境说明 | `docs/rl.md`（观测、动作、奖励、吞吐、训练流程的权威说明，本文与其冲突时以代码为准） |
| 英雄设计 | `docs/heroes.md`（磐 warden、隙 ash 两节） |
| 模型权重 | 不入库（`.gitignore` 排除 `*.pt`）。当前最好的隙 1v1 模型 `python/runs/20261201-154325-parB-kl005-lr2e4-s1/model.pt`、模仿学习起点 `python/runs/20261201-103234-bc1v2-ash-s1/model.pt`，向 Haoran 索取 |

### 1.1 跑通现有环境

```
zig build rl                                    # 生成 zig-out/lib/libmoonrl.dylib（Linux：加 -Dtarget=x86_64-linux-gnu -Dcpu=x86_64_v3，得到 .so，用 MOONRL_LIB 指过去）
cd python && uv venv -p 3.12 .venv && uv pip install -p .venv/bin/python -e '.[train]'
python/.venv/bin/python python/test_env.py      # 确定性、掩码、数值范围
zig build rl-bench -- 64 0 3000 4 1v1           # 不经 Python 的吞吐
zig build rl-bench -- baseline 400 1v1          # 机器人隙坐在智能体位置的胜率（0.025）
python/.venv/bin/python python/bc.py --agent-hero ash --preset 1v1          # 模仿学习，约 100 秒
python/.venv/bin/python python/train_ppo.py --preset 1v1 --init <model.pt> --kl-ref 0.05 --lr 2e-4   # PPO 续训
python/.venv/bin/python -m moonrl.evaluate <model.pt> --preset 1v1          # 固定 200 局评测（种子 1000003）
zig build sim -- 40 60 warden                   # 无头全机器人对局（看规则行为）
```

自对弈 1v1 在 CPU 版的配法（GPU 版对齐用）：`MoonEnv(seats=[座位0 agent 隙, 座位5 agent 磐, 其余 none], leash=1500, waves=0b010)`。注意：传了 `seats` 后 `leash` 与 `waves` 不再自动按 1v1 设，要显式给。

### 1.2 现有 1v1 预设的规则（GPU 版必须照搬）

| 项 | 定 |
| --- | --- |
| 席位 | 10 席；1v1 = 座位 0（隙，智能体）对座位 5（磐，机器人），其余 8 席 `none`（英雄存在但死亡、不可见、不复活） |
| 出兵 | 只出中路（`waves = 0b010`） |
| 换边 | 按种子随机交换两队位置；观测和动作都在己方坐标系（己方基地在左下），红方用 `map.turned`（绕地图中心转 180°）镜像 |
| 一步 | 应用动作 → `ai.upkeep` 自动加点出装 → 推进 4 帧（1 帧 = 1/30 秒） |
| 结束 | 水晶被推 = terminal；30 分钟 = truncation；同一步内自动开新局，该行即新局首个观测 |
| 绳 | 离中路中线（`map.lanes[1]` 折线）超过 1500 单位（己方泉水 2500 范围内除外）每步 −0.02；连续 5 秒判负 |
| 迷雾 | 开：只看得到 `Game.seen` 为真的单位 |
| 基线 | 机器人隙 0.025；当前最好 PPO 隙 0.45；磐镜像 PPO 0.44（均为固定 200 局，平局记 0.5） |

## 2. 范围

| 做 | 不做 |
| --- | --- |
| 中路一条线：中路外塔、内塔、高地塔、中路兵营、两座门牙塔、水晶（每队 7 个建筑） | 上下路兵线与建筑的**行为**（观测里按常量填，见 8.2） |
| 磐、隙两名英雄的全部技能与被动 | 第三位英雄；通用的 bolt / nova / zone 技能（这两位用不到，见 4.3） |
| 小兵三种（近战、远程、炮车）的生成、索敌、普攻、投射物 | 机器人英雄 AI（`ai.botSystem`、`think`） |
| 塔：索敌、护英雄、连击递增、打小兵按比例 | JPS 寻路、`detour.zig` 绕行规划 |
| 自动加点出装（`ai.upkeep`，与机器人相同）、药水 | 商店命令（智能体不能自己买，和现有环境一样） |
| 迷雾、草丛、高地遮蔽 | 野区与野怪（第一版；风险见 12） |
| 绳与判负、奖励、局末统计 | 投降、回放、联机、表现层事件 |
| 换边与坐标镜像 | 逐位确定性（浮点只要求统计一致） |

## 3. 原版一帧做什么（`Game.tick`，`src/sim/game.zig`）

GPU 版每帧按同一顺序执行（标 ✗ 的整段不做）：

| # | 系统 | 文件:函数 | GPU 版 |
| --- | --- | --- | --- |
| 1 | 记录上一帧位置朝向 | game.zig `tick` | 照做（观测里的速度 = (p − prev)/dt） |
| 2 | 特效计时 | `fxSystem` | ✗ |
| 3 | 时间 += 1/30；寻路预算 | `tick` | 只做时间 |
| 4 | 出兵 | game.zig `waveSystem` | 照做，只中路 |
| 5 | 兵营复燃 | combat.zig `relightSystem` | 照做 |
| 6 | 建筑可受击链 | combat.zig `vulnerabilitySystem` | 照做 |
| 7 | 英雄属性、回血回蓝 | combat.zig `statsSystem` / `heroStats` | 照做 |
| 8 | 小兵决策 | ai.zig `minionSystem` / `minionTarget` | 照做（评分公式一致；移动目标是路点） |
| 9 | 野区 | jungle.zig `system` | ✗（第一版） |
| 10 | 塔 | ai.zig `towerSystem` | 照做 |
| 11 | 机器人 | ai.zig `botSystem` | ✗ |
| 12 | 施法前摇、排队 | abilities.zig `castSystem` | 照做 |
| 13 | 命令→移动与普攻 | combat.zig `controlSystem` | 照做 |
| 14 | 移动、冲刺、推挤 | movement.zig `system` / `separate` | **简化**（见 5.1） |
| 15 | 草丛与高地遮蔽 | game.zig `coverSystem` | 照做 |
| 16 | 视野 | sight.zig `record` | 照做 |
| 17 | 投射物 | combat.zig `projectileSystem` | 只需追踪弹（见 4.3） |
| 18 | 区域技能 | abilities.zig `zoneSystem` | ✗（两位英雄无 zone 技能） |
| 19 | Buff 计时、护盾汇总、灼烧 | combat.zig `buffSystem` | 照做 |
| 20 | 泉水回复与伤害 | combat.zig `fountainSystem` | 照做 |
| 21 | 伤害结算 | combat.zig `damageSystem` / `apply` / `die` | 照做（并行化方式见 7.3） |
| 22 | 英雄专属机制 | kits.zig `tick`、kit_ash.zig `tick` | 照做 |
| 23 | 英雄冷却、复活、回城、被动金币 | game.zig `heroSystem` | 照做 |
| 24 | 投降 | surrender.zig | ✗ |

## 4. 规则移植清单

每条都必须与原版一致，除非“GPU 做法”一栏写明简化。数值一律从 `src/sim/data.zig` 读出生成常量表，**不要手抄**（建议写一个导出脚本，见 10.1）。

### 4.1 单位、属性与普攻

| 规则 | 源 | 要点 |
| --- | --- | --- |
| 英雄属性 | combat.zig `heroStats` | 基础 + 成长×(等级−1) + 装备 + `stats/lunar/ember` buff；`ms` buff 取最大（有 `dur` 时线性衰减），减速取最大；`ap_amp` ×1.25；隙加落灰穿甲；`ms *= (1+ms)(1−slow)`；暴击上限 1 |
| 最大生命增加时同时加当前生命 | combat.zig `statsSystem` | 每帧回血回蓝 `regen × dt`，只在存活时 |
| 建筑回血 | `statsSystem` | 8 秒没挨打才回，`hp_regen × dt` |
| 小兵属性 | game.zig `spawnMinion`、data.zig `minion` | 出生时按 `time/60` 成长；兵营破后炮车强化：hp×2、ad×1.8；金币 `gold + time/120` |
| 攻击周期 | data.zig `Stats.attackPeriod` | `1 / clamp(as×(1+as_pct), 0.2, 2.5)` |
| 普攻节奏 | combat.zig `controlSystem` | 进入 `reach = range + 双方半径` 后起手，前摇 = 周期×0.22，出手后冷却 = 周期×0.78；起手后目标逃出 reach+150 才取消；`attack_move` 在 `max(range+radius, 700)` 内找离目标点最近的敌人 |
| 不可打断的普攻 | `unstoppableWindup` | 带 `whet`/`empower` 时前摇不被移动、眩晕、施法打断 |
| 锁定 | `controlSystem` | 眩晕、冲刺中、`cast_lock > 0`、回城中：停止移动并清前摇 |
| 一次普攻的伤害 | combat.zig `swing` / `launch` | `ad + 开刃加成`，再掷暴击（×(1.75+crit_dmg)）；炮车打塔/兵营 ×1.6；近战即时伤害，远程生成追踪弹；出手者 `reveal = 1.2` 秒 |
| 塔的伤害 | combat.zig `towerShot` | 近战兵 45% 最大生命、远程兵 70%、炮车 14%；打英雄 `(ad + time/60×5)×(1+ramp)`，ramp 每发 +0.4，上限 1.2，换目标清零 |
| 可选中 | game.zig `targetable` / `aimable` / `seen` | 存活、敌对、建筑需 `vulnerable`；`aimable` 再要求可见 |

### 4.2 伤害管线（combat.zig `apply`，顺序不能变）

| 步 | 规则 |
| --- | --- |
| 1 | 目标已死、建筑不可受击 → 丢弃 |
| 2 | 英雄普攻：`on_hit_magic` 追加 35 魔法伤害；`empower` 追加并移除；打建筑时伤害取 `max(raw, ad×0.6 + ap×0.5)` |
| 3 | 英雄普攻且带 `ember`：灼烧与减速（来自野区，第一版无来源） |
| 4 | 技能且有 `burn` 被动：灼烧（这两位的出装里没有，可省但要断言） |
| 5 | 近战/远程小兵打英雄 ×0.8 |
| 6 | 减伤：物理 `armor×(1−armor_pen) − lethality`，魔法 `mr×(1−magic_pen)`，下限 0；`×100/(100+resist)`；真实伤害不减 |
| 7 | 护盾按 buff 列表顺序吸收 |
| 8 | 英雄目标：`lifeline`（圣辉护符）低于 30% 时一次 `150 + 12% 最大生命` 护盾，冷却 60 秒；`thorns`（荆棘战甲）对非塔普攻反伤 `12 + 0.15×护甲` 魔法；打断回城 |
| 9 | 扣血；`last_hit`、`last_src`；磐记裂痕（`kits.onHurt`） |
| 10 | 来源是英雄：对英雄伤害累计、`aggro_until = time + 2.5`、记助攻名单；普攻吸血 `lifesteal`，技能 `omnivamp` |
| 11 | 生命 ≤ 0 → `die` |

`die` / `heroDeath` / `shareXp`（combat.zig）：

| 规则 | 要点 |
| --- | --- |
| 小兵死亡 | 击杀者是英雄：补刀 +1、得金；经验分给 1400 范围内的敌方存活英雄：`xp×(1+0.25(n−1))/n`；隙落灰 +1（上限 150） |
| 塔 | `towers_lost` +1；释放寻路格；敌方全队 +130，击杀者再得 160；经验 120 |
| 兵营 | 不移除（废墟仍阻挡）；`relight = 150` 秒；`lane_open` 置真；敌方全队 +60，击杀者 120；经验 100 |
| 水晶 | 对方获胜 |
| 英雄 | 非英雄击杀时，10 秒内最后伤害过他的敌方英雄记击杀；复活时间 `5 + 2×等级 + min(15, time/120)`；赏金 `260 + 60×min(连杀,6)`；助攻 +110；经验 `110 + 45×等级`；清 buff、命令、冲刺；隙落灰减半 |

### 4.3 技能与施法（abilities.zig、kits.zig、kit_ash.zig）

两位英雄 8 个技能只用到 `cone`、`self_buff`、`dash`、`special` 四类；`bolt`、`nova`、`zone` 不用实现（线性投射物与区域实体也就不需要）。

| 规则 | 源 | 要点 |
| --- | --- | --- |
| 加点 | abilities.zig `canLevel` / `levelUp` | R 需等级 6/11/16；基础技能第 k 级需等级 2k−1；R 上限 3 级，其余 5 级 |
| 施法 | abilities.zig `cast` | 先过 `kits.intercept`；冷却、蓝、等级；`cast_lock`/冲刺中则排队 0.35 秒；眩晕不能施法，定身不能冲刺；扣蓝、冷却 `(cd − cd_per×(rank−1))×100/(100+haste)`；打断回城；前摇 `windup`、锁定 `windup + recover` |
| 前摇被吃 | `castSystem` | 前摇中被眩晕或死亡：取消，清锁定 |
| 磐 Q 开片 | `resolve` cone | 半径 500、半角 0.65 rad、距离 ≤ 80 不看角度；减速 30% 1.5 秒；伤害加裂痕×0.25 |
| 磐 W 弥合 | `resolve` self_buff + `kits.mend` | 护盾 = 基础 + 裂痕全部 + 4% 最大生命；双抗 buff 4 秒；清空裂痕 |
| 磐 E 倾窑 | `resolve` dash + `dashImpact` | 落点：沿方向从最远处每 25 往回找可走点；速度 2000；落地 220 范围伤害并眩晕 0.6 秒 |
| 磐 R 碎身 | kits.zig `sunder` / `reassemble` | 520 范围伤害（加裂痕×0.6）眩晕 0.75；+25% 移速 3 秒；3 秒后半伤再打一次并向内拉 250（`displace`），回血 `裂痕×0.5 + 6% 最大生命×附近敌英雄数`，清空裂痕 |
| 磐 被动金缮 | kits.zig `onHurt` / `tick` | 实际伤害 40% 化为裂痕，上限 40% 最大生命；5 秒没挨打每秒衰减 6% 最大生命 |
| 隙 Q 开刃 | kit_ash.zig `whet` / `takeWhet` | 立即重置普攻冷却；4 秒 `whet` buff；下次普攻加成在暴击前加入；命中得 35% 移速 1.5 秒线性衰减 |
| 隙 W 回风 | `whirl` | 对 300 范围每个敌人各打一次普攻（各自掷暴击），带开刃加成，命中后消耗一次开刃 |
| 隙 E 借壁 | `wallAhead` / `vaultBegin` / `vaultLaunch` / `vaultHit` | 沿光标方向每 20 单位找墙或建筑（600 内）；瞬移到墙前最后一个可走点，蹲 0.38 秒；出口方向限制在墙法线 ±35°；弹出 750，速度 2800；沿途半径 120 伤害；再按 E 或移动/攻击命令立即弹出；没墙时按键无效 |
| 隙 R 过林 | `groveBegin` / `plant` / `tick` | 2.5 秒内连按种下最多 3 个点（每段 120–650）；依次蹲 0.22/0.22/0.45 秒，以 3200 飞向下一个点；每段沿线半径 110 伤害，倍率 1.0/1.4/2.0；少于 2 个点取消；地面或蹲着时被眩晕取消，空中不取消 |
| 隙 被动落灰 | `onKill` / `onDeath` / `lethality` | 补刀小兵 +1 层，每层 0.2 穿甲，上限 150 层；阵亡减半 |
| 位移 | movement.zig `dashTo`，kits.zig `displace` | 冲刺穿墙、落地 `snap` 到最近可走点；被推/拉者若在冲刺中不受影响 |
| 技能不打建筑 | `circle`、`cone`、`whirl`、`slash` | 全部跳过建筑 |

### 4.4 Buff（components.zig `Buffs`）

原版每单位 10 格列表。规则：同类刷新不叠加（护盾、属性 buff 除外）；弱的不替换强的；眩晕与定身的时长取较长者。**因为同类只保留一条，GPU 版可以改成“每类一组字段”，与列表语义等价**；只有护盾要保留多格（按插入顺序吸收），属性 buff 只来自磐 W（同时最多一条）。第一版需要的类型：`slow`、`root`、`stun`、`ms`、`stats`、`shield`、`regen`（药水）、`whet`。`burn`、`empower`、`lunar`、`ember` 无来源，保留字段但断言为 0。小兵只会被施加 `slow`、`stun`、`root`；小兵减速在 `buffSystem` 里直接改 `ms`。

### 4.5 小兵、塔、建筑、出兵

| 规则 | 源 | 要点 |
| --- | --- | --- |
| 出兵 | game.zig `waveSystem` | 首波 12 秒，每 28 秒；一波 7 个按 近近近 炮 远远远 鱼贯出，间隔 0.5 秒；炮车每第 3 波，或对方兵营已破时每波（并强化）；本方兵营已破则少出第一个近战；出生点在路点 0 后方 420；两队谁先生成按波次交替 |
| 小兵索敌 | ai.zig `minionSystem` / `minionTarget` | 视野 800；有目标且可打且在 1100 内则保持；每 10 帧错峰重评（`(帧号 + 实体号) % 10`）或丢失目标时重评；评分 = 边缘距离 + 英雄 1200（正在打本方英雄的英雄 −2000）+ 建筑 600 + 其他 `((对方号 ^ 自己号) % 4)×40` |
| 小兵行进 | `minionSystem` | 路点进入 300 内就换下一个；走完打对方水晶 |
| 塔索敌 | ai.zig `towerSystem` | 当前目标失效或出射程才换；候选评分 = 边缘距离，英雄 +10000；护英雄：敌英雄 `aggro_until` 未过且本方英雄在射程 +200 内，当前目标不是英雄时立刻转火 |
| 可受击链 | combat.zig `vulnerabilitySystem` | 外塔 → 内塔 → 高地塔 → 兵营；任一兵营破则门牙塔可打；两门牙塔都倒水晶可打 |
| 兵营复燃 | `relightSystem` | 破后 150 秒，期间敌方英雄站在本方高地上则暂停计时；复燃时 60% 生命，`lane_open` 置假 |

### 4.6 英雄杂项

| 规则 | 源 | 要点 |
| --- | --- | --- |
| 被动金币 | game.zig `heroSystem` | 12 秒后每秒 1.9 |
| 经验曲线 | data.zig `xpForNext` | `190 + 95×等级`，18 级封顶 |
| 回城 | game.zig `command` / `heroSystem` | 5 秒；期间挨打取消；眩晕不能开始 |
| 闪现 | `command` `.blink` | 500 距离、`snap`、冷却 180 秒；眩晕或定身不能用 |
| 泉水 | combat.zig `fountainSystem` | 本方泉水 650 内每秒回 12% 生命和法力；敌方泉水每秒 600 真实伤害 |
| 复活 | `heroSystem` | 满血满蓝回到出生点 |
| 自动加点出装 | ai.zig `upkeep` / `buyNext` | 每步一次：R 能加先加；每个基础技能先点一级，再按 `skill_order` 主升；在泉水或死亡时按 `build` 顺序买，买不起先买缺的散件；60 秒前用药水补满第 3 格；出到第 3 件后卖掉药水 |
| 药水 | shop.zig `use` | 8 秒回 130；已有 `regen` 时不用 |
| 暴击随机数 | combat.zig `swing` | 原版是每局一个 PRNG；GPU 版每局一个 JAX key，统计一致即可 |

## 5. 与原版的有意差异

| 差异 | 原版 | GPU 版 | 影响与对策 |
| --- | --- | --- | --- |
| 寻路 | JPS（`map.zig` `Nav.findPath`）+ 绕人规划（`detour.zig`）+ 沿墙滑动 | 直线走向目标；墙用原版 `slide`（先全量，再只走 x，再只走 y）；目标与自身之间网格视线（`Nav.los`）不通时先走向最近的中路路点 | 中路宽、障碍少，智能体每次移动只有 150/400/800；用长程统计对拍（10.4）量化 |
| 身体碰撞 | `movement.zig` `glide` + `separate` | 只做 `separate`（重叠时朝里走的一方退出，双方都朝里各退一半，退出时沿墙滑动）；`glide` 可选 | 小兵会挤成团、偶尔卡墙；看 10.4 的补刀数与对线位置分布 |
| 野区 | 1v1 也刷野怪（90 秒起） | 没有 | 中路绳 1500 内只有鸡营边缘在范围内；评测时 CPU 版加一个 `camps:false` 开关做 A/B（见 12） |
| 实体编号 | ECS 句柄（复用空槽 + 代数） | 固定槽位 + 代数 | 编号参与小兵错峰与集火分散（4.5）；对拍时从 CPU 导入编号，独立运行时近似即可 |
| 浮点 | f32，单线程顺序 | f32，GPU 并行归约 | 不要求逐位一致；对拍用容差 |
| 寻路格 `snap` | 环形搜索最近可走点 | 预计算“最近可走格”查找表（含全部建筑）；塔倒后被释放的格子不更新 | 只影响落点在塔脚下的少数情况 |

## 6. 状态张量布局

记 `E` = 并行局数。全部是结构化数组（SoA），每个字段一个形状为 `[E, ...]` 的数组；存储用 f32 / i32 / bool（`u8`）。

### 6.1 单位表（所有会被打的东西放一张表，便于成对运算）

`U = 112` 个槽位，固定分区：

| 槽位 | 内容 |
| --- | --- |
| 0, 1 | 两名英雄（按**世界队伍** 0、1；智能体座位到队伍的映射随换边变化，另存 `seat_team[E,2]`） |
| 2–49 | 队伍 0 的小兵（48 格） |
| 50–97 | 队伍 1 的小兵（48 格） |
| 98–104 | 队伍 0 中路建筑：外塔、内塔、高地塔、兵营、门牙塔 ×2、水晶 |
| 105–111 | 队伍 1 同上 |

48 格需要用 CPU 版统计验证：跑 1000 局 1v1 记录单方同时存活小兵的最大值，取 2 倍；溢出计数器进局末统计，测试中断言为 0。

| 字段 | 形状 | 说明 |
| --- | --- | --- |
| `kind` | i32 [E,U] | `data.UnitKind` 序号 |
| `team` | i32 [E,U] | 0 / 1 |
| `alive`, `used` | bool [E,U] | 存活；槽位占用（死亡的兵营仍占用） |
| `gen` | i32 [E,U] | 代数，引用 = (槽位, 代数)，代数不符即失效 |
| `eid` | i32 [E,U] | 模拟原版实体号（对拍时导入） |
| `pos`, `prev` | f32 [E,U,2] | 世界坐标，单位 = 1 厘米（地图 14800×14800） |
| `face` | f32 [E,U] | 弧度 |
| `radius` | f32 [E,U] | |
| `hp`, `hp_max`, `shield_sum` | f32 [E,U] | |
| `last_hit`, `last_src` | f32 / i32 [E,U] | |
| `stats` | f32 [E,U,20] | `data.Stats` 20 个字段，同顺序 |
| `gold_val`, `xp_val`, `empowered` | f32 / f32 / bool [E,U] | |
| `brush`, `sheltered`, `reveal` | i32 / bool / f32 [E,U] | |
| 攻击 | `atk_cd`, `atk_windup` f32；`atk_target` i32 [E,U] | |
| 命令 | `ord_kind` i32；`ord_target` i32；`ord_point` f32 [E,U,2] | |
| 移动 | `moving` bool；`goal` f32[2]；`dash_t` f32；`dash_vel` f32[2]；`dash_slot` i32 | |
| 小兵 | `wp` i32 [E,U] | 路点序号（中路 11 个点） |
| 建筑 | `tier`, `twr_target` i32；`ramp`, `relight` f32；`vulnerable` bool | |
| Buff（按类） | `slow_v`, `slow_t`, `root_t`, `stun_t`, `ms_v`, `ms_t`, `ms_dur`, `regen_v`, `regen_t`, `whet_v`, `whet_t`, `stats_t` f32 [E,U] | 等价于原版列表（4.4） |
| 护盾 | `shield_v`, `shield_t` f32 [E,U,4] | 按插入顺序 |
| 属性 buff | `stats_buf` f32 [E,U,2] | 只有磐 W 的护甲、魔抗 |

### 6.2 英雄扩展（只对槽位 0、1）

| 字段 | 形状 |
| --- | --- |
| `hero_kind`, `level`, `points`, `streak` | i32 [E,2] |
| `xp`, `gold`, `total_gold`, `mp` | f32 [E,2] |
| `rank` | i32 [E,2,4] |
| `cd`, `cd_max` | f32 [E,2,4] |
| `blink_cd`, `lifeline_cd`, `cast_lock`, `respawn`, `recall`, `aggro_until`, `damage_done` | f32 [E,2] |
| `items` | i32 [E,2,6]；`next_item` i32 [E,2]（出装进度，原版在 `Agent.up.next_item`） |
| 施法 | `cast_slot` i32；`cast_t` f32；`cast_at` f32[2] |
| 排队 | `q_slot` i32；`q_at` f32[2]；`q_until` f32 |
| 计数 | `kills`, `deaths`, `assists`, `cs` i32 [E,2] |
| 助攻名单 | `credit_t` f32 [E,2]（1v1 只有一个敌方英雄，名单退化为“对方上次打我的时间”） |
| 磐 | `cracks`, `shell` f32 [E,2] |
| 隙 | `stacks`, `phase`, `n`, `seg` i32；`pts` f32 [E,2,4,2]；`t` f32；`aim`, `normal` f32[2] |

### 6.3 投射物、事件、全局

| 块 | 字段 | 说明 |
| --- | --- | --- |
| 投射物 `P = 64` | `pr_used` bool；`pr_pos` f32[2]；`pr_src`, `pr_target`, `pr_team` i32；`pr_speed`, `pr_dmg` f32；`pr_flags` i32 | 只有追踪弹（小兵与塔的普攻）；目标死亡即消失 |
| 伤害事件 `D = 128` | `ev_src`, `ev_dst`, `ev_dtype`, `ev_flags` i32；`ev_amount` f32；`ev_n` i32 [E] | 每帧清空；附加用前缀和计算写入位置 |
| 全局 | `time`, `next_wave`, `file_at` f32；`wave`, `file` i32；`team_kills`, `towers_lost` i32[2]；`lane_open` bool[2]；`winner` i32；`rng` key | |
| 智能体 | `ret`, `steps`, `off_run`, `off_steps`, 上一步 `kills/deaths/xp/towers_lost`、本步 `gold/dealt/taken`、`taken_by[3]`、`targets[24]` | 对应 env.zig `Agent` |
| 静态（所有局共享） | `nav_blocked` u8 [296,296]（50 单位一格，含地形）；`wall` u8 [296,296]（只有地形，隙借壁用）；`snap_table` i32 [296,296,2]；`brush` u8 [148,148]、`plateau` u8 [148,148]（1 米一格）；中路路点；建筑坐标；数值表 | 由 Zig 侧导出（10.1） |

`walkable(p)` = 地形格可走，且不在任何**存活**建筑的 `radius + 45` 圆内（兵营倒了仍阻挡）。用解析式算，避免每局一份网格。

显存估算：单位表约 70 个标量/槽 × 112 × 4 字节 ≈ 31 KB/局，加其余约 40 KB/局；3.2 万局约 1.3 GB，单卡富余。

## 7. 一步的计算

### 7.1 外层

```
step(state, actions[E,2,4]) → state', obs[E,2,1352], mask[E,2,37], reward[E,2], terminal[E,2], truncation[E,2], stats[E,2,17]
  1. 对每个智能体：act()（解码动作，生成命令）→ upkeep()（加点出装）
  2. 重复 frameskip=4 次：tick()；累加本步事件（金币、对英雄伤害、承伤及来源分类）
  3. 绳与判负；奖励；终止/截断；局末统计
  4. 结束的局用新种子 reset（jnp.where 选择新旧状态）
  5. observe()
```

整段 `jit`；四帧用 `lax.fori_loop` 或展开。

### 7.2 控制流原则

- 不用 Python 分支，用掩码：所有局、所有槽位都算，最后 `where` 选择。技能按“8 个技能各算一遍再按施法者选择”的方式写，代价可接受。
- 成对运算（索敌、推挤、技能命中）用 `[E,U,U]` 或 `[E,K,U]` 的距离矩阵；`U=112` 时一帧约 1.25 万对/局，在 GPU 上便宜。
- 原版里“先到先得”的顺序语义（同帧多次加 buff、护盾吸收、击杀归属）按原版的遍历顺序（实体号升序，即 `eid`）做稳定排序后用前缀和处理。

### 7.3 伤害结算的并行化

原版是一个顺序循环，处理中追加的反伤也在同一循环里。GPU 版：

1. 第一轮：本帧所有事件并行算出减伤后的数值（只依赖来源与目标的属性，帧内不变）。
2. 按 `(dst, 原版顺序)` 稳定排序；对每个目标做前缀和：依次扣护盾、判断圣辉护符在第几个事件触发、判断第几个事件致死（之后的事件作废）。
3. 致死事件决定击杀者，执行 `die` 的全部结算。
4. 第二轮：第一轮产生的反伤（`thorns`，带 `proc` 标志，不再触发任何东西）按同样方法结算。

这与原版的结果在“同一帧同一目标多次受击”时一致；跨目标的顺序依赖（例如吸血回给一个本帧也在挨打的来源）存在细微差别，放进对拍容差。

## 8. 接口（与现有环境兼容）

### 8.1 Python API

新包 `python/moongpu/`，两层：

| 层 | 形态 | 用途 |
| --- | --- | --- |
| 函数式 | `params = make_params(...)`；`state = reset(key, params, E)`；`state, out = step(state, actions, params)` | 整个 PPO 循环 jit 在 GPU 上 |
| 兼容层 | `GpuMoonEnv(num_envs, preset="1v1", seats=..., reward=..., frameskip=4, max_minutes=30, leash=1500, waves=0b010, fog=True, swap_sides=True, seed=1)`，提供 `reset(seed)`、`step(actions)`、`observations`、`action_masks`、`rewards`、`stats`、`stat_names`、`info["episode_rows"]`、`num_agents`、`action_dims` | 与 `moonrl.MoonEnv` 同名同义，现有 `train_ppo.py` 与 `evaluate.py` 改一行即可用；数组可经 DLPack 零拷贝给 torch |

预设：`1v1`（智能体隙对 **自对弈对手** 磐）、`selfplay`（两侧都是智能体，`num_agents = 2E`）。GPU 版没有机器人，`1v1` 的对手由训练脚本提供的策略控制（见 9）。

### 8.2 观测（1352，float32，逐项照搬 `src/rl/env.zig` `observe`）

| 块 | 偏移 × 宽 | 实施要点 |
| --- | --- | --- |
| 自身 | 0 × 96 | 顺序、归一化常数、填 0 的位置与原版一致；16 向可走距离：每 50 单位一检，最多 800，用含建筑的 `walkable` |
| 全局 | 96 × 16 | 三路 `lane_open`：上下路恒为假；`laneFor` 让红方看到的上下路互换（1v1 中无影响） |
| 英雄 | 112 × 10×16 | 10 席：己方 5 席再敌方 5 席；空席 `在场 = 0`、其余按原版（不可见则坐标、血量为 0）；空席英雄 `alive = 0`、等级 1、`respawn = 0`、经济 500 |
| 建筑 | 272 × 30×4 | 每队 15 个，顺序 = `map.towers`（11 座）+ 三路兵营 + 水晶。上下路 6 座塔、2 座兵营不参与模拟，按常量填：存活 1、血量 1、可受击 = 原版规则（外塔恒真，其余假）、正在打我 0 |
| 实体 | 392 × 24×40 | 2000 范围内最近 24 个可见单位（不含自己），距离升序，距离相同时按 `eid` 升序；每个 40 维照搬（速度用 `(pos−prev)/dt`） |

坐标都换算到己方坐标系：红方 `p → (14800−x, 14800−y)`，方向向量取反。

### 8.3 动作与掩码（逐项照搬 `act` 与 `observe` 末尾）

- 动作 `[类型 12, 方向 16, 距离 3, 目标 25]`；方向在己方坐标系，红方取反；落点 = 位置 + 方向×{150, 400, 800}，夹在地图内，再四舍五入到 1/8 单位（`codec.packPos`，与回放精度一致）。
- 目标 k = 本步观测实体表第 k 个；可瞄准时施法瞄准目标位置，否则用方向×距离。
- 掩码 37 = 类型 12 + 目标 25，规则见 `observe` 末尾与 `slotReady`（隙 R 画线期间 R 可按、借壁蹲墙期间 E 可按、其他阶段技能全不可按）。死亡时只有 noop。
- 隙借壁蹲墙时，`move`/`attack` 命令触发立即弹出（`Game.command`），要照搬。

### 8.4 奖励与统计

`env.zig` `Reward` 的 11 项与默认权重、`stat_names` 17 项（return steps win kills deaths assists cs gold dealt taken minutes level off_lane forfeit taken_hero taken_tower taken_other）逐项照搬，`reward` 参数可改权重。“金币”只算击杀与补刀得到的（原版的 `gold` 事件），不含被动收入和全队分钱（全队分钱 `giveGold(..., null)` 不发事件）。

### 8.5 权重互迁

- 现有策略 `python/moonrl/policy.py`：MLP 1352 → 256 → 256（ReLU），策略头输出 12+16+3+25 = 56 个 logit，价值头 1；类型与目标头用掩码；某类型用不到的头不计入 log-prob 与熵（`_USES` 表）。
- 交付 `python/moongpu/convert.py`：torch `model.pt` ↔ JAX（Flax/Equinox）参数，双向；验收：同一批观测两边 logit 最大差 ≤ 1e-5。
- 训练时奖励归一化（`RewardScale`）与 `train_ppo.py` 同法，便于把超参搬过来。

## 9. 自对弈训练方案

| 项 | 方案 |
| --- | --- |
| 对局组合 | 每局随机：隙 对 磐（双向，各 40%），隙 镜像、磐 镜像（各 10%）；换边随机 |
| 网络 | 一个共享网络控制两名英雄（观测里有英雄种类）；或隙、磐各一个。先做共享，效果差再拆 |
| 对手池 | 50% 最新参数；30% 历史快照（每 N 次更新存一个，保留最近 20 个）；20% 固定锚点：模仿机器人隙与机器人磐得到的 BC 模型（`bc.py --agent-hero ash/warden`），以及当前最好 PPO 模型（0.45） |
| 学习样本 | 只用“最新参数”一方的轨迹；两方都是最新时两方都用 |
| 起点 | 从现有 BC 或 PPO 模型初始化，前期加 KL 约束（沿用 `--kl-ref 0.05`）防止遗忘 |
| 冷启动 | 绳（1500）与判负照搬；默认奖励里的补刀金币、经验、对英雄伤害就是塑形；仍不收敛时加“靠近己方小兵前沿”的小奖励，并在报告里注明 |
| 选模 | 每 2 亿步左右把模型拷回 CPU 环境，用 `moonrl.evaluate` 固定 200 局打机器人（CPU 版 `.so` 可在 GPU 机器的 CPU 上跑）；以 CPU 胜率选模，不以自对弈 Elo 选模 |
| 记录 | 每次训练一行 `python/experiments.jsonl`，字段沿用现有格式，另加 `sim: "gpu"`、GPU 型号、每秒步数 |

## 10. 对拍测试

### 10.1 需要先在 Zig 侧补的工具（由实施方完成，代码量小）

| 工具 | 内容 |
| --- | --- |
| `zig build rl-export` | 导出静态数据为 `.npz`：地形可走格、墙格、最近可走格表、草丛与高地格、中路路点、建筑坐标与半径、`data.zig` 全部数值表（英雄、技能、装备、小兵、建筑、`data.ash` 常量） |
| 状态桥 `src/rl/bridge.zig` + C ABI `moon_export_state` | 把一局 CPU 对局的当前状态按第 6 节布局写进调用方的缓冲（含 `eid`、代数）；GPU 版提供 `import_state` 读入 |
| 对拍驱动 `zig build rl-parity -- <场景>` | 在 sandbox 局里按脚本摆单位、下命令、逐帧导出被关注的字段；同一脚本给 GPU 版跑 |
| 暴击开关 | 两边都能强制暴击率为 0 或 1，用于确定性对拍 |

改 `src/sim` 以外的文件即可，不改模拟规则；改完后 `zig build check -Doptimize=fast` 要过，`zig build simbench -- 1 1 verify` 的摘要不能变（当前 `3c431b5088efd864`）。

### 10.2 四层对拍

| 层 | 方法 | 通过标准 |
| --- | --- | --- |
| P1 规则单测 | 每条规则一个脚本场景（约 40 个）：如“磐 Q 打 3 个远程兵”“塔连击 4 发”“隙 R 三段”“圣辉护符触发”“兵营复燃”“小兵集火评分”。两边从同一初始状态逐帧比 | 伤害事件（来源、目标、类型）完全一致；数值相对误差 ≤ 1e-4；冷却、buff 剩余时间误差 ≤ 1 帧；击杀与归属一致；金币经验误差 ≤ 0.01 |
| P2 观测掩码 | 从 CPU 1v1 真实对局（随机策略 + 现有 PPO 模型）采 1 万个状态，导出 → GPU `observe` → 与 CPU 观测逐维比 | 掩码 100% 一致；观测最大绝对误差 ≤ 1e-4（实体表距离并列导致的换位单独统计，≤ 0.1%） |
| P3 短程滚动 | 从上面 5000 个状态出发，两边喂同一串动作 1 秒（30 帧，约 7 步） | 伤害事件集合一致的样本 ≥ 99%；击杀一致 ≥ 99.5%；冷却 ≤ 1 帧；生命误差 ≤ 1 + 0.1%；**不在身体接触中**的单位位置误差 ≤ 5 单位；按规则类别出报告 |
| P4 长程统计 | 同一对固定策略（现有 PPO 隙 与 BC 磐）各跑 2000 局完整对局：CPU 用自对弈配置（1.1 节），GPU 用 `selfplay` | 胜率差 ≤ 0.05；局长中位数、10 分钟补刀、10 分钟金币、外塔倒塌时间、每局击杀数，差异各 ≤ 10%（击杀 ≤ 15%） |

P1–P3 写成 pytest（`python/moongpu/tests/`），P4 是一个脚本加报告。CPU 模拟器以后改规则时，重跑 P1–P4 即可知道 GPU 版是否需要跟改。

## 11. 里程碑与验收

| 里程碑 | 工期 | 内容 | 验收 |
| --- | --- | --- | --- |
| M0 桥接 | 2 天 | 跑通现有环境与评测；`rl-export`、状态桥、对拍驱动；JAX 侧载入静态数据与导出状态 | 导出 1000 个 CPU 状态并在 Python 里载入；`zig build check -Doptimize=fast` 通过、verify 摘要不变 |
| M1 核心规则 | 4–5 天 | 单位表、出兵、小兵、塔、普攻、追踪弹、伤害管线、死亡结算、经济经验、复活回城闪现泉水、建筑链与复燃、胜负、自动加点出装、药水；磐全部技能；直线移动与推挤 | P1 中与隙无关的场景全部通过；P2 通过（隙相关维度除外） |
| M2 隙、视野与环境外壳 | 3 天 | 隙全部技能；迷雾、草丛、高地；绳与判负；奖励；局末统计；换边 | P1 全部通过；P2 全部通过；P3 达标 |
| M3 性能与接口 | 2 天 | 兼容层 `GpuMoonEnv`；权重互转；性能调优 | 吞吐见下表；P4 达标；现有 0.45 模型在 GPU 自对弈与 CPU 自对弈（对同一 BC 磐）胜率差 ≤ 0.05 |
| M4 自对弈训练 | 3–5 天 | 第 9 节方案；超参扫描 | 见下表“训练” |

吞吐（单张 A100 80GB 或 RTX 4090，frameskip 4，1v1 两名智能体都计数）：

| 配置 | 目标 | 最低 | 对照 |
| --- | --- | --- | --- |
| 环境本身（随机动作，3.2 万局） | ≥ 200 万智能体步/秒 | 100 万 | CPU M2 8 核 3.48 万 |
| 端到端 PPO（MLP 256×2，同卡推理与更新） | ≥ 50 万智能体步/秒 | 25 万 | CPU 训练约 2.8 万（含 numpy 推理） |
| 编译时间（首次 jit） | ≤ 3 分钟 | — | — |

训练（全部在 **CPU 原版** 1v1、固定 200 局、种子 1000003、平局记 0.5 下测）：

| 指标 | 目标 | 最低 | 当前 |
| --- | --- | --- | --- |
| 隙（智能体）对 机器人磐 | ≥ 0.60 | ≥ 0.50 | 0.45 |
| 磐（智能体）对 机器人磐（`evaluate(policy, agent_hero="warden")`） | ≥ 0.60 | ≥ 0.50 | 0.44 |
| 达到最低线的墙钟时间 | ≤ 12 小时 | ≤ 24 小时 | — |
| 绳判负率 | ≤ 2% | ≤ 5% | 见 `eval.json` 的 `forfeit` |

交付物：`python/moongpu/`（模拟器、兼容层、转换脚本、训练脚本）、`python/moongpu/tests/`（P1–P3）、P4 报告、Zig 侧三个工具、本文件按实测更新（吞吐、对拍结果、训练结果）、`experiments.jsonl` 记录。

## 12. 风险

| 风险 | 可能性 | 对策 |
| --- | --- | --- |
| CPU 模拟器还在快速迭代（每天都有提交），GPU 版落后 | 高 | 锁定基线提交 `2034c43`；第 4 节每条规则写明源函数；对拍套件当回归测试，CPU 改规则后重跑 |
| 简化移动被策略利用（贴墙卡住小兵、直线绕不开障碍） | 中 | 中路开阔、动作距离短；视线不通时走路点；P4 和 M3 的胜率差兜底；必要时补 `glide` 或在中路预计算流场 |
| 自对弈不认识机器人的打法，回 CPU 打机器人反而变差 | 中 | 对手池常驻 BC 机器人克隆；以 CPU 胜率选模（第 9 节） |
| 从零自对弈前期乱逛、学不到补刀 | 中 | 用现有 BC/PPO 初始化 + KL；绳；补刀金币与经验奖励已在默认奖励里；必要时加前沿塑形奖励 |
| 顺序语义（同帧事件顺序、实体号平局、随机数）造成细小偏差 | 高（但影响小） | 对拍只要求统计一致；P1 用暴击开关去掉随机性 |
| 第一版没有野怪，CPU 1v1 里有 | 低 | 绳 1500 内只有鸡营边缘；CPU 版加 `camps:false` 开关评测 A/B（需给 `Game.Options` 加一个字段，由我们或实施方加）；差距明显再把鸡营移植过来（`jungle.zig`，约 200 行） |
| 槽位溢出（小兵、投射物、事件） | 低 | 容量按 CPU 统计最大值的 2 倍；溢出计数进统计、测试断言为 0 |
| JAX 掩码式控制流太慢，达不到吞吐 | 中 | 先剖析；热点系统（推挤、索敌、伤害结算）可改写成 Pallas/Triton 或 NVIDIA Warp 内核；`U` 与 `D` 可收紧 |
| 浮点不逐位一致，GPU 局不能当回放 | 确定 | 需要看对局时，把同一策略放回 CPU 版录制（`evaluate --record`） |

## 13. 附：要读的源文件

| 文件 | 行数 | 为什么读 |
| --- | --- | --- |
| `src/sim/game.zig` | 691 | 帧顺序、出兵、命令、英雄系统、经济、视野入口 |
| `src/sim/combat.zig` | 680 | 属性、普攻、塔伤害、投射物、Buff、泉水、伤害管线、死亡 |
| `src/sim/abilities.zig` | 220 | 加点、施法、前摇、四类技能、`strike`/`circle` |
| `src/sim/kits.zig` | 148 | 磐的裂痕、碎身，`intercept`，`displace` |
| `src/sim/kit_ash.zig` | 310 | 隙全部机制 |
| `src/sim/ai.zig` | 607 | 只读 `minionSystem`、`minionTarget`、`towerSystem`、`upkeep`、`buyNext` |
| `src/sim/movement.zig` | 245 | `slide`、`separate`、`dashTo` |
| `src/sim/data.zig` | 373 | 全部数值 |
| `src/sim/components.zig` | 288 | 组件字段、`Buffs.add` 语义 |
| `src/sim/map.zig` | 753 | 中路路点、建筑坐标、`Nav.walkable`/`snap`/`los`、`wall` |
| `src/sim/sight.zig` | 164 | 视野半径、`inSight`（按 1 米格中心判定） |
| `src/sim/terrain.zig` | 358 | `brushAt`、`plateau` |
| `src/sim/shop.zig` | 87 | 价格、买卖、药水 |
| `src/rl/env.zig` | 958 | 观测、动作、掩码、奖励、绳、统计：**接口的唯一权威** |
| `python/moonrl/` | — | 向量环境、策略网络、评测协议 |
