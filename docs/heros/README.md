# 英雄文档目录

本目录按英雄拆分为独立子目录，集中收纳现役英雄的完整资料与候选机制参考库。

## 目录规范

每个英雄目录（`docs/heros/<代号>/`）按职责拆分文档：
- `README.md`：基础信息、属性与成长、技能总览及同目录入口
- `visual.md`（现役英雄）：人设、造型表、剪影优先级与三拍视觉规范
- `skills.md`：技能机制、前后摇、判定范围与数值详情
- `combos.md`：基础、进阶与团战连招技巧
- `mechanics.md`：交互细节机制、反制方式与常见问题

## 现役英雄（已实装）

> 现役英雄的规范校验源在 [docs/heroes.md](../heroes.md)，数值定义在 [src/sim/data.zig](../../src/sim/data.zig)。

| 代号 | 英雄 | 称号 | 英雄色 | 定位 / 风格 | 招牌资源 | 文档入口 |
| --- | --- | --- | --- | --- | --- | --- |
| `warden` | **磐** | 镇岳卫 | 琥珀 | 物理 · 承伤反击 | 岳势 | [概览](warden/README.md) · [人设造型](warden/visual.md) · [技能](warden/skills.md) · [连招](warden/combos.md) · [细节](warden/mechanics.md) |
| `ash` | **隙** | 隐竹客 | 藤紫 | 物理 · 机动刺杀 | 落灰 | [概览](ash/README.md) · [人设造型](ash/visual.md) · [技能](ash/skills.md) · [连招](ash/combos.md) · [细节](ash/mechanics.md) |
| `pyre` | **炽** | 焚炎君 | 赤炎 | 物理 · 重装战士 | 焦刃 | [概览](pyre/README.md) · [人设造型](pyre/visual.md) · [技能](pyre/skills.md) · [连招](pyre/combos.md) · [细节](pyre/mechanics.md) |
| `shard` | **缺** | 断剑客 | 青玉 | 物理 · 轻装刺杀 | 聚芒 | [概览](shard/README.md) · [人设造型](shard/visual.md) · [技能](shard/skills.md) · [连招](shard/combos.md) · [细节](shard/mechanics.md) |
| `glint` | **甄** | 鉴锋手 | 鎏金 | 物理 · 决斗战士 | 鉴瑕 | [概览](glint/README.md) · [人设造型](glint/visual.md) · [技能](glint/skills.md) · [连招](glint/combos.md) · [细节](glint/mechanics.md) |
| `plume` | **翎** | 瓷羽伶 | 霜青 | 物理 · 机动舞刺 | 瓷鸣 | [概览](plume/README.md) · [人设造型](plume/visual.md) · [技能](plume/skills.md) · [连招](plume/combos.md) · [细节](plume/mechanics.md) |
| `cord` | **弦** | 悬丝影 | 银蓝 | 物理 · 切入刺客 | 应釉 | [概览](cord/README.md) · [人设造型](cord/visual.md) · [技能](cord/skills.md) · [连招](cord/combos.md) · [细节](cord/mechanics.md) |
| `grit` | **砺** | 重斧卫 | 血铁 | 物理 · 重装战士 | 渗裂 | [概览](grit/README.md) · [人设造型](grit/visual.md) · [技能](grit/skills.md) · [连招](grit/combos.md) · [细节](grit/mechanics.md) |
| `soot` | **玄** | 封窑主 | 幽靛 | 魔法 · 法系重装 | 烟萦 | [概览](soot/README.md) · [人设造型](soot/visual.md) · [技能](soot/skills.md) · [连招](soot/combos.md) · [细节](soot/mechanics.md) |
| `storm` | **霆** | 撼塔兽 | 雷青 | 物理 · 重装坦克 | 涌息 | [概览](storm/README.md) · [人设造型](storm/visual.md) · [技能](storm/skills.md) · [连招](storm/combos.md) · [细节](storm/mechanics.md) |
| `brawl` | **魁** | 陶拳豪 | 炽铜 | 物理 · 重装坦克 | 烈劲 | [概览](brawl/README.md) · [人设造型](brawl/visual.md) · [技能](brawl/skills.md) · [连招](brawl/combos.md) · [细节](brawl/mechanics.md) |

## 全员技能名速查

| 状态 | 英雄 | 被动 | Q | W | E | R |
| --- | --- | --- | --- | --- | --- | --- |
| 现役 | [**磐** · 镇岳卫](warden/README.md) | 负岳 | 裂岳 | 磐壁 | 破关 | 镇岳阵 |
| 现役 | [**隙** · 隐竹客](ash/README.md) | 落灰 | 开刃 | 回风 | 借壁 | 过林 |
| 现役 | [**炽** · 焚炎君](pyre/README.md) | 焦刃 | 裂斩 | 缚链 | 掠步 | 焚躯 |
| 现役 | [**缺** · 断剑客](shard/README.md) | 聚芒 | 折舞 | 震鸣 | 釉步 | 续刃（二段：斩月） |
| 现役 | [**甄** · 鉴锋手](glint/README.md) | 鉴瑕 | 点刺 | 卸势 | 连刺 | 四鉴 |
| 现役 | [**翎** · 瓷羽伶](plume/README.md) | 瓷鸣 | 掠瓷 | 敛屏 | 双引 | 千片阵 |
| 现役 | [**弦** · 悬丝影](cord/README.md) | 应釉 | 双切 | 弧扫 | 悬索 | 月牢 |
| 现役 | [**砺** · 重斧卫](grit/README.md) | 渗裂 | 旋斧 | 沉劈 | 拽斧 | 断坯 |
| 现役 | [**玄** · 封窑主](soot/README.md) | 烟萦 | 重杵 | 凝壳 | 烟爪 | 封窑 |
| 现役 | [**霆** · 撼塔兽](storm/README.md) | 涌息 | 奔雷 | 重啮 | 落霆 | 天倾 |
| 现役 | [**魁** · 陶拳豪](brawl/README.md) | 蓄劲 | 连拳 | 轰劲 | 夹撞 | 抱砸 |
