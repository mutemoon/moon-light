# 工程决策、不变量与平台妥协

源码内禁止注释（仅 `lint:ok` 豁免行保留裸 `// lint:ok`）。所有非显式约定、跨端绕过、镜像约束与折中方案集中记于此。

## 1. 构建、打包与更新（`build.zig`, `forge.zig`, `update.zig`, `c.h`）
| 主题 | 决策 / 不变量 / 绕过 |
| --- | --- |
| Windows 零外部库链接 | `build.zig` 不链接 GLFW/Vulkan `.lib`：`src/win/window.zig` 自实现 GLFW 子集，`src/win/vulkan.zig` 运行时加载 `vulkan-1.dll` 经跳表 `table` 分发（缺符号直接加名）。仅暂存 Vulkan 头文件以隔离宿主头文件 |
| MoltenVK 扩展 | `src/c.h` 必须定义 `VK_ENABLE_BETA_EXTENSIONS` 以暴露 `VK_KHR_portability_subset`；`gfx/vk.zig` 按能力开启枚举与子集扩展；`gfx/device.zig` 开启 comparison sampler 特性位 |
| 发行包自雕刻（`-Dforge=true`） | 发行包不附带网格 `.bin`；首次启动由 `forge.zig` 后台线程现雕并按 `asset_key` 摘要缓存于用户目录 |
| Windows 热替换更新 | `update.zig` 用 `release.pub` 验签清单后以 rename 替换正在运行的 exe（不用 `std` 默认删除锁访问位）；任一步失败全部回滚；同内容路径改用拷贝而非移动 |
| Studio 微 DLL 热重载 | `zig build part -Dpart=<name>` 仅编译单部件 Debug DLL（`math_only_kit.zig` 剥离 Vulkan/`c.h`/UI），经 `extern struct` ABI（`plugin_abi.zig`）调用 ReleaseFast `studio-runner` 内的 `HostBvhApi`/`HostEmitApi` 与 `.zig-cache/studio_snap/` 缓存 |
| 双端代码生成 | `zig build proto` 由 `net/gen_ts.zig` + `net/gen_site.zig` 生成 `web/proto/gen.ts`、`web/site/src/{game.ts,palette.css}` 与 `argon2.wasm`；`style_glsl.zig` 生成 `style.glsl`/`style_ui.glsl` |

## 2. 平台、输入与网络套接字（`src/win/`, `mac_ime.zig`, `keyinput.zig`, `cursor.zig`, `udp.zig`）
| 主题 | 决策 / 不变量 / 绕过 |
| --- | --- |
| 中文输入法隔离 | `mac_ime.zig`（Cocoa `NSTextInputContext` / `interpretKeyEvents:`）与 `win/window.zig`（IMM / `WM_CHAR`）仅在文本框聚焦时开 IME，失焦立刻清组合态，防 QWER 技能键呼出候选框 |
| 技能键与加点判定 | `keyinput.zig` 仅在按下帧采样 `Ctrl/Cmd` 并触发动作（释放与长按重复不施法；长按重复仅允许 Backspace 删字），确保 `Ctrl+技能` 只升级不误放 |
| Win32 窗口细节 | `win/window.zig` 无控制台时把 stderr 重定向至 `%TEMP%\moon-light.log`；拦截 `WM_SYSKEYUP` 防 Alt 激活菜单；`WM_GETMINMAXINFO` 放开窗口尺寸上限给出图图集；支持 Per-Monitor v2 DPI；剪贴板 `GlobalAlloc` 交出 UTF-16 所有权；`waitEvents` 上限 20ms 保后台心跳 |
| 硬件指针无延迟 | `cursor.zig` 启动时把木雕 SDF 指针光栅为 OS 硬件光标，仅焦点/悬停/槽位变化调 GLFW（零交换链与 DWM 延迟）；边缘 1px 渐隐防光晕切边，箭头尖偏置 `(+2,+2)` 留出描边空间 |
| UDP 平台分支 | Zig 0.17.1 在 Windows 的 `std.Io` 接收不支持超时，`udp.zig` 走 `win/udp.zig` 非阻塞 Winsock；忽略对端消失触发的 `WSAECONNRESET`，短等待向上取整防空转 |

