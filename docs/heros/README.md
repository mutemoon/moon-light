# 英雄文档目录

本目录按英雄拆分为独立子目录（共 **160** 名可玩英雄：11 位现役核心英雄 + 原创扩展 `mel` + 148 位全机制英雄档案），集中收纳角色资料与技能参考视频。

> 全员 **160** 英雄字母序目录与特殊机制架构速查见 [全量英雄索引](INDEX.md)。

## 目录规范

每个英雄目录（`docs/heros/<代号>/`）按职责拆分文档与视频：
- `README.md`：基础信息、属性与成长、技能总览及同目录入口
- `visual.md`（现役英雄）：人设、造型表、剪影优先级与三拍视觉规范
- `skills.md`：技能机制、前后摇、判定范围与数值详情
- `combos.md`（有连招章节时）：基础、进阶与团战连招技巧
- `mechanics.md`（有机制/问答章节时）：交互细节机制、反制方式与常见问题
- `P.webm` / `Q.webm` / `W.webm` / `E.webm` / `R.webm`（`ryze` 被动为 `P.mp4`）：对应技能参考视频（除月光原生 `warden`/`ash`/`mel` 外，`.webm` 忽略于 git）

## 现役英雄（已实装）

> 现役英雄的规范校验源在 [docs/heroes.md](../heroes.md)，数值定义在 [src/sim/data.zig](../../src/sim/data.zig)。

| 代号 | 英雄 | 称号 | 英雄色 | 定位 / 风格 | 招牌资源 | 文档入口 |
| --- | --- | --- | --- | --- | --- | --- |
| `warden` | **磐** | 镇岳卫 | 琥珀 | 物理 · 承伤反击 | 岳势 | [概览](warden/README.md) · [人设造型](warden/visual.md) · [技能](warden/skills.md) · [连招](warden/combos.md) · [细节](warden/mechanics.md) |
| `ash` | **隙** | 隐竹客 | 藤紫 | 物理 · 机动刺杀 | 落灰 | [概览](ash/README.md) · [人设造型](ash/visual.md) · [技能](ash/skills.md) · [连招](ash/combos.md) · [细节](ash/mechanics.md) |
| `aatrox` | **亚托克斯** | 暗裔剑魔 | 赤炎 | 物理 · 重装战士 | 赐死剑气 | [概览](aatrox/README.md) · [人设造型](aatrox/visual.md) · [技能](aatrox/skills.md) · [连招](aatrox/combos.md) · [细节](aatrox/mechanics.md) |
| `riven` | **锐雯** | 放逐之刃 | 青玉 | 物理 · 轻装刺杀 | 符文之刃 | [概览](riven/README.md) · [人设造型](riven/visual.md) · [技能](riven/skills.md) · [连招](riven/combos.md) · [细节](riven/mechanics.md) |
| `fiora` | **菲奥娜** | 无双剑姬 | 鎏金 | 物理 · 决斗战士 | 决斗之舞 | [概览](fiora/README.md) · [人设造型](fiora/visual.md) · [技能](fiora/skills.md) · [连招](fiora/combos.md) · [细节](fiora/mechanics.md) |
| `irelia` | **艾瑞莉娅** | 刀锋舞者 | 霜青 | 物理 · 机动舞刺 | 艾欧尼亚热诚 | [概览](irelia/README.md) · [人设造型](irelia/visual.md) · [技能](irelia/skills.md) · [连招](irelia/combos.md) · [细节](irelia/mechanics.md) |
| `camille` | **卡蜜尔** | 青钢影 | 银蓝 | 物理 · 切入刺客 | 适应性防御 | [概览](camille/README.md) · [人设造型](camille/visual.md) · [技能](camille/skills.md) · [连招](camille/combos.md) · [细节](camille/mechanics.md) |
| `darius` | **德莱厄斯** | 诺克萨斯之手 | 血铁 | 物理 · 重装战士 | 出血 | [概览](darius/README.md) · [人设造型](darius/visual.md) · [技能](darius/skills.md) · [连招](darius/combos.md) · [细节](darius/mechanics.md) |
| `mordekaiser` | **莫德凯撒** | 铁铠冥魂 | 幽靛 | 魔法 · 法系重装 | 黑暗起兮 | [概览](mordekaiser/README.md) · [人设造型](mordekaiser/visual.md) · [技能](mordekaiser/skills.md) · [连招](mordekaiser/combos.md) · [细节](mordekaiser/mechanics.md) |
| `volibear` | **沃利贝尔** | 不灭狂雷 | 雷青 | 物理 · 重装坦克 | 狂雷渐起 | [概览](volibear/README.md) · [人设造型](volibear/visual.md) · [技能](volibear/skills.md) · [连招](volibear/combos.md) · [细节](volibear/mechanics.md) |
| `sett` | **瑟提** | 腕豪 | 炽铜 | 物理 · 重装坦克 | 沙场豪情 | [概览](sett/README.md) · [人设造型](sett/visual.md) · [技能](sett/skills.md) · [连招](sett/combos.md) · [细节](sett/mechanics.md) |

## 全员技能名速查

| 状态 | 英雄 | 被动 | Q | W | E | R |
| --- | --- | --- | --- | --- | --- | --- |
| 现役 | [**磐** · 镇岳卫](warden/README.md) | 负岳 | 裂岳 | 磐壁 | 破关 | 镇岳阵 |
| 现役 | [**隙** · 隐竹客](ash/README.md) | 落灰 | 开刃 | 回风 | 借壁 | 过林 |
| 现役 | [**亚托克斯** · 暗裔剑魔](aatrox/README.md) | 赐死剑气 | 暗裔利刃 | 恶火束链 | 暗影冲决 | 大灭 |
| 现役 | [**锐雯** · 放逐之刃](riven/README.md) | 符文之刃 | 折翼之舞 | 震魂怒吼 | 勇往直前 | 放逐之锋（二段：疾风斩） |
| 现役 | [**菲奥娜** · 无双剑姬](fiora/README.md) | 决斗之舞 | 破空斩 | 劳伦特心眼刀 | 夺命连刺 | 无双挑战 |
| 现役 | [**艾瑞莉娅** · 刀锋舞者](irelia/README.md) | 艾欧尼亚热诚 | 利刃冲击 | 距破之舞 | 比翼双刃 | 先锋之刃 |
| 现役 | [**卡蜜尔** · 青钢影](camille/README.md) | 适应性防御 | 精准礼仪 | 战术横扫 | 钩索 | 海克斯最后通牒 |
| 现役 | [**德莱厄斯** · 诺克萨斯之手](darius/README.md) | 出血 | 大杀四方 | 致残打击 | 无情铁手 | 诺克萨斯断头台 |
| 现役 | [**莫德凯撒** · 铁铠冥魂](mordekaiser/README.md) | 黑暗起兮 | 破灭之锤 | 不坏之身 | 断魂一扼 | 轮回绝境 |
| 现役 | [**沃利贝尔** · 不灭狂雷](volibear/README.md) | 狂雷渐起 | 擂首一击 | 暴怒撕咬 | 霹雳天降 | 天声震落 |
| 现役 | [**瑟提** · 腕豪](sett/README.md) | 沙场豪情 | 屈人之威 | 蓄意轰拳 | 强手裂颅 | 叹为观止 |

## 其余 149 英雄档案

除上述 11 位现役核心英雄外，原创扩展 [`mel`](mel/README.md) 与其余 148 位已实装英雄（`src/sim/heroes/<代号>.zig`）的资料与技能参考视频均已合入 `docs/heros/<代号>/`，详见 [全量英雄索引](INDEX.md)。
