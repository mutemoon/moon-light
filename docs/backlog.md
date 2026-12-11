# Backlog

每条 = 一个 session。格式：目标 ｜ 读 ｜ 完成标准。完成即删，发现即加。国风二次元 Studio 烘焙管线与三渲二英雄推进按里程碑执行。

## 英雄里程碑
- [x] **里程碑 ①（样板闭环）**：`docs/art.md`、`docs/heroes.md` 转国风二次元 + `studio/src/bake/` 烘焙管线 + `shaders/lit.glsl` 三渲二 + 样板 `warden`、`ash`、`aatrox` 全接 `sim/net/rl/ui/vfx/audio` 与 `look` 验收
- [x] **里程碑 ②（其余 8 英雄模拟接入）**：实现 `riven`、`fiora`、`irelia`、`camille`、`darius`、`mordekaiser`、`volibear`、`sett` 技能机制、`ai.zig`、`net/rep.zig`、`tests_*.zig` 与 `sim` 验证
- [x] **里程碑 ③（其余 8 英雄表现与资产）**：为剩余 8 位英雄制作 Studio 烘焙低模/武器/发型/服饰、动作剪辑、特效与选人卡片/图标
- [x] **里程碑 ④（全 11 英雄动作/特效/打击感深化）**：补齐全员 5 拍 3D 动作与武器朝向修复、专属步态起停/转向倾斜与回城动作、3D 单/双刃/踢腿拖尾丝带、队色动态真实判定预警、全技能瞄准预览（view_aim.zig）及全伤害类型打击停顿/暴击/建筑碎石反馈
- [x] **里程碑 ⑤（全 160 英雄可玩 UI、HUD 与场域表现闭环）**：实现 `hero_select.zig` 定位筛选/中英文搜索/9 槽快翻/40 格分页全览、训练场双端切英雄与木桩及实时 DPS、`hud_kits.zig` 全资源色条/状态胶囊/充能/偷取/变身提示、`view_aim.zig` 通用技能预览、`recipes.zig` 与 `view.zig` 场域/弹道拦截反弹/变身/召唤物统一表现
- [x] **里程碑 ⑥（曜石终端客户端 UI 重构）**：`shaders/ui_client.glsl` 45° 切角/遮罩/流光按钮、`client_ui.zig` 顶部导航/实景 3D 首页/160 英雄库（360° 拖拽+技能动作预演）、`client_draft.zig` 5v5 备战十席自选、保留局内林间 HUD
- [x] **里程碑 ⑦（数据驱动 `.zon` 特效架构 + 8 旗舰样板）**：三渲二墨底熔边壳/`curtain`/`tornado`/`beam`/`ring_band` + UV 流图扭曲 + 16 槽 LRU 动态纹理图集（429 层）+ 运行时多层组合 SDF（含 9 枚专属图腾）+ `assets/vfx/<hero>.zon` 热重载/3D 残影/常驻环绕与 `check-vfx` 校验，已接 `yasuo`/`ahri`/`mel`/`zed`/`viego`/`sylas`/`jayce`/`orianna`（共 46 张独特多层程序贴图）
- [x] **里程碑 ⑧（全 160 英雄专属程序化特效闭环）**：在 `src/vfxtex/emblems.zig` 扩充 10 枚专属图腾（共 31 原语）、支持 `vfx-check` 无锁单文件校验，并行产出全部剩余 141 位非核心英雄 `.zon`（全 `HeroKind[11..159]` 共 149 份文件 / 948 张独立多层程序贴图零重复指纹），夹紧全球技 `sim_r`/`sim_range` 上限并经 `look` 抽检与全套回归通过
- [x] **里程碑 ⑨（160 英雄模型、3D 动画与特效色彩对齐技能视频）**：基于 `docs/heros/*/*.webm` 校准全 160 英雄；保留 11 核心英雄不变，在 Studio 烘焙 9 套无武器/无发型模块化身体（GPU 8 槽调色板映射）+ 32 武器 + 30 发型头饰 + 20 骨骼动态配饰（`src/hero_look.zig`，`assets.bin` 134MB），新增 15 套动作组 + 35 招式剪辑 + 8 引导保持姿势及 `windup` 变速匹配（`src/clips_library.zig`/`src/hero_anim.zig`），扩充 `vfx_pal`（36 色）并修复亮色光束冷却与全 149 份 `.zon` 配色；过 `check-ui`/`check -Doptimize=fast`/`simbench verify`/`metrics:warden` 并全量目视检查 `lineup-0..7.png` 与 18 组 `look-vfx`
- [x] **里程碑 ⑩（全 160 英雄 CC0 实录专属技能音效闭环）**：精选 35 包 297 条已验 CC0 1.0 实录素材（`CREDITS.md` + SHA-256 `fetch.sh`），升级 4-bit IMA-ADPCM 块头编解码（`src/audio/adpcm.zig`，`sounds.bin` 18.94MB）与 `enum(u16)` 725 条音效，为全 160 英雄编写 646 条零重复配方/零重复波形指纹专属技能音 + 9 族武器普攻 + 4 交互音（`hero_cues.zig` + `wave_1..9.zig`），实听抽检并清除全部 26 条复古/违和素材，过 `sfx`（0 削波）、`check-ui`、`check -Doptimize=fast`（593/593）与 `look -- smoke`
- [x] **里程碑 ⑪（月表写实微缩科幻建筑 × 高达比例机甲视觉重构 + 十段位体系）**：全仓清零陶瓷/窑器/古风/自然林木；4096px 硬影与写实中性月表日光；高地与兵线升级纯净无缝整体磨光清水混凝土（零地板条纹/格线）+ 暗镜面核心圆池（含尖碑与双塔实景倒影）；全图墙体按 45° 模数直角化分域重构；悬挑门廊兵营、四轮月球车；磐/隙按高达比例（`hero_scale = 1.74`）升级；黑铁至王者十段位，过全套校验与 Web 测试
- [x] **里程碑 ⑫（方案 B：纯 Zig 程序化硬表面地图编译器 · 全 4 阶段 + 外围城墙与百项精细还原闭环）**：[x] **阶段 1**：40B 无膨胀 `Vertex` + 1024²×3 层 8 带写实建筑 PBR Trim Sheet（加深板缝/踢脚尘带/锐利倒角）+ CAD 建模库与防御塔/水晶兵营/黑曜石主核重制（`assets.bin` 116MB）；[x] **阶段 2**：`assets/map_arch.zon` + Marching Squares 轮廓编译器（`contour`/`chunker`/`bases`/`perimeter`/`landmarks`/`world`），含 [perimeter.zig](file:///Users/zhr/Documents/workspace/moon-moba-zig/src/arch/perimeter.zig) 双区外围城墙（蓝/红精工基地墙 + 工业错层防爆墙）与 8 处贴合破口（南北贯通 18m 日照 8 边三管道弧槽、西侧外拱坍塌涵洞、东侧倾倒墙板与 3D 焊网钢筋/垂缆/半埋碎石坡）、4 座墙外独立 8 肋圆柱哨堡+装甲连桥、2 座单体悬挑四边暖光高架门桥、2 座河道梁桥与 3 座桁架塔吊、5 阶扇形基地与蓝方 7 龛回廊/红方 9 刃尖塔堡垒；[x] **阶段 3**：[ruins.zig](file:///Users/zhr/Documents/workspace/moon-moba-zig/src/arch/ruins.zig) 4 原型双层 3D 焊网钢筋/多股黑电缆/机房残骸坍塌废墟；[x] **阶段 4**：[lunar_atlas.zig](file:///Users/zhr/Documents/workspace/moon-moba-zig/src/matgen/lunar_atlas.zig) 2048²×2 层月表图集（43m 西北阶梯主坑与稀疏主坑层次、坑碗车辙遮罩与绕坑运输车辙、墙脚风积尘与破口暗区）及墙外混凝土裁剪着色器，过 `symbols`/`lint`/`check-ui`/`check -Doptimize=fast`、`bench`（8.33ms / 106–248k 顶点，`terrain.bin` 18MB）与 `perimeter`/`map`/`smoke`/`props`/`tower` 全图目视验收

## 候选（顺序由用户按 AGENTS.md 评分选）
0. **隙过 standard.md** ｜ sculpt/ash.zig、clips_ash.zig、recipes_ash.zig、standard.md ｜ 逐条勾：刀脊微光层随层数加厚；专属步态（现借磐的 locomotion + 前倾）；蹲踩姿势贴合墙面；虚影立柱剪影更强、冷光边；E 锥形预兆读得清；专属音效（现借磐）；`anim:ash`、`fx:ash` 出图
0b. **隙平衡与机器人** ｜ data.zig、ai.zig ｜ 机器人隙已改：45% 血撤退、只在明显占优时开打（隙中路 400 局 99:301→166:234；5v5 基线 0.263→0.279、阵亡 8.1→4.6）；1v1 对磐仍 0.025（不死也被推掉）；剩：风筝、借壁进攻、推塔守塔；目标混编 45–55%、K/D 0.8–1.25
1. **轻装机甲表面细节** ｜ studio/src/bake/ ｜ 金属构件接缝微高光、点线面发光标识、透明面罩内 HUD 脸部光照；metrics 不退
2. **动作过渡** ｜ anim.zig、gait.zig、clips_warden.zig ｜ 起步/急停/转向有过渡（停步时脚仍滑回站姿）；待机小动作 2 段；回城与胜利动作
3. **打击感二期** ｜ recipes_hit.zig、anim.zig ｜ 真人试停顿长短与后仰幅度；建筑受击碎块与损毁阶段；死亡那一击的专属受击
4. **动作重校** ｜ clips_warden.zig、cast 图 ｜ 新体型重心偏左：起手向右找平衡、挥锤靠甩缸；W 空手按缝到位；E 撞角读得清
5. **R 期间的身体** ｜ rig.zig、sculpt/warden.zig ｜ 绕身碎片有内壁厚度与熔边；熔芯随呼吸明暗；归体瞬间逐片咬合（错开 40ms）
6. **头像与立绘** ｜ look.zig、ui ｜ 选人界面镜头环绕、出场动作、技能悬停预演
7. **音频二期** ｜ src/audio ｜ 725 条实录音效（297 条 CC0 1.0 实录、160 英雄 646 条独立技能音+9 族武器+4 交互音、IMA-ADPCM、5 总线与设置菜单）已接并实听抛光；剩：动态局势编排、野怪独立音效、真人配音台词
8. **磐对局手感** ｜ data.zig、workflow.md#平衡 ｜ 镜像局均时 18–26 分钟（已达成：240 局中位 20.7，p10–p90 17.5–25.3，最长 37.7）；四技能都有使用理由（sim 打印施法次数与命中率）
9. **场景二八** ｜ props.zig、view.scenery、hud ｜ 灯笼等距、月相盘八等分、金环等距、台座八角全部打散；塔/水晶/树各过一遍不平均
10. **地图二期** ｜ moon.map、props.zig ｜ 河道大目标（潮汐灵龙、月渊巨像）已接；剩：镜面水道桥段、废弃月厂大型地标雕塑与悬垂主电缆
10b. **剪影二期** ｜ studio/src/bake/garment*.zig、art.md 体型与步态 ｜ 体型、步态、四种版型已分（`look lineup`）；剩：巨躯档肩宽俯视再拉开；霆毛披仍是平板，要碎边；短打束带队色俯视够不够读要进游戏看
10c. **特效贴图二期** ｜ src/vfxtex/、recipes_<id>.zig ｜ 多关键帧曲线、立体壳（磐 R 护幕壳/W 穹/Q 刃、霆 E 柱/R 穹、甄 W 格挡穹、暴击球壳）、双贴图遮罩与二维滚动（5 张遮罩，磐 Q/W/R、霆 E/R、甄 W、暴击）已接；普攻拖尾贴图（11 位）与命中剪影已接；数据化特效系统 `vfx_sys.zig` 已接（磐 W/R、霆 E 二次落雷、甄 W 剑上循环）；剩：其余英雄的立体形与遮罩、其余技能改写成数据表；回旋/旋涡族更细；大地印（玄 R、霆 E）亮度与对局 luma 区间复核；每张贴图在 studio 里配实时预览动效
11. **资产体积** ｜ sculpt/main.zig、renderer ｜ 顶点量化+减面，缓存 90MB → ≤40MB；首次生成弱机 ≤20 秒

13. **训练锐雯 vs 德莱厄斯 SOLO Agent** ｜ rl.md、python/train_solo.py、python/record_solo.py、experiments.jsonl ｜ 仅保留 `riven` vs `darius` 纯稀疏胜负（`+1 / -1`）自博弈（`PolicyV2` + PFSP），已清除 5v5、对线人机、先验干预与自动审计；通过 `record_solo.py` 出 `.moonrep` 亲自看回放验证；Colab 用交叉编译的 `.so`
12. **联机平台** ｜ net-arch.md、web.md ｜ 剩：部署控制面到 ocd（cloudflare.config.ts 未写、备份恢复演练）、HTTPS 与邮件、官网下载页与回放、联机选人（有第 2 位英雄后）、gamed 录制上传、断线进度

## 小修
- 迷雾二期：河道高差遮挡与 F 键隐形守卫（显草/显高地）已接；剩：特效过迷雾、反隐真眼与扫描、小地图迷雾阴影
- 新地形：高地坡口仍 8 米宽，与加宽后的兵线收口偏急
- 废弃月厂外围：近看（zoom 8）破损柱体钢筋与悬垂电缆可继续加厚层次与接口螺栓细节
- sim 代码质量：英雄文件用无名槽位 `d.f[i]`/`d.u[i]`（约 4900 处）→ 改每英雄具名状态（须保快照与摘要）；92 个 sim 文件超 700 行（英雄文件内嵌 435 条测试，可拆 `tests_<id>.zig`）；约 3900 处 `.?` 缺组件即崩；`field.spawnTrap` 仍传 cc 三元组（英雄侧已用 `CcHit`）
- sim 无环：按 `docs/sim-layers.md` 分阶段推进（阶段 0 已完成；下一步：阶段 1，英雄定义拆到 `heroes/defs/`）；现 191 个模块中 188 个在同一个环里
- sim 吞吐：M2 单核约 4 万 tick/s、8 线程约 18 万；跑分前用 scratchpad 的 quiet.py 或同等做法拿 `/tmp/moba-bench.lock` 并等负载 < 2.5，否则 ±6% 内的结论不可信；同一行为比较用 `simbench -- 1 1 - fixed`，行为变了用长跑交替；改 sim 后 `simbench -- 1 1 verify`（0e65699d4c2c4774）与 `simbench -- 8 0 - roster`（52837c1543653165）摘要须不变（均为打野修复后）
- 路纹与混凝土护堤细节持续微调；塔、兵营、核心已迁至月表混凝土/黑曜石/水晶体系；磨砂玻璃隐蔽场与小物件待按整体明暗复核
- Windows 画面：亮点已修（NaN）；方块改整数哈希（浮点哈希被桌面编译器重排、格边断开），待真机确认
- 最重画面 15.8ms：外围废弃建筑可加远景 LOD，地表噪声可烘成贴图
- 塔锁定目标没有预警连线；对局偶有 38 分长局，查机器人中期停滞
- 兵营重启无倒计时与提示（快照里没有 relight）；鼠标悬停无兵营说明
- 高地视野只藏台上守方，河道与野区高差不算；塔与推进缺目标连线
- 岳势条无标签，与金币挤在一处；补刀字小
- 选人台座底边有锯齿（cell 偏大）
- 小兵聚团时血条重叠
- 回放：无直播观战与网页回放；跳回过去时迷雾的「去过」记忆不清；时间轴只标击杀与推塔（可加经济差曲线、团战段落）；改 Command 或地图后旧回放读不了，改 sim 行为后旧回放在红线处分叉
- 移动两层：JPS 全局路线 + detour.zig 局部窗口小 A*（挡路才规划，失败退避 0.8 秒）。未做：近战小兵够不着目标时不换目标；两个站着的单位因闪现叠在一起会一直叠着；800 局磐中路 425:375 略偏蓝（未经真人试手感）
- 隙：触屏（touch.zig）未接 R 连按与 E 蓄力转向；联网时 E 转向靠客户端发 `aim`（app 已接，未经真人联机）
- 镜面水池缺实时建筑倒影；隐蔽场缺人物经过的格栅动态避让（己方英雄入场时玻璃格栅与英雄一起渐变半透明：`look brush`）
- 单位贴墙南侧时可能被墙沿遮住半身
- Windows：未在真显卡上试过；无全屏/无边框；exe 未签名（首次运行有 SmartScreen 提示）

- 特效代码：`vfx_zon_live.zig` 仍按英雄名硬编码一段常驻特效（`liveXerathQ`），改成 `.zon` 规则；field 的 ring/ground/emit 三色仍各写一遍 `k3(pal.pick…)`；`look-vfx` 同代码出图有 ±1 灰度 GPU 噪声，回归用像素容差比对（<0.01% 像素且差 ≤4），`look fx`/`smoke` 首次运行偶发不同
- 野怪：数值只经机器人验证；冷核巨像手臂可加关节机械细节；野怪无专属音效与死亡碎片；小地图不显示营地与刷新；buff 无 HUD 图标
- 打野机器人不反野、不抓人；tick 因野怪约 +10%；`stats` 400 局修复前→后：磐中 222:178→214:186、中位 18.0→18.3 分；隙中 117:283→135:265、中位 18.7 不变

## 待用户定
- 磐的名字与口吻；（正式名「月光」、5v5 已定）
