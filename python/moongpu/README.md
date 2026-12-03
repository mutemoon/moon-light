# 月境 GPU 训练模拟器（`moongpu`）

单文件 CUDA C++（`gpu/moongpu.cu`）向量化 1v1 中路自博弈模拟器，支持 **磐（`warden`）与 隙（`ash`）全套技能机制** 以及混合自对弈对阵（`matchup="mixed"`），与 CPU 版 `moonrl.MoonEnv` 对齐观测维度（`1624`）、动作掩码（`37`）、奖励（`11`）和回合统计（`17`）。支持 Windows 本地 NVIDIA GPU 与 Linux / Google Colab GPU（T4 / L4 / A100）按需编译，并通过 `__cuda_array_interface__` 向 PyTorch 零拷贝暴露显存张量。

## 目录结构

| 文件 | 作用 |
| --- | --- |
| `src/rl_export.zig` | `zig build rl-export`：从 Zig 模拟静态数据导出 `zig-out/rl/static.bin`（`969,160` 字节） |
| `src/rl/bridge.zig` | `BridgeState`（`42,992` 字节）与 `moon_export_state`，用于 CPU→GPU 状态镜像校验 |
| `gpu/moongpu_types.h` | Zig / CUDA / Python 共用 C ABI 结构体定义 |
| `gpu/moongpu.cu` | CUDA 模拟核心（磐 & 隙全套技能、`slide_sc` 建筑切线绕行、`sim_step_kernel` + `observe_kernel` + `EnvMasks` 位掩码） |
| `python/moongpu/_build.py` | 自动检测算力并用 `nvcc` 编译 `gpu/moongpu.dll` / `gpu/libmoongpu.so` |
| `python/moongpu/env.py` | `GpuMoonEnv` 封装（支持 `matchup="fixed"\|"mixed"`）与零拷贝 `gpu_arrays()` |
| `python/moongpu/test_parity.py` | T0–T5 单元测试与 P1/P2/P3 CPU/GPU 一致性验证 |
| `python/moongpu/parity_p4.py` | P4 长程对局统计对比脚本（CPU 自对弈 vs GPU 自对弈） |
| `python/moongpu/bench.py` | 纯显存（`device`）与回传主机（`--host`）吞吐基准（支持 `--hero` / `--matchup`） |
| `python/moongpu/train_gpu.py` | 基于 `gpu_arrays()` 零拷贝与 `moonrl.policy.Policy` 的 PyTorch CUDA 自对弈 PPO 训练脚本 |

## 前置准备与编译

### 1. 生成静态数据与 CPU 动态库（Zig 0.17）

```bash
zig build rl-export
zig build rl -Doptimize=fast   # 运行 CPU/GPU 一致性校验、P4 统计或 train_gpu CPU 评测时需要
```

### 2. 本地 Windows CUDA / Google Colab Linux

首次 `import moongpu` 或调用 `GpuMoonEnv(...)` 时会自动探测 `nvidia-smi` 计算能力并调用 `nvcc` 编译（可通过环境变量 `MOONGPU_ARCH=sm_75` 覆盖）。也可手动触发：

```powershell
# Windows PowerShell
python python/moongpu/_build.py --force --ptxas
$env:PYTHONPATH = "python"
python python/moongpu/test_parity.py
python python/moongpu/parity_p4.py --games 32 --hero ash --max-minutes 12
python -u python/moongpu/bench.py --envs 1024,4096,8192,16384,32768 --steps 100 --preset selfplay --matchup mixed
```

```bash
# Linux / Google Colab（需先有 zig-out/rl/static.bin，并在 PyTorch GPU 运行时下执行）
python3 python/moongpu/_build.py --force
PYTHONPATH=python python3 python/moongpu/bench.py --envs 1024,4096,8192,16384 --steps 100 --preset selfplay --matchup mixed
PYTHONPATH=python python3 python/moongpu/train_gpu.py --envs 4096 --matchup mixed --steps 50000000 --eval-games 100
```

## PyTorch 零拷贝与自对弈训练（`train_gpu.py`）

- `env.gpu_arrays()` 返回设备端 `__cuda_array_interface__` v3 视图（`observations`、`action_masks`、`actions`、`rewards`、`terminals`、`truncations`、`stats`），可直接传给 `torch.as_tensor(..., device="cuda")` 并配合 `env.step_device()` 运行全 GPU PPO 采样。
- `python/moongpu/train_gpu.py` 复用 `moonrl.policy.Policy`（与 `train_ppo.py` 同一 `model.pt` 权重格式，无需转换），支持：
  - `--matchup mixed`：40% 隙 vs 磐、40% 磐 vs 隙、10% 隙镜像、10% 磐镜像，且每局随机换边；
  - 对手池：`--pool-latest`、`--pool-hist`（历史快照环形缓冲区）、`--pool-anchor`（`--anchors` 固定锚点）；
  - GPU 端 `GpuRewardScale`、`--init` / `--kl-ref` 约束、定期调用 CPU `moonrl.evaluate.evaluate` 选模与 `python/experiments.jsonl` 记录（`sim: "gpu"`）。

