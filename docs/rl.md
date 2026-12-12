# 强化学习环境（月光 SOLO）

只保留零脚本机器人、零行为模仿、零先验干预的 **1v1 SOLO 纯稀疏胜负自博弈**（默认支持 `cross9` 九名上单英雄：`aatrox`/`riven`/`fiora`/`irelia`/`camille`/`darius`/`mordekaiser`/`volibear`/`sett`）。一批对局由原生线程池并行推进，Python 零拷贝读写 numpy 缓冲；策略效果直接录制 `.moonrep` 回放由人观看。

代码：`src/rl/env.zig`（批量环境）、`src/rl_capi.zig`（C ABI）、`python/moonrl/__init__.py`（`MoonEnv`）、`python/moonrl/policy_v2.py`（`PolicyV2`）、`python/train_solo.py`、`python/record_solo.py`、`python/bench_solo.py`。

## 命令
```
zig build rl                                   # zig-out/lib/libmoonrl.{dylib,so}
zig build rl -Dtarget=x86_64-linux-gnu -Dcpu=x86_64_v3 --prefix out   # Colab 用 .so（MOONRL_LIB 指向它）
zig build rl-bench -- 64 0 3000 4              # 不经 Python 的 SOLO 吞吐：envs threads steps frameskip
zig build rl-bench -- replay 4 1               # 录制随机动作 SOLO 回放并校验逐位重放
PYTHONPATH=python python3 python/test_env.py   # 确定性（1 线程 = 8 线程逐位相同）、掩码、纯稀疏奖励
PYTHONPATH=python python/.venv/bin/python python/bench_solo.py --preset local
PYTHONPATH=python python/.venv/bin/python python/train_solo.py --minutes 10 --tag solo
PYTHONPATH=python python/.venv/bin/python python/record_solo.py --ckpt <model.pt> --out replays/solo
zig build run -Doptimize=fast -- --replay replays/solo   # 亲自观看回放
```

## 规则
| 项 | 定 |
| --- | --- |
| 并行 | 一局一个 Env；工作线程按原子计数领局；先自旋再睡眠 |
| 对阵 | 仅 2 席：`cross9` 9 英雄随机跨英雄对局（`hero_pool_mask` 掩码，不含镜面）或固定席位；只出中路兵（`waves=0b010`） |
| 换边 | `swap_sides`：按种子随机换边；观测与动作都在己方坐标系（己方基地在左下），红方镜像 |
| 一步 | 应用动作 → 自动加点出装（`ai.upkeep`）→ 推进 `frameskip` 帧（默认 4 = 133ms，7.5 次/秒） |
| 胜负 | 先达成 `solo_kills` / `solo_towers` / `solo_cs` 或推掉基地为胜；超时（默认 8 分钟）= truncation |
| 护栏 | 中路绳 `leash` 1500（15 米）：离开中路中线（己方基地除外）连续 5 秒（`leash_grace`）判负（`leash_self_only=true` 时仅犯规方 `-1`，对方 `0`） |
| 迷雾 | 默认开（`fog=true`）；记录 `.moonrep` 需开迷雾，智能体落点取 1/8 单位精度保证回放逐位一致 |
| 确定 | 结果只取决于种子与动作序列，与线程数无关；改 sim 后 `simbench -- 1 1 verify` 与 `-- 8 0 - roster` 摘要须不变 |

## 纯稀疏奖励
每局仅在结束步给出胜负奖励：**胜 `+1.0` · 负 `-1.0` · 其余每步 `0.0`**。无过程奖励塑形，无先验 logit 偏置，无 KL 锚点约束，无自动审计。

## 动作（MultiDiscrete [12, 16, 3, 25]）
| 头 | 取值 |
| --- | --- |
| 类型 | noop · move · attack_move · attack · Q · W · E · R · blink · recall · stop · potion |
| 方向 | 16 个方向（己方坐标系） |
| 距离 | 150 / 400 / 800 |
| 目标 | 0 = 无；k = 实体表第 k 个（攻击目标；施法时有目标则瞄准目标，否则按方向×距离） |

掩码 `action_masks`（uint8，12 + 25）：合法动作类型（含技能就绪与 `kits.canCast` 目标门控、闪现/药水可用）与可见可攻击目标。死亡时仅 `noop`。

## 观测（float32，1808）
| 块 | 偏移 × 宽 | 内容 |
| --- | --- | --- |
| 自身 | 0 × 96 | 血蓝盾、等级经验金币、坐标朝向、技能冷却/就绪/等级、闪现回城复活、属性、buff、泉水草丛高地、药、16 向可走距离、锐雯/德莱厄斯/菲奥娜技能破绽状态与 `solo_cs` |
| 全局 | 96 × 16 | 时间、双方击杀与掉塔、兵线、下波兵倒计时、是否红方 |
| 英雄 | 112 × 10×24 | 己方 5 席再敌方 5 席：在场、可见、自己、存活、坐标、血量、等级、英雄 one-hot、复活、经济（不可见则坐标血量为 0） |
| 建筑 | 352 × 30×4 | 双方 11 塔 + 3 兵营 + 水晶（固定顺序）：存活、血量、可受击、正在打我 |
| 实体 | 472 × 24×48 | 视野 2000 内最近 24 个可见单位：相对位置、阵营、种类、血盾、可攻击、在打我、速度、射程攻击、控制、英雄施法与回城、己方标记/流血与不可选中 |
| 地形 | 1624 × 32 | 16 向草丛接近度（0–1，无阻挡首个草点）+ 16 向闪现穿墙落点可达性（500=1 / 400=0.5 / 不可=0） |
| 对战 | 1656 × 152 | 自身普攻冷却、敌方基础对战态 + 自身全英雄/装备/竞技圈与 16 维技能态 + 最近敌方全状态与 16 维技能态 + 最近 4 个敌方投射物 |

## 训练与回放（`python/train_solo.py` & `python/record_solo.py`）
| 项 | 定 |
| --- | --- |
| 模型 | `PolicyV2`：实体 Cross-Attention + GRU + 自回归指针头（约 39.7 万参数），零偏置均匀初始化 + 标准香农熵正则 |
| 算法 | Recurrent PPO + PFSP 历史快照池；按英雄分别做优势归一化 |
| 记录 | `python/experiments.jsonl`（每轮一行）；曲线 `python/runs/<id>/curve.csv`；`plot.py` 画曲线；`record_solo.py` 导出 `.moonrep` 供 `zig build run` 观看 |
| 部署 | `python/export_weights.py` → `duel.moonai`（fp16 约 3.85MB）；`src/rl/policy.zig` 纯 Zig SIMD 本地推理（`rl-bench -- policy-verify\|policy-bench`）；`src/rl/weights.zig` 通过 `ai-duel.json`+Ed25519 签名后台热更（`deploy/publish-ai.sh`）；首页「AI 单挑 1v1」或 `--duel [local\|PORT]` 直接进局 |
