# Moon Studio — 自研角色生成与审阅工具

纯 Zig + Vulkan 1.3，不依赖外部引擎、Blender 或第三方 UI 库（UI 复用主游戏 `src/ui_kit.zig`）。
用程序化解剖（骨 → 肌 → 脂/脉 → 四边面皮肤包覆）生成角色母版，再编译为不同渲染风格，日常靠无头出图与指标检查迭代。

## 开场（每个 session）
1. 读本文件与 [README.md](README.md)。一次只做**一个**方向；用户没指定时，按评分表报最低或最卡脖子的三项请用户选。
2. 动手前先看 `zig-out/studio/` 里的图和 `metrics.json`（过期就先跑 `zig build studio-look -Doptimize=fast`）。
3. 只读本次任务相关的 `studio/src/*.zig`，不改主游戏 `src/`（除非明确要做跨仓集成）。

## 目录与依赖
`studio/src/` 按 7 个单向目录分层：`core -> anatomy -> skin -> pipeline -> render -> ui -> app`（外加入口 `entry_{look,view}.zig` 和 `studio/shaders/`）。

| 目录 | 现状 | 未建 |
| --- | --- | --- |
| `core/` | ANSUR II 人体基准、`AnatomyParams`（47 参 / 8 预设含儿童与二次元男/萝莉）、脏阶段比对、四边面与细分、无锁线程池 `jobs.zig`、`bvh_host.zig` 零依赖插件转发 | 概念规范、三视图轮廓比对 |
| `anatomy/` | L1 并行骨骼与皮质锚点、分离骨/软组织 20 树并行 BVH、L2 五区三层 BVH 贴服肌肉（244 块）、L3 脂肪垫 `tissues/fat.zig`、L4 浅静脉 `tissues/veins.zig`、因果记录、贴地 IK | 全身 IK、FACS 动态表情与动作系统 |
| `skin/` | 流形四边面低模笼、24 线程并行 XPBD 零穿透真皮包覆（含 `GpuWrapHook`）、解耦头型/脸贴图/发片 | 2D 裁片布料、硬表面挂件、贴图烘焙 |
| `pipeline/` | 分阶段缓存、五层独立增量编译、异步后台工作线程、`plugin_abi.zig` 微 DLL 契约、`snap_cache.zig` 上游 L1/L2+BVH 原子二进制快照缓存、3渲2 编译 | 写实/欧美卡通/Live2D 出口、资产导出 |
| `render/` | 共用 Vulkan 舞台 `Stage3D`（6 槽局部上传）、可选 Vulkan 1.3 GPU Compute 皮肤求解器、`ref_stitch.zig` 参考图自动并排拼图与极速 PNG | — |
| `ui/`、`app/` | 参数面板、8 步雕刻回放、24核 CPU/GPU 切换、无头 `studio-look`（含 `--dump-snap`）、**常驻宿主 `studio-runner` + 单部位微 DLL 热加载** | 视口批注、时间轴 |