注：本机测试环境未安装 PyTorch，`train_gpu.py` 已通过 `python -m py_compile` 语法检查，尚未在本地实际启动 PyTorch CUDA 训练。

## 已验证一致性与基准（GTX 1080 `sm_61`，CUDA 12.8）

### 一致性测试（`test_parity.py` & `parity_p4.py`）

- **T0 状态桥接**：8 环境 × `42,992` 字节 CPU→GPU 往返逐字节一致。
- **T1 / T4.1 观测与掩码（P2）**：磐 & 隙各自 6 个时间检查点 × 8 环境（共 96 组状态），`1624` 维观测最大误差 `<= 1e-4`，`37` 维动作掩码 `100%` 一致。
- **T2 / T4.2–T4.5 核心规则与英雄机制（P1）**：
  - 移动/补兵/闪现（`pos_diff=0.000223`）、5 秒回城传送（`pos_diff=0.000000`）、离路判负（`cpu step=93, gpu step=93`）、药水回血；
  - 磐 Q/W/E/R（`sunder` + 3s `reassemble`）；
  - 隙被动「落灰」层数、Q「开刃」重置与加速、W「回风」AOE 共用开刃、E「借壁」无墙拦截与上墙/提前弹出（`pos_diff=0.000000`）、R「过林」3 段插桩与 3 段滑砍（`hp/pos/cd diff=0.00000`）。
- **T5 短程滚动对拍（P3）**：64 个中后期状态（磐 + 隙各 32）同步滚动 7 步（28 帧），`med_hp=0.00000`、`p90_hp=0.00000`、`med_pos=26.54u`、`max_cd=0.00000`、击杀一致率 `100.0%`。
- **P4 长程统计（`parity_p4.py --games 32 --hero ash --max-minutes 12`）**：在确定性 numpy 启发式策略下，32 局自对弈 `seat0_win` CPU `0.500` vs GPU `0.500`（`+0.000`），中位时长 `12.001` vs `12.001`（`+0.000`），CS `34.09` vs `43.03`，金币 `3449.2` vs `4116.0`，`overflows=(0, 0, 0)`。

### 吞吐基准（M2 含磐+隙+平滑绕行，`preset="selfplay"`，`frameskip=4`，`agents = 2 * envs`）

同机 24 线程 CPU 基线（`zig build rl-bench -- 64 0 500 4 1v1`）：`154,689 agent_steps/s`（`618,754 ticks/s`）。

| 模式与阵容 | `envs` | `agents` | 吞吐 (`agent_steps/s`) | 模拟帧率 (`sim_frames/s`) | 估算显存 | 溢出 |
| --- | ---: | ---: | ---: | ---: | ---: | --- |
| `device:warden` | 1,024 | 2,048 | 258,122 | 516,245 | 54.9 MB | `(0, 0, 0)` |
| `device:warden` | 4,096 | 8,192 | 360,253 | 720,506 | 219.7 MB | `(0, 0, 0)` |
| `device:warden` | 8,192 | 16,384 | 350,947 | 701,894 | 439.4 MB | `(0, 0, 0)` |
| `device:warden` | 16,384 | 32,768 | 358,539 | 717,077 | 878.7 MB | `(0, 0, 0)` |
| `device:warden` | 32,768 | 65,536 | 373,337 | 746,674 | 1,757.4 MB | `(0, 0, 0)` |
| `device:mixed` | 1,024 | 2,048 | 296,917 | 593,834 | 54.9 MB | `(0, 0, 0)` |
| `device:mixed` | 4,096 | 8,192 | 387,737 | 775,473 | 219.7 MB | `(0, 0, 0)` |
| `device:mixed` | 8,192 | 16,384 | **393,719** | **787,438** | 439.4 MB | `(0, 0, 0)` |
| `device:mixed` | 16,384 | 32,768 | 371,736 | 743,472 | 878.7 MB | `(0, 0, 0)` |
| `device:mixed` | 32,768 | 65,536 | 377,886 | 755,772 | 1,757.4 MB | `(0, 0, 0)` |
| `host:mixed` | 1,024 | 2,048 | 218,165 | 436,330 | 54.9 MB | `(0, 0, 0)` |
| `host:mixed` | 4,096 | 8,192 | 311,623 | 623,247 | 219.7 MB | `(0, 0, 0)` |

在 `envs=8192` 的 `mixed` 混合自对弈下，单张 GTX 1080 达 **393,719 agent_steps/s**（**2.55x** 于同机 24 线程 CPU 基线）。

## 范围说明

- 已完整实现：`1v1` / `selfplay` 中路规则、磐（`warden`）与隙（`ash`）全套技能、混合对阵与随机换边、移动碰撞与建筑圆周滑行绕道、地形视野与高地草丛遮挡、商店出装与回城、1624 维观测与 37 维掩码、零拷贝训练脚本 `train_gpu.py`。
- 未包含项：其余 9 位英雄（按需后续扩展）与野怪营地（见 [gpu-sim.md](../../docs/gpu-sim.md) 第 12 节）；`src/sim/` 所有游戏规则与数值保持未修改。
