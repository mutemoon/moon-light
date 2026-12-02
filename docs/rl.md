# 强化学习环境

一批对局由原生线程池并行推进；Python 只读写 numpy 缓冲（零拷贝）。代码：`src/rl/env.zig`（批量环境）、`src/rl_capi.zig`（C ABI）、`python/moonrl`（向量环境）。 实验全记录：`docs/rl-experiments.md`。

## 命令
```
zig build rl                                   # zig-out/lib/libmoonrl.dylib
zig build rl -Dtarget=x86_64-linux-gnu -Dcpu=x86_64_v3 --prefix out   # Colab 用 .so（MOONRL_LIB 指向它）
zig build rl-bench -- 64 0 3000 4 5v5          # 不经 Python 的吞吐：envs threads steps frameskip preset
zig build rl-bench -- baseline 400 5v5         # 机器人隙坐在智能体位置的胜率（要超过的基线）
cd python && uv venv -p 3.12 .venv && uv pip install -p .venv/bin/python -e .
python/.venv/bin/python python/test_env.py     # 确定性（1 线程 = 8 线程逐位相同）、掩码、数值范围
python/.venv/bin/python python/bench.py --envs 64 --steps 12000   # 端到端吞吐（native/random/mlp/overlap）
```
跑分前用 `lockf /tmp/moba-bench.lock <命令>` 与其他跑分互斥，汇报时注明 `uptime` 负载。

## 规则
| 项 | 定 |
| --- | --- |
| 并行 | 一局一个 Env；工作线程按原子计数领局（P/E 核不均也不空等）；先自旋再睡眠 |
| 席位 | 10 席，每席 `agent`/`bot`/`none` + 英雄；预设 `5v5`（隙 + 4 磐 对 5 磐）、`1v1`（隙对磐中路，其余空席）、`selfplay` |
| 换边 | `swap_sides`：按种子随机换边；观测与动作都在己方坐标系（己方基地在左下），红方镜像 |
| 一步 | 应用动作 → 自动加点出装（`ai.upkeep`，同机器人）→ 推进 `frameskip` 帧（默认 4 = 133ms，7.5 次/秒） |
| 结束 | 胜负 = terminal；超过 `max_minutes`（默认 30）= truncation；同一步内自动重开，该行即新局首个观测 |
| 1v1 | 只出中路兵（`waves` 位掩码，存入回放头）；绳 `leash` 1500（15 米）：离中路中线超出（己方基地除外）每步 `off_lane` −0.02，连续 5 秒（`leash_grace`）判负 |
| 迷雾 | 默认开：只看得到 `g.seen` 为真的单位（与机器人同等信息）；`fog:false` 全开 |
| 确定 | 结果只取决于种子与动作序列，与线程数无关；智能体的落点取 1/8 单位（回放精度）；改 sim 后 `simbench -- 1 1 verify` 摘要须不变 |

## 动作（MultiDiscrete [12, 16, 3, 25]）
| 头 | 取值 |
| --- | --- |
| 类型 | noop · move · attack_move · attack · Q · W · E · R · blink · recall · stop · potion |
| 方向 | 16 个方向（己方坐标系） |
| 距离 | 150 / 400 / 800 |
| 目标 | 0 = 无；k = 实体表第 k 个（攻击目标；施法时有目标则瞄准目标，否则按方向×距离） |

掩码 `action_masks`（uint8，12 + 25）：类型（技能就绪、闪现冷却、有药、有可攻击目标；隙 R 连按与 E 弹出期间相应键可用）与目标（可攻击的敌方单位）。死亡时只有 noop。

## 观测（float32，1352）
| 块 | 偏移 × 宽 | 内容 |
| --- | --- | --- |
| 自身 | 0 × 96 | 血蓝盾、等级经验金币、坐标朝向、四技能冷却/就绪/等级、闪现回城复活、属性、隙阶段与落灰、buff、泉水草丛高地、药、16 向可走距离（借壁用） |
| 全局 | 96 × 16 | 时间、双方击杀与掉塔、兵营破否、下波兵倒计时、是否红方 |
| 英雄 | 112 × 10×16 | 己方 5 席再敌方 5 席：在场、可见、自己、存活、坐标、血量、等级、英雄、复活、经济（不可见则坐标血量为 0） |
| 建筑 | 272 × 30×4 | 双方 11 塔 + 3 兵营 + 水晶（固定顺序）：存活、血量、可受击、正在打我 |
| 实体 | 392 × 24×40 | 视野 2000 内最近 24 个可见单位：相对位置、阵营、种类、血量、可攻击、在打我、速度、射程攻击、控制、英雄施法与回城 |