## 命令
```powershell
# A. 多 Agent 按部位极速并行迭代（单轮真改代码→编译→出图 2.3–3.2s，比全量快 9–20 倍！）
zig build studio-host                                       # 首次/改引擎时编一次 ReleaseFast 宿主（runner + look）
zig build part -Dpart=<部位> -- [预设] [--focus=特写] [--ref=参考图] [--quick] [--fast-img] [--lod=1|2] [--out=路径]
#   部位(14): bone_{skull,thorax,pelvis,arm,leg} | muscle_{head_neck,torso_front,torso_back,arm,leg} | fat | veins | skin | hair
#   特写(16): head|neck_shoulder|arm|elbow|wrist|hand|back|chest|abs|waist|pelvis|thigh|knee|calf|ankle|foot
#   预设(8) : anime | female | male | high_fat | elder | child | anime_male | anime_petite
#   示例    : zig build part -Dpart=skin -- anime --focus=head --lod=1 --fast-img --ref=studio/refs/06_surface_anime/head_face/anime_head_clay_vs_planar_blockout_3views.jpg

# B. 全量回归与交互审阅
zig build studio-look -Doptimize=fast                  # 默认二次元预设 → zig-out/studio/*.png + metrics.json
zig build studio-look -Doptimize=fast -- female        # ANSUR II 女性（162.9cm）；可换 male（180.0cm）或叠加 apose
zig build studio-look -Doptimize=fast -- --muscle=all  # 肌肉 6 格检查（共享单份骨骼 BVH）
zig build studio-look -Doptimize=fast -- --foot female # 下肢与足底 8 格检查（female|male|anime）
zig build studio-look -Doptimize=fast -- --neck female # 颅颈颌下 8 格检查（female|male|anime）
zig build studio-look -Doptimize=fast -- --glute        # 臀胯 8 格检查：背/侧/3/4/仰视，卡通在上 clay 在下（female|male|anime）
zig build studio-look -Doptimize=fast -- --landmarks --preset=female  # 颈肩骨标 + 颅骨测量 JSON；目标（女/男）：锁骨 14–15/15.5–17.5cm、后倾 22–30°、胸廓入口 7.6/8.4cm、颏前于胸骨切迹 2–4cm、SCM 正面角 70–76°；颅长 176/189、颅宽 137/145、颧宽 123/133、下颌角宽 90/100、眶 38×33.5/40×34、梨状孔 24×30/25×32 mm（骨 = ANSUR 皮肤尺寸 − 头皮）
zig build studio-look -Doptimize=fast -- --process     # 8 步雕刻过程图（sculpt_process.png）+ 审计 JSON
zig build studio-look -Doptimize=fast -- --ui-preview  # 离屏渲染界面帧（studio_ui*.png）与增量重建耗时
zig build studio-look -Doptimize=fast -- --bench       # CPU 多线程 vs Vulkan GPU Compute 全管线基准对比
zig build studio-build -Doptimize=fast                 # 只编译交互窗口，不启动
zig build studio -Doptimize=fast                       # 打开交互审阅窗口
```
输出文件：`bone_atlas.png`、`anatomy_layers.png`、`anatomy_closeup.png`、`muscle_atlas.png`、`muscle_morph.png`、`containment_check.png`、`skin_physics.png`、`turnaround.png`、`face_sheet.png`、`real_vs_anime.png`、`foot_sheet.png`、`neck_sheet.png`、`glute_sheet.png`、`sculpt_process.png`、`studio_ui*.png`、`metrics.json`。

## 铁律
1. 肉体必须走「解剖层 → 皮肤包覆」产出流形四边面；不靠无序 SDF 重拓扑，不导入外部网格。
2. 比例、骨标与肌肉起止以公开解剖数据（ANSUR II / Holzbaur / Ward）为准；风格化是母版上的连续参数变换，不手拍人体坐标。
3. 改造型先过 `clay`、`zebra`、`wire`、`silhouette` 和真男/真女预设；不许用 3渲2 平涂或代理法线盖掉底层塌陷。
4. 服装和配饰须独立于皮肤（布料走 2D 裁片求解，硬表面挂接骨标）；现有裸皮染色只是占位，不往肉体上硬捏衣褶。
5. 造型和体态不平均：重心偏移、发束粗细疏密、衣褶走向、左右肌肉高低不做机械镜像。
6. 外部生图/视频工具只允许用于前期概念和动作参考；几何、解剖、物理、烘焙和风格编译全部留在自研代码里。
7. 常规迭代走无头 `studio-look` + `metrics.json`；交互窗口只服务于审阅和调参，不往全功能编辑器方向堆功能。
8. 没跑完 `studio-build` + `studio-look` 并看过相关出图与 `metrics.json` 不算完成；`non_manifold_edges > 0`、`degenerate_quads > 0`、`max_penetration_mm > 0`、脸部阴影鬼影、穿模或滑步一律算不通过。

