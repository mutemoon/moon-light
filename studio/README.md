# Moon Studio — Agent-Native 真五层解剖 + 因果雕刻工作台（路线 II）

100% 纯 Zig + Vulkan 1.3 第一性原理自研（零外部网格母版、零版权传染、零第三方 UI 库），直接复用主游戏原生 UI 系统（[ui_kit.zig](file:///d:/Users/admin/workspace/moon-light-zig/src/ui_kit.zig)）。

## 洁净分层架构（无环 DAG）
`core`（参数与拓扑基元） → `anatomy`（L1 骨 / L2 肌 / L3 脂 / L4 脉与因果溯源） → `skin`（L5 真皮与毛发） → `pipeline`（增量缓存 + 3D 因果引导网格 + 风格编译） → `render`（交互与离屏共享的统一 Vulkan 舞台 `Stage3D` + 游戏原生 `UiOverlay`） → `ui`（全参数面板与 8 步雕刻播放坞） → `app`（薄入口）。

## 全参数因果解剖链（Single Source of Truth）
- **人体测量学与全参数基线**（[params.zig](file:///d:/Users/admin/workspace/moon-light-zig/studio/src/core/params.zig)、[ansur2.zig](file:///d:/Users/admin/workspace/moon-light-zig/studio/src/core/ansur2.zig)）：编码 **ANSUR II**（Gordon et al., 2014, Public Domain）测量基线，提供 **47 项**可调程序化参数（全局 7 + 骨骼 12 + 肌肉 13 + 脂肪 10 + 皮肤 5），支持按脏阶段分步增量缓存与 L1–L3 懒算真皮加速。
- **L1 实体骨骼**（[bones/mod.zig](file:///d:/Users/admin/workspace/moon-light-zig/studio/src/anatomy/bones/mod.zig)）：84 组实体骨骼，全部响应骨骼粗壮度、肩宽、胸廓宽/深、骨盆宽/前倾、脊柱 S 曲、锁骨弧度、颅宽、下颌角、颈长与关节骨骺参数，实时重算 99 个 `OsteoAnchors` 皮质锚点。
- **L2 肌肉 + 白肌腱**（[muscles/mod.zig](file:///d:/Users/admin/workspace/moon-light-zig/studio/src/anatomy/muscles/mod.zig)）：244 块骨骼肌与头面表情肌（含帽状腱膜），基于重雕后的 L1 `OsteoAnchors` + 骨皮质 `PartBarrierBvh` 实时吸附起止点（均差 0.242mm、腱宽漂移 5.12%），并经三层 BVH 逐层贴服（`captureLayerSurface` / 收缩包裹）消除深浅层穿帮与浮空，配合 Mikkelsen 微肌纤维凹凸与羽状着色。
- **L3 肌膜自适应脂肪垫 + L4 浅静脉**（[tissues/mod.zig](file:///d:/Users/admin/workspace/moon-light-zig/studio/src/anatomy/tissues/mod.zig)）：16 组分区脂肪垫经 `TissueSurfaceSnapper` 实时采样新 L1 骨 + L2 肌外表面，沿浅筋膜法线抬升附着，自动跟随骨肌改型。
- **L5 物理弹性真皮包覆 + L7 风格编译**（[wrap.zig](file:///d:/Users/admin/workspace/moon-light-zig/studio/src/skin/wrap.zig)、[compiler.zig](file:///d:/Users/admin/workspace/moon-light-zig/studio/src/pipeline/compiler.zig)）：连通壳奇偶射线零穿透真皮膜（`max_penetration_mm = 0.000`）与二次元 3渲2 编译出口。
- **8 步因果雕刻过程可视化**（[trace.zig](file:///d:/Users/admin/workspace/moon-light-zig/studio/src/anatomy/trace.zig)、[overlay_gen.zig](file:///d:/Users/admin/workspace/moon-light-zig/studio/src/pipeline/overlay_gen.zig)）：打开顶栏「✦ 雕刻过程」开关后，可步进或自动播放 0–7 阶段，并用 3D 实心箭头直观呈现参数位移 → 骨标更新 → 肌起止吸附 → 肌表采样与脂肪法线抬升的上下游推导链。

- **极致并行与零卡顿异步架构**（[jobs.zig](file:///d:/Users/admin/workspace/moon-light-zig/studio/src/core/jobs.zig)、[async_worker.zig](file:///d:/Users/admin/workspace/moon-light-zig/studio/src/pipeline/async_worker.zig)、[gpu_wrap.zig](file:///d:/Users/admin/workspace/moon-light-zig/studio/src/render/gpu_wrap.zig)）：常驻无锁工作窃取线程池（自动均衡大小核）、分离骨/软组织 20 树并行 BVH、6 槽零重排局部 GPU 上传、异步后台 Latest-Wins 雕刻线程（拖拽滑块时 60fps 零阻塞实时 LOD1 预览，松手自动精炼至 LOD2 零穿透），并支持在右侧 HUD 一键切换 **多核 CPU / Vulkan 1.3 GPU Compute** 求解后端。

- **多 Agent 极致并行微 DLL 迭代引擎**（[plugin_abi.zig](file:///d:/Users/admin/workspace/moon-light-zig/studio/src/pipeline/plugin_abi.zig)、[snap_cache.zig](file:///d:/Users/admin/workspace/moon-light-zig/studio/src/pipeline/snap_cache.zig)、[runner_main.zig](file:///d:/Users/admin/workspace/moon-light-zig/studio/src/app/runner_main.zig)、[ref_stitch.zig](file:///d:/Users/admin/workspace/moon-light-zig/studio/src/render/ref_stitch.zig)）：`ReleaseFast` 常驻宿主 `studio-runner` 零部位源码依赖 + 单部位热加载微 DLL（零 Vulkan/c.h/UI 编译）+ 上游 L1/L2+BVH 原子二进制快照缓存（~22–60ms 热加载）+ `--ref=` 参考图自动左右并排拼图，将单轮改代码→编译→出图从 26–65s 压缩至 **2.3–3.2s**。

## 命令
```powershell
# 1. 多 Agent 单部位极速热加载迭代（2.3–3.2s/轮，14 个解耦模块 × 16 部位 --focus 特写 × 8 种全年龄/双风格预设）
zig build studio-host                                      # 首次构建一次 ReleaseFast 宿主
zig build part -Dpart=muscle_arm -- male --focus=elbow --quick --fast-img --ref=studio/refs/02_muscles/arm_hand/arm_forearm_6views.jpg
zig build part -Dpart=bone_skull -- male --fast-img --ref=studio/refs/01_skeleton/skull/skull_male_female_4views_details.jpg
zig build part -Dpart=skin -- anime --focus=head --lod=1 --fast-img --ref=studio/refs/06_surface_anime/head_face/anime_head_clay_vs_planar_blockout_3views.jpg
zig build part -Dpart=fat -- female --ref=studio/refs/03_fat_body_types/fat_pads/fat_pads_female_anatomy_front_back.jpg

# 2. 无头 Agent 诊断台（全量终审）
zig build studio-look -Doptimize=fast              # 默认二次元少女（全套诊断图 + metrics.json）
zig build studio-look -Doptimize=fast -- female    # ANSUR II 真实女性（162.9cm）
zig build studio-look -Doptimize=fast -- male      # ANSUR II 真实男性（180.0cm）
zig build studio-look -Doptimize=fast -- --process     # 8 步因果雕刻过程 2400×1200 全景图
zig build studio-look -Doptimize=fast -- --ui-preview  # 离屏渲染完整导演台 UI 预览图
zig build studio-look -Doptimize=fast -- --bench       # CPU 多线程 vs Vulkan GPU Compute 性能对比基准

# 3. 60fps 实时 Vulkan 导演台（复用游戏原生 UI）
zig build studio -Doptimize=fast
```

## 导演台常用操作（`zig build studio`）
- **左侧面板**：5 大选项卡（全局 / 骨骼 / 肌肉 / 脂肪 / 皮肤）47 项全参数实时调节，支持重置单页与手动触发全管线重雕
- **顶栏**：独立剥皮按钮（骨 / 肌 / 脂 / 脉 / 皮肤模式）、6 种视检着色模式，以及**「✦ 雕刻过程」主开关**
- **底部过程坞**（开启雕刻过程后）：8 阶段步进 / 播放速度 / 本步雕刻进度滑块 / 3D 因果示意线与透视叠加开关
- **右侧审计 HUD**：实时显示骨标位移、肌骨 BVH 吸附误差、脂肪肌/骨支撑计数、最近增量重建耗时与快捷聚焦视角
- **快捷键**：`Q/W/E/T/Y` 剥皮 · `O` 开关雕刻过程 · `G` 切预设 · `1–6` 切着色 · `P` 切站姿/A-Pose · `Space` 导出 `feedback.json` · 左键环绕 / 右键拖光源 / 滚轮缩放
