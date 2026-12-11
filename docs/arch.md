# 架构
```
style.zig ──gen──> style.glsl          sculpt/* ──build──> zig-out/assets.bin
sim/ (30Hz 确定性) ──events──> recipes.zig ──words──> vfx.zig ─┐
                   ──state──> view.zig / anim.zig ────────────┼─> gfx/renderer.zig
                              hud.zig / ui.zig ───────────────┘
app.zig = 一帧；main.zig = 交互入口；look.zig = 出图入口（固定步长、隐藏窗口）
```

| 文件 | 职责 |
| --- | --- |
| ecs.zig | 稀疏集，定容 2048，延迟销毁，代际句柄 |
| sim/types.zig | Entity、dt、team_size、Event、DamageEvent、Command、HeroPick；game.zig 再导出，系统直接引用它 |
| sim/game.zig | 调度、命令、事件、出兵、经济；`Options.sandbox` 给出图/测试；`save`/`load` 整局快照；`sealed` 挡住回放时屏幕下的命令 |
| sim/data.zig | 全部数值；`Ability.kind=.special` 走 kits |
| sim/hash.zig | 整局状态摘要（不含特效），回放与分叉检查 |
| net/bits.zig codec.zig replay.zig | 位流与编译期编解码；`fingerprint` 布局指纹；录制、重放校验、`Tape`+`Cursor` 播放。replay_view.zig app_replay.zig：游戏内回放，后台扫一遍每 15 秒存 `Game.save` 快照，跳转 = 读快照再补跑 |
| net/wire.zig host.zig client.zig | 加密包、服务端一局、客户端一席；无套接字无时钟 |
| net/rep.zig events.zig | 快照记录、差量、视野、`Mirror` 把帧写回普通 Game |
| online.zig lobby.zig | 控制面会话（请求线程 + WebSocket 线程，状态整份拷给 UI）；大厅界面与文字输入 |
| gamed_main.zig net_play.zig udp.zig | 真套接字两端，共用 udp；net/soak.zig 虚拟弱网 |
| net/api.zig gen_ts.zig | 控制面契约与 TS 生成；`web/proto/runtime.ts` 解释生成表 |
| sim/kits.zig kit_api.zig heroes/registry.zig | 编译期 VTable 调度、`comp.Hero.kit` 与 160 英雄模块注册（见 `ability-arch.md`、`heros/INDEX.md`） |
| sim/abilities.zig spellbook.zig effect.zig field.zig projectile.zig | 施法/多形态/偷取/变身、空间查询/治疗/护盾/位移/CC、场域池与多模式弹道（`tests_matrix.zig` 全量验证） |
| sim/combat.zig sight.zig ai.zig movement.zig map.zig shop.zig | 见文件头 |
| assets.zig | 资产枚举；顺序 = sculpt/main.zig 的 `sculpts`；其后是地形块 |
| skeleton.zig | 英雄 35 骨（含 8 片壳）；顶点格式；`pivots` 左右可不同；护盾/甲片锚点边界 |
| sculpt/anatomy.zig | 人形公共件；props.zig 月表建筑/小兵/废厂物件；wild.zig 自律野怪 |
| anim.zig | 每实体动作状态、步态、布料弹簧；小兵/塔/主核姿势 |
| gait.zig | 走路着地：步幅随速、着地脚不滑、骨盆随承重 |
| rig.zig | 姿势结构、Clip、四肢 IK、手持物朝向、壳片轨道、挂点输出 |
| metrics.zig | CPU 光栅化实测层级/大小/对称/细节，目标值在此 |
| sketch.zig + sculpt/sketch_*.zig | 剪影阶段，不进引擎 |
| clips_warden.zig recipes_warden.zig | 磐的全部关键姿势（命中时刻编译期校验）；按动作帧触发的特效 |
| vfx_zon_play.zig + vfx_zon_*.zig | `assets/vfx/*.zon` 播放器：play 对外入口；kit 状态池/调色 `Pal`/工具；beats 技能拍；live、unit 常驻与单位外观；proj、field、wall 弹道与场域 |
| gfx/renderer.zig | 资源、帧循环与各通道 draw；Vulkan 1.3，4xMSAA，HDR+bloom，1 阴影图；少动 |
| gfx/device.zig swapchain.zig | 实例、表面、物理/逻辑设备、校验层；交换链、HDR/MSAA/深度图、bloom 链尺寸 |
| gfx/pipelines.zig sync.zig | 着色器模块与各通道管线（`pipeline()` 描述符）；布局屏障、拷贝、视口 |
| gfx/text.zig src/win | 字形图集，raster_mac（CoreText）/ raster_win（GDI）；Windows：window.zig 用 Win32 实现所用的 GLFW 子集，vulkan.zig 运行时加载（缺符号就加名字），udp.zig 收发 |
| gfx/scene.zig | CPU 侧绘制列表（`Scene`）与镜像着色器输入的 extern 结构；renderer 再导出 |
| audio/cues.zig bake.zig | 每种声音的剪辑表；构建时剪成 sounds.bin；素材与许可 clips/。sound.zig 读事件发声（不写模拟）、mixer.zig、out.zig（AudioQueue / waveOut） |