## 路线（按阶段推进，不并行铺摊）
1. **解剖与审阅工具（当前）**：修齐真实男女与二次元在 `clay/zebra/wire` 下的局部塌陷；补齐三视图轮廓比对、360° 脸光检鬼影、极限姿态体检。
2. **穿衣与双风格导出**：2D 裁片布料求解、分层发束、高低模与贴图烘焙；跑通二次元 3渲2 与写实两套可导出资产。
3. **力学动画与视听**：全身平衡 IK、FACS 表情、动态弧线与重心审阅、动作与特效/音效共轴。
4. **概念工具与其余风格**：概念四关校验、欧美卡通与 Live2D 分层导出、视口批注与时间轴。

## 收工
`zig build studio-build -Doptimize=fast` → `zig build studio-look -Doptimize=fast`（动解剖补 `-- female` 和 `-- male`）→ 看齐受影响的图与 `metrics.json` → 有新图或新数据时再更新评分 → 结论。

## 评分（2026-11-30）
0 没有 · 2 原型 · 4 可用 · 6 可上架 · 8 商业水准 · 10 标杆。据：测＝有数据 · 看＝看过图 · 无＝缺失。
推进后凭新图或新数据改分（一次最多 +2，从 0 起最多到 3，退步必扣），改分同时重算均值。

总均 **3.9**：概念与蓝图 0.5 · 解剖与造型 4.8 · 动画与视听 1.0 · 出口与工具 5.7

| 维度 | 分 | 据 | 现状与差距 |
| --- | --- | --- | --- |
| **概念与蓝图** | | | |
| 情绪板与构成校验 | 0.5 | 无 | 只有手写 `CharSpec` 和二次元色板；缺概念规范、明度/剪影校验与三视图比对 |
| **解剖与造型** | | | |
| 解剖真源（L1–L4） | 9.0 | 测 | 244 块三层 BVH 贴服肌肉（含头面表情肌/一体斜方肌/连续背阔胸腰筋膜/宽髂胫束/螺旋跟腱），真实肌纤维微法线与羽状走向；胸廓入口、锁骨、乳突宽与颈椎前倾已按骨标审计校准；颅骨按颅测量审计校准（颅长宽、颧宽、下颌角宽、眶形、梨状孔）；颅底（枕骨大孔前缘）仍偏低约 15mm，抬高须先重配颈部皮肤与肌肉；颈部肌群仍是分离细索（SCM 窄、深层有缝），颅骨侧面穹顶偏平、网格细于 ~2mm 出现高光噪点；缺深层手足细分肌与表情联动 |
| 皮肤包覆与拓扑（L5） | 7.0 | 测 | 纯流形四边面笼（含颏下环、颈肩衔接与 5 独立脚趾），全预设零穿透；缺低模烘焙与贴图导出 |
| 五官与头发 | 3.0 | 看 | 二次元脸型、虹膜视差与透发眉初成；真实预设五官简略，发束均匀像香蕉瓣，缺分组与碎发 |
| 服装与硬表面配饰 | 0.0 | 无 | 仅裸皮染色占位；无 2D 裁片布料与硬表面挂件 |
| **动画与视听** | | | |
| 生物力学与表演动画 | 2.0 | 测 | 有重心偏移站姿与腿部贴地 IK（无悬空）；缺全身 IK、表情系统、动作与时间轴 |
| 特效与音效联动 | 0.0 | 无 | 未接共享时间轴、特效与音效 |
| **出口与工具** | | | |
| 风格编译与导出 | 2.0 | 看 | 3渲2 有面部代理法线、Face SDF、彩色可变宽描边与天使环；写实/欧美卡通/Live2D 及标准资产导出均未建 |
| 无头审阅工具 | 7.5 | 测 | 14 套诊断图与自动审计覆盖解剖/拓扑/UI；缺 360° 脸光鬼影判定、三视图轮廓比对、极限姿体检 |
| 交互审阅窗口 | 7.5 | 测 | 复用 `ui_kit`；24 线程工作窃取 + 异步后台雕刻 + 6 槽局部上传 + 拖拽实时 LOD1→LOD2 精炼（全量 16.3s→756ms、改脂 0.6ms、LOD1 皮肤 66ms）+ 可选 Vulkan GPU Compute；缺视口批注与时间轴 |