## 3. 模拟层与确定性（`src/sim/`, `ecs.zig`）
| 主题 | 决策 / 不变量 / 绕过 |
| --- | --- |
| 坐标与镜像对称 | 1m = 100 模拟单位；地图 14000×14000（`navgrid.dat` 295×296 @ 0.5m，`terrain.zig` 0.25m 场，`MAP=148.0m`）。180° 旋转对称交换基地与上下路；`terrain.zig` 用奇函数抖动、`detour.zig` 对红方半转 A* 邻居平局序以保双方绝对公平 |
| 快照与哈希不可变律 | **`Game` 字段顺序不可调换**（`save`/`load` 与 `hash.of` 按字段顺序）；`ecs.zig` 永不重分配且以 `kill()` 延迟到 `flush()` 销毁（swap 删除）；`hash.zig` 跳过 `path[len..]`、`undo[undo_n..]`、`StatusEffect.list` 等复用尾部未定义区 |
| 寻路与零推挤避让 | `map.zig` 一次 `ensure` 预建行/列 open 位图与地标下界，`asm` 屏障固定线程局部 scratch；单位永不互相推挤，行进者靠 `detour.zig` SIMD-8 盒筛 + 25 单位格小窗 A* 绕行（不绕同向友军），失败退避 0.8s |
| 伤害、视野与 CC 规则 | 技能不伤建筑（`abilities.zig`）；`effect.zig` CC 按枚举升序决胜、同级取最长剩余时间，弱效果不可覆盖缩短强效果；自施缴械（如盖伦 E）不作受控；`dash_slot=254` 表示强制击退；河道目标永不受高地掩护（`wards.zig`）；`sight.inSight` 与 `paint` 须逐格中心全等 |
| 数值与技能妥协 | `data.zig` 小兵沿用 `SRU_Order*` 数值与原型经济待自定；`windup` 必须等于对应 `clips_*.zig` 命中帧；`kit_riven` E 禁穿墙且 Q3 9 tick（0.30s）对齐 `q3_windup`；`kit_aatrox` 在起手前锁 Q 朝向防 E 偏移；`kit_fiora` 以 `crit_mult=1.5` 近似 150%+30% AD、E 首击减速在 `modifyBasicAttack` 递减 `2->1` 后由 `onBasicAttack` 触发、破绽半角约 `48.7°`（宽容匹配 90° 象限与 0.72 rad 视觉标）；`ezreal` Q 附带视觉弹道触发 `.zon` 而真弹道保 `flags.basic` |

## 4. 联机协议与控制面（`src/net/`, `web/proto/`）
| 主题 | 决策 / 不变量 / 绕过 |
| --- | --- |
| 线格式定点与指纹 | `net/codec.zig` 禁裸浮点（编译期报错），坐标定点 1/8 单位（0..16384）；`fingerprint` 校验字段名/序/位宽；`wire.Connect` 与 `Grant` 头布局固定以便旧版客户端解出拒绝原因 |
| 复制、预测与裁剪 | `net/rep.zig` 裁定网络迷雾；服务端每 tick 量化抓帧，客户端 `Mirror` 永不自行 `tick` 且先应用事件再更新实体；静止零偏移必精确（防缓慢漂移），挥击 7.5 tick 归位，重生/闪现/回城视为跳变不插值；`predict.zig` 只预测己方行走；`replay.zig` 仅录人类操作且须先量化到线精度 |
| 控制面单一源 | `net/api.zig` 唯一声明控制面结构（同类型别名保留首个声明名；>53 位整数编译期报错防 JS 精度丢失）；`fleet.zig` 走独立线程无锁环形队列报心跳/战报；`gamed_main.zig` 从环境变量读 `fleet_key` 防进程列表泄露 |

## 5. 渲染、着色器与材质（`src/gfx/`, `shaders/`, `src/style.zig`, `src/matgen/`）
| 主题 | 决策 / 不变量 / 绕过 |
| --- | --- |
| 着色器常量镜像 | 颜色/材质/光照仅写 `style.zig`；`shaders/terrain.glsl` 镜像 `sim/terrain.zig` 的 `MAP=148.0`/`RES=592.0`/`WATER_Y=-0.32`；`paint.glsl` 镜像 `moon.map` 路点；`gfx/scene.zig` `extern struct` 布局须与顶点/片元着色器严格一致 |
| GPU 与驱动绕过 | `common.glsl` 禁止对零向量 `normalize`（桌面 GPU 出 `NaN`）；`noise.glsl` 用整数哈希并把输入吸附到 1/64（桌面编译器重排 `fract` 浮点乘积会撕裂格边） |
| 帧同步与图集策略 | `renderer.zig` 先等帧栅栏再轮询输入（消 FIFO 队列滞后与旧光标坐标）；每帧独立迷雾网格防读到在途覆写；字形图集只追加不覆写旧行；`raster_win.zig` 放大 4 倍（65 级无微调）光栅再降采样防 11px GDI 丢细笔画 |
| 建筑材质编码 | `down.frag` 泛光阈值 `1.85` 压住日照水泥不糊白；`skin.frag` 靠 `metal_override >= 0.48`（`.wood`/`.bough`）绕过防御塔 `y=3.28m` 领口发光检查，`.soot` 避开 `0.02..0.12` 踢脚 LED 带；`FAM_rock` 用 `v_mat.x` 区分废墟水泥/钢芯/基地墙/玄武岩；`tangent.w == 0` 走无切线传统法线 |
| `lint:ok` 豁免约定 | 仅 `vfx.zig`、`ui.zig`、`vfx_zon_kit.zig`、`vfx_zon_wall.zig` 中非颜色的四元数/参数字面量保留裸 `// lint:ok`，禁止在 `lint:ok` 后写说明文字 |