## 渲染约定
- 绘制：`Builder.draw(asset, bones, look)`；静态物 `prop()` 用 1 骨。
- `Skinned`：inst(骨基址, 闪, 冻, 辉光) team(rgb, 损伤频率) hue(rgb, 损伤量)。
- 顶点 `mat`=金属/粗糙/AO/边缘，`bones.w`=材质族 `FAM_*`，`weights.w`=队色占比。
- 标尺：模拟单位 = LoL 单位（1 米 = 100 单位）。地图 14000×14000；英雄基础移速 325；小兵数值取自 SRU_Order* 配置。
- 渲染：模拟 y → 世界 -z；`view`/`vfx`/`recipes`/`anim` 在读入模拟量处除以 `map.unit_per_m`（100）换算为米；英雄高 2 米 × 1.36。
- 贴花 DK 枚举顺序 = decal.frag 的 kind；粒子 PK = particle.frag；图标 id = icons.zig。
- 上限：实例 4096、骨矩阵 16384、粒子 8192、光带 1024、贴花 2048、点光 16。

## 地图
**唯一源 `src/sim/moon.map`**（70×70 格文本，2 米/格，三层：terrain / height / props，外加 seed 与 lane）。只写左下半张，其余由转 180° 得到。改它即可，别处不写坐标。
| 文件 | 从网格得到什么 |
| --- | --- |
| sim/terrain.zig | 0.25 米场：墙距、水距、隐蔽场、地面高、墙高、建筑/岩区、路/铺地/废厂权重。边缘抖动是奇函数，保证公平 |
| sim/map.zig、detour.zig | 路点、塔、月心、泉、0.5 米导航格、JPS 寻路（只看地形与建筑）；被单位挡住才在 9 米窗口跑小 A* 接回路线 |
| sculpt/terrain.zig → terrain.bin | 墙体网格，12×12 块；只在网格变时重建（约 3s） |
| scatter.zig | 植被、草、物件（固定种子，启动时） |
| ground.vert/frag、decal.vert、ui.frag(mode 5) | 起伏地面、水面、贴地特效、小地图，同读 `terrain.glsl` |
- 高度只属于表现层：`view.gy(p)`；模拟仍是 2D。特效用 `vfx.at(p,h)` 自动贴地。
- 草丛：`Unit.brush`，`g.seen/aimable`；范围伤害不受影响。
- 视角：`view.side`；队色一律 `view.teamColor`，禁止 `style.team[队号]`。

## 预算
bench（fast）≤ 16.7ms；LOD 顶点：英雄 ≤60k、建筑 ≤25k、小兵 ≤10k、场景件 ≤3k；`assets.bin` ≤ 100MB（量化后目标 30MB）。打包用 `-Dforge=true`，不带网格：首次打开由 `forge.zig` 生成并缓存到用户目录，名带网格摘要。

## 已知限制
macOS 与 Windows（Win10+，`deploy/win.sh`）；720 虚拟高。决策/不变量/妥协见 [decisions.md](decisions.md)（源码禁注释）。