## 奖励（每智能体每步，`reward` 可改权重）
| 项 | 默认 |
| --- | --- |
| 胜 / 负 | +10 / −10 |
| 击杀 / 阵亡 / 助攻 | +1 / −1 / +0.5 |
| 推掉敌方建筑 / 己方建筑被推 | +1 / −1（全队） |
| 补刀与击杀金币 | +0.002 每金（不含被动收入） |
| 经验 | +0.0005 每点 |
| 对敌方英雄伤害 / 承受伤害 | +0.001 / −0.0005 每点 |

局末写 `stats`：return steps win kills deaths assists cs gold dealt taken minutes level off_lane forfeit（`info["episode"]` 为均值）。

## 吞吐（M2 4P+4E，64 局，整局平均，2026-12-01，负载 5–9）
| 配置 | 智能体步/秒 | 帧/秒 |
| --- | --- | --- |
| 5v5，仅调用 | 32,900 | 131,500 |
| 5v5，numpy MLP 策略 | 28,300 | 113,300 |
| 1v1，仅调用 | 34,800 | 139,400 |
| 同时 simbench 8 线程全机器人局 | — | 156,000 |

单线程实测观测与动作每步约 5µs（一帧约 26µs）；瓶颈是 sim 本身。基线：机器人隙 5v5 胜率 0.27、1v1 胜率 0.025（只出中路兵；三路出兵时 0.07）（各 400 局）。

## 训练（python/train_ppo.py，torch CPU 单线程）
| 项 | 定 |
| --- | --- |
| 装 | `uv pip install -p python/.venv/bin/python -e 'python[train]'` |
| 跑 | `lockf /tmp/moba-bench.lock python/.venv/bin/python python/train_ppo.py --minutes 12 --eval-every 3e6 --tag T`；`--resume 目录 --stop-at 步` 续训 |
| 评测 | `moonrl.evaluate`：种子 1000003 的固定 200 局（1v1/5v5），平局记 0.5，与 rl-bench 基线同口径；训练时间不含评测。`--record 目录` 每局存回放（约 60KB），训练结束的评测自动存到 `runs/<id>/replays`；`zig build run -Doptimize=fast -- --replay 目录` 看；`rl-bench -- replay` 校验录制逐位重放 |
| 记录 | 每次一行 `python/experiments.jsonl`（配置、种子、步数、秒、止损原因、评测、里程碑）；曲线 `python/runs/<id>/curve.csv`；`plot.py [--tag T --metric cs\|win] [--table]`；`asha.py --grid JSON --seeds 2 --rungs 2e6,4e6 -- 参数` 逐轮砍半 |
| 路线 | 先模仿再强化：`bc.py --agent-hero H`（`teacher` 模式下机器人大脑每步决策、转译成动作并执行，在线学，约 100 秒）→ `train_ppo.py --init 模型 --kl-ref 0.2 --vf-warmup 10 --lr 1e-4 --ent 0.003`（默认奖励，30 分钟局） |
| 结果 | 隙 1v1 对机器人磐（基线 0.025）：模仿新机器人隙 → PPO+KL（ref=模仿）0.02 → 并行三轮，每轮 120 分钟、以上一轮最好者为初值与 KL 锚点（KL 0.05、lr 2e-4、ent 0.003）：0.45 → 0.80 → **0.86**（200 局 164 胜 15 平，累计约 2.4 亿步）；同法迁 5v5 0.39（基线 0.279）；磐镜像 1v1 0.44；lr 3e-4、KL≥0.1 都更差 |
| 坑 | 纯 PPO：默认奖励学会躲泉水，重罚挨打/阵亡则只求不死；PPO 接模仿不加 KL 会忘掉所学（0.21→0.03）；示范模式里 R 三段只转译第一段 |