## 6. 程序化地图、雕刻与图集（`src/arch/`, `src/sculpt/`, `src/matgen/`, `src/scatter.zig`）
| 主题 | 决策 / 不变量 / 绕过 |
| --- | --- |
| CAD 碰撞安全边界 | `perimeter.zig` 内缘踢脚（-0.04m）与压顶（0.0m）严禁侵入可行走区，外墙面至少外退 `>= 0.28m`（`ruins.zig` 碎石外探 `<= 0.27m`）；`Zone A` 向内 2.5m 采样 `T.built` 保基底城墙永不破口；水平顶盖仅采 Trim Sheet 内部 `v=[0.22..0.78]` 防 mip 跨带渗色（`trim.zig` 各带留 4 纹素边距） |
| 地表与图集对齐 | `lunar_atlas.zig` 与 `ground.frag` 保证 `[0..148m]+3.5m` 内高度位移严格为 0、场地遮罩在出界前归零消接缝；外圈车辙仅向外侧绕避城墙与哨堡；`scatter.zig` 岩石高程对齐环形山外缘位移防浮空 |

## 7. 骨骼动画、特效与 Moon Studio（`src/rig.zig`, `src/clips_*.zig`, `src/vfx*.zig`, `studio/`）
| 主题 | 决策 / 不变量 / 绕过 |
| --- | --- |
| 骨骼空间与四元数翻面 | 游戏骨骼 `+x` 前 `+y` 上 `+z` 右（高 2 单位），正 `rz` 后仰/前摆；`clips_*.zig` 必须保证 `stance.weapon` 与 `gait.weapon` 的 `rz` 同号，否则慢走球面插值翻转；`anim.zig` 移动回正时保留 Riven Q3 落地砸地定格不被跑步态覆盖 |
| 特效贴图、壳体与 HUD | `vfxtex/motif.zig` 拖尾沿 `+x`（头在 `+1`），`atlas.zig` 清空单元边界防 mip 渗色；`vfx_mesh.zig` 中距受击锚定在 `[grip..tip]` 而非躯干；`hud_cc.zig` 要求所有 `CcKind` 至少 2 个中文字符（UTF-8 `>=6` 字节） |
| Studio 解剖约定 | 坐标系 `+Y` 上（脚底 0）、`+Z` 前、`+X` 左（`side=-1` 镜像须设 `flip_winding=true`）；`skull.basionY` 决定 C1 颈椎对接；`head.zig` 24->48 环劈分对齐 `body.zig` `neck_ring`；模块化 loft 管件单件只用一个 `pal_slot` 防 GPU 调色板插值彩带；`skin.laxity` 影响 L2 肌群下垂故需级联重建 `.muscle` |
| GPU 包覆与 Windows 兼容 | `render/gpu_wrap.zig` 按 `(part_mask,x,y,z)` 做 Morton Z 排序提 warp 局部性，并拆短指令缓冲规避 Windows 2 秒 TDR 超时；骨盆/大腿皮下包络求解暂留 CPU（`wrap.zig`）；`ref_stitch.zig` 因 Zig 0.17 Windows 未实现 `std.DynLib` 而调 `LoadLibraryW` 加载 `gdiplus.dll`，并用无压缩 Store 块写诊断 PNG 提速约 10 倍 |

## 8. 强化学习与音频（`src/rl/`, `src/audio/`）
| 主题 | 决策 / 不变量 / 绕过 |
| --- | --- |
| RL 录制与确定性 | 阵营缓冲区零拷贝由调用方持有；开录制时强制开迷雾并把坐标量化到 1/8 线精度，保证录屏与无录对局一致；`upkeep` 必须在 `tick` 前先加点再买装并记入指令流 |
| 音频编码与混音 | `adpcm.zig` 预归一化到 0.94 满幅并在 4 字节块头存 `(pred0, idx0, pad)` 消首样本/循环爆音；`bake.zig` 校验全技能配方与声学指纹零重复并挂 0.6..0.95 软限幅；`mixer.zig` 经无锁环通信，校验文件长度防旧包越界，声道满时抢占最轻单发声；`sound.zig` 严禁写模拟状态 |
