# 英雄资料索引（Wiki Index）

总计 **160** 名可玩英雄（Wiki **157/157** 已迁移 + 原创扩展 `mel` + 月境原生 `warden`/`ash`）。Wiki 档案来自 [docs/wiki/](.)，按英文代号字母序排列。

## 特殊架构速查

| 架构类别 | 涉及英雄 | 对应底层模块 |
| --- | --- | --- |
| 双形态 | `aphelios` (月男)、`elise` (伊莉丝)、`gnar` (纳尔)、`hwei` (彗)、`jayce` (未来守护者)、`kayn` (凯隐)、`kled` (克烈)、`nidalee` (奈德丽)、`reksai` (雷克塞)、`shyvana` (希瓦娜)、`udyr` (乌迪尔) | `spellbook.zig` (`form` / `alt_cd`) |
| 偷取/附身 | `fiddlesticks` (费德提克)、`neeko` (妮蔻)、`sylas` (塞拉斯)、`viego` (佛耶戈)、`yuumi` (悠米)、`zoe` (佐杨) | `spellbook.zig` (`overrides` / `morph`) + `field.zig` (`corpse`) + `kit_api.zig` |
| 弹道拦截/反弹 | `braum` (布隆)、`kled` (克烈)、`samira` (莎弥拉)、`yasuo` (亚索) | `field.zig` (`block_proj` / `intercept_first_proj` / `reflect_proj`) + `projectile.zig` |
| 回旋/环绕弹道 | `ahri` (九尾妖狐)、`akshan` (正义仲裁者)、`aphelios` (月男)、`diana` (黛安娜)、`draven` (德莱文)、`ekko` (艾克)、`gnar` (纳尔)、`sivir` (希维尔)、`talon` (泰隆) | `projectile.zig` (`.boomerang_out` / `.boomerang_back` / `.orbit`) |
| 充能弹药 | `amumu` (阿木木)、`aphelios` (月男)、`ashe` (艾希)、`bard` (琴瑟仙女)、`caitlyn` (皮城女警)、`corki` (库奇)、`gangplank` (普朗克)、`graves` (男枪)、`heimerdinger` (黑默丁格)、`ivern` (艾翁)、`jhin` (烬)、`kalista` (复仇之矛)、`rumble` (兰博)、`taric` (塔里克)、`teemo` (提莫)、`velkoz` (维克兹) | `effect.zig` (`ChargeBank`) + `spellbook.zig` (`charges`) |

## 全量索引

| 代号 | 英雄 | 定位/位置 | 状态 | 机制标签 | 文档 |
| --- | --- | --- | --- | --- | --- |
| `aatrox` | 暗裔魔剑 | 战士 · 上单 | 已迁移 (pyre 炽) | 多段重施、链条/禁区、位移、治疗、硬控 | [aatrox.md](aatrox.md) |
| `ahri` | 九尾妖狐 | 法师 · 中单 | 已迁移 | 回旋/环绕弹道、多段重施、位移、治疗、硬控 | [ahri.md](ahri.md) |
| `akali` | 刺客 | 刺客 · 上单/中单 | 已迁移 | 多段重施、潜行、斩杀、位移 | [akali.md](akali.md) |
| `akshan` | 正义仲裁者 | 射手/刺客 · 中单 | 已迁移 | 回旋/环绕弹道、多段重施、潜行、斩杀、护盾 | [akshan.md](akshan.md) |
| `alistar` | 牛头酋长 | 坦克/辅助 · 辅助 | 已迁移 | 位移、治疗、硬控、持续伤害 | [alistar.md](alistar.md) |
| `amumu` | 阿木木 | 先锋坦克 · 打野 | 已迁移 | 充能/弹药、位移、硬控、持续伤害 | [amumu.md](amumu.md) |
| `anivia` | 冰晶凤凰 | 战斗法师 · 中单 | 已迁移 | 召唤物/分身、硬控、持续伤害、复活/减CD | [anivia.md](anivia.md) |
| `annie` | 安妮 | 爆发法师 · 中单/辅助 | 已迁移 | 召唤物/分身、护盾、硬控、复活/减CD | [annie.md](annie.md) |
| `aphelios` | 月男 | 射手 · ADC | 已迁移 | 双形态/多技能、回旋/环绕弹道、充能/弹药、护盾、治疗 | [aphelios.md](aphelios.md) |
| `ashe` | 艾希 | 射手 · ADC/辅助 | 已迁移 | 充能/弹药、全球流、治疗、硬控 | [ashe.md](ashe.md) |
| `aurora` | 奥瑞利安 | 爆发法师/刺客 · 中单/上单 | 已迁移 | 多段重施、潜行、斩杀、不可选中、位移 | [aurora.md](aurora.md) |
| `bard` | 琴瑟仙女 | 开团辅助 · 辅助 | 已迁移 | 充能/弹药、治疗、硬控 | [bard.md](bard.md) |
| `belveth` | 卑弥呼 | 游击战士 · 打野 | 已迁移 | 多段重施、斩杀、位移、治疗、硬控 | [belveth.md](belveth.md) |
| `blitzcrank` | 机器人 | 开团辅助 · 辅助 | 已迁移 | 护盾、硬控、持续伤害 | [blitzcrank.md](blitzcrank.md) |
| `brand` | 布兰德 | 爆发法师 · 打野/辅助 | 已迁移 | 硬控 | [brand.md](brand.md) |
| `braum` | 布隆 | 守护坦克 · 辅助 | 已迁移 | 弹道拦截/反弹、护盾、硬控 | [braum.md](braum.md) |
| `briar` | 血魔 | 突进战士 · 打野 | 已迁移 | 多段重施、斩杀、位移、治疗、硬控 | [briar.md](briar.md) |
| `caitlyn` | 皮城女警 | 射手 · ADC | 已迁移 | 充能/弹药、位移 | [caitlyn.md](caitlyn.md) |
| `camille` | 青钢影 | 战士/刺客 · 上单 | 已迁移 (cord 弦) | 多段重施、不可选中、位移、护盾、治疗 | [camille.md](camille.md) |
| `cassiopeia` | 卡西奥佩娅 | 法师 · 中单 | 已迁移 | 治疗、硬控、持续伤害 | [cassiopeia.md](cassiopeia.md) |
| `corki` | 库奇 | 射手 · ADC | 已迁移 | 充能/弹药、位移、持续伤害 | [corki.md](corki.md) |
| `darius` | 诺手 | 战士/坦克 · 上单/打野 | 已迁移 (grit 砺) | 多段重施、斩杀、不可选中、位移、硬控 | [darius.md](darius.md) |
| `diana` | 黛安娜 | 刺客/战士 · 打野/中单 | 已迁移 | 回旋/环绕弹道、位移、护盾、复活/减CD | [diana.md](diana.md) |
| `draven` | 德莱文 | 射手 · ADC | 已迁移 | 回旋/环绕弹道、全球流、硬控 | [draven.md](draven.md) |
| `drmundo` | 蒙多医生 | 战士/坦克 · 上单/打野 | 已迁移 | 多段重施、治疗、持续伤害、复活/减CD | [drmundo.md](drmundo.md) |
| `ekko` | 艾克 | 刺客 · 打野/中单 | 已迁移 | 回旋/环绕弹道、全球流、位移、护盾、治疗 | [ekko.md](ekko.md) |
| `elise` | 伊莉丝 | 刺客/战士 · 打野 | 已迁移 | 双形态/多技能、多段重施、召唤物/分身、位移、治疗 | [elise.md](elise.md) |
| `evelynn` | 伊芙琳 | 刺客 · 打野 | 已迁移 | 多段重施、潜行、斩杀、位移、治疗 | [evelynn.md](evelynn.md) |
| `ezreal` | 伊泽瑞尔 | 射手 · ADC | 已迁移 | 全球流、位移、复活/减CD | [ezreal.md](ezreal.md) |
| `fiddlesticks` | 费德提克 | 特化 · 打野 | 已迁移 | 偷取/附身、潜行、斩杀、位移、治疗 | [fiddlesticks.md](fiddlesticks.md) |
| `fiora` | 剑姬 | 战士/刺客 · 上单 | 已迁移 (glint 甄) | 治疗、硬控 | [fiora.md](fiora.md) |
| `fizz` | 菲兹 | 刺客 · 中单 | 已迁移 | 位移、硬控 | [fizz.md](fizz.md) |
| `galio` | 加里奥 | 守护坦克 · 中单/辅助 | 已迁移 | 位移、护盾、硬控 | [galio.md](galio.md) |
| `gangplank` | 普朗克 | 特化 · 上单 | 已迁移 | 充能/弹药、全球流、治疗 | [gangplank.md](gangplank.md) |
| `garen` | 盖伦 | 重装战士 · 上单 | 已迁移 | 斩杀、位移、护盾、硬控、持续伤害 | [garen.md](garen.md) |
| `gnar` | 纳尔 | 特化 · 上单 | 已迁移 | 双形态/多技能、回旋/环绕弹道、位移、硬控 | [gnar.md](gnar.md) |
| `gragas` | 格雷福斯 | 战士/坦克 · 打野 | 已迁移 | 多段重施、治疗、硬控 | [gragas.md](gragas.md) |
| `graves` | 男枪 | 射手 · 打野 | 已迁移 | 充能/弹药、位移、复活/减CD | [graves.md](graves.md) |
| `gwen` | 格温 | 战士/刺客 · 上单 | 已迁移 | 多段重施、位移、治疗 | [gwen.md](gwen.md) |
| `hecarim` | 赫卡里姆 | 战士/刺客 · 打野 | 已迁移 | 召唤物/分身、全球流、位移、治疗、硬控 | [hecarim.md](hecarim.md) |
| `heimerdinger` | 黑默丁格 | 法师/辅助 · 辅助/中单 | 已迁移 | 充能/弹药、召唤物/分身、硬控 | [heimerdinger.md](heimerdinger.md) |
| `hwei` | 彗 | 法师/辅助 · 中单/辅助 | 已迁移 | 双形态/多技能、护盾、硬控 | [hwei.md](hwei.md) |
| `illaoi` | 俄洛伊 | 战士/坦克 · 上单 | 已迁移 | 位移、治疗 | [illaoi.md](illaoi.md) |
| `irelia` | 刀妹 | 战士/刺客 · 上单/中单 | 已迁移 (plume 翎) | 多段重施、位移、治疗、硬控、持续伤害 | [irelia.md](irelia.md) |
| `ivern` | 艾翁 | 辅助/法师 · 打野 | 已迁移 | 充能/弹药、多段重施、召唤物/分身、护盾、硬控 | [ivern.md](ivern.md) |
| `janna` | 风暴之怒 | 辅助 · 辅助 | 已迁移 | 多段重施、护盾、治疗、硬控、持续伤害 | [janna.md](janna.md) |
| `jarvan` | 嘉文四世 | 战士 · 打野 | 已迁移 | 多段重施、位移、护盾、硬控 | [jarvan.md](jarvan.md) |
| `jax` | 贾克斯 | 战士 · 上单/打野 | 已迁移 | 多段重施、位移、硬控 | [jax.md](jax.md) |
| `jayce` | 未来守护者 | 战士 · 上单 | 已迁移 | 双形态/多技能、位移、硬控、持续伤害 | [jayce.md](jayce.md) |
| `jhin` | 烬 | 射手 · ADC | 已迁移 | 充能/弹药、多段重施、潜行、斩杀 | [jhin.md](jhin.md) |
| `jinx` | 爆莉 | 射手 · ADC | 已迁移 | 全球流、斩杀、硬控 | [jinx.md](jinx.md) |
| `kaisa` | 卡莎 | 射手 · ADC | 已迁移 | 潜行、斩杀、位移、护盾、硬控 | [kaisa.md](kaisa.md) |
| `kalista` | 复仇之矛 | 射手 · ADC | 已迁移 | 充能/弹药、召唤物/分身、位移、硬控 | [kalista.md](kalista.md) |
| `karma` | 扇子妈 | 法师/辅助 · 中单/辅助 | 已迁移 | 护盾、治疗、硬控 | [karma.md](karma.md) |
| `katarina` | 卡特琳娜 | 刺客 · 中单 | 已迁移 | 位移、复活/减CD | [katarina.md](katarina.md) |
| `kayle` | 凯尔 | 战士/法师 · 上单 | 已迁移 | 斩杀、治疗 | [kayle.md](kayle.md) |
| `kayn` | 凯隐 | 战士/刺客 · 打野 | 已迁移 | 双形态/多技能、多段重施、全球流、斩杀、不可选中 | [kayn.md](kayn.md) |
| `kennen` | 凯南 | 法师 · 上单 | 已迁移 | 位移、硬控 | [kennen.md](kennen.md) |
| `khazix` | 卡兹克 | 刺客 · 打野 | 已迁移 | 潜行、位移、治疗、硬控 | [khazix.md](khazix.md) |
| `kindred` | 千珏 | 射手 · 打野 | 已迁移 | 斩杀、位移、治疗、硬控 | [kindred.md](kindred.md) |
| `kled` | 克烈 | 战士 · 上单 | 已迁移 | 双形态/多技能、弹道拦截/反弹、位移、护盾、硬控 | [kled.md](kled.md) |
| `leblanc` | 乐芙兰 | 刺客/爆发 · 中单 | 已迁移 | 链条/禁区、召唤物/分身、潜行、位移、硬控 | [leblanc.md](leblanc.md) |
| `leesin` | 李青 | 战士/刺客 · 打野 | 已迁移 | 潜行、斩杀、位移、护盾、治疗 | [leesin.md](leesin.md) |
| `leona` | 蕾欧娜 | 坦克/辅助 · 辅助 | 已迁移 | 护盾、硬控 | [leona.md](leona.md) |
| `lissandra` | 冰晶凤凰 | 法师 · 中单 | 已迁移 | 位移、治疗、硬控 | [lissandra.md](lissandra.md) |
| `lucian` | 卢锡安 | 射手 · ADC | 已迁移 | 位移、护盾、治疗、复活/减CD | [lucian.md](lucian.md) |
| `lulu` | 璐璐 | 辅助/法师 · 辅助 | 已迁移 | 护盾、硬控 | [lulu.md](lulu.md) |
| `lux` | 拉克丝 | 法师/辅助 · 中单/辅助 | 已迁移 | 多段重施、护盾、硬控 | [lux.md](lux.md) |
| `malzahar` | 马尔扎哈 | 法师 · 中单 | 已迁移 | 硬控、持续伤害 | [malzahar.md](malzahar.md) |
| `maokai` | 茂凯 | 坦克/战士 · 上单/打野/辅助 | 已迁移 | 硬控 | [maokai.md](maokai.md) |
| `masteryi` | 易大师 | 刺客/战士 · 上单/打野 | 已迁移 | 治疗 | [masteryi.md](masteryi.md) |
| `mel` | 梅尔 | 法师/辅助 · 中单/辅助 | 已迁移 | 弹道拦截/反弹、斩杀、硬控 | 原创扩展 |
| `mel` | 梅尔 | 法师/辅助 · 中单/辅助 | 已迁移 | 弹道拦截/反弹、斩杀、硬控 | 原创扩展 |
| `milio` | 米利奥 | 辅助 · 辅助 | 已迁移 | 护盾、治疗、硬控 | [milio.md](milio.md) |
| `missfortune` | 女枪 | 射手 · ADC | 已迁移 | 持续伤害 | [missfortune.md](missfortune.md) |
| `mordekaiser` | 莫德凯撒 | 战士/法系重装 · 上单/中单 | 已迁移 (soot 玄) | 多段重施、护盾、治疗、持续伤害、复活/减CD | [mordekaiser.md](mordekaiser.md) |
| `morgana` | 莫甘娜 | 辅助/法师 · 辅助/中单 | 已迁移 | 链条/禁区、斩杀、护盾、治疗、硬控 | [morgana.md](morgana.md) |
| `naafiri` | 纳菲理 | 刺客 · 中单/打野 | 已迁移 | 斩杀、位移、护盾 | [naafiri.md](naafiri.md) |
| `nami` | 娜美 | 辅助/法师 · 辅助 | 已迁移 | 治疗、硬控 | [nami.md](nami.md) |
| `nasus` | 沙漠死神 | 战士/坦克 · 上单 | 已迁移 | 治疗、持续伤害、复活/减CD | [nasus.md](nasus.md) |
| `nautilus` | 诺提勒斯 | 坦克/辅助 · 辅助 | 已迁移 | 护盾、硬控、持续伤害 | [nautilus.md](nautilus.md) |
| `neeko` | 妮蔻 | 法师/爆发 · 中单/辅助 | 已迁移 | 偷取/附身、召唤物/分身、潜行、位移、硬控 | [neeko.md](neeko.md) |
| `nidalee` | 奈德丽 | 刺客/战士 · 打野 | 已迁移 | 双形态/多技能、位移、治疗、持续伤害 | [nidalee.md](nidalee.md) |
| `nilah` | 妮拉 | 战士/刺客 · ADC/中单 | 已迁移 | 位移、护盾、治疗、硬控、复活/减CD | [nilah.md](nilah.md) |
| `nocturne` | 梦魇 | 刺客/战士 · 打野 | 已迁移 | 链条/禁区、全球流、位移、治疗、硬控 | [nocturne.md](nocturne.md) |
| `nunu` | 努努和威朗普 | 坦克/辅助 · 打野/辅助 | 已迁移 | 护盾、治疗、硬控 | [nunu.md](nunu.md) |
| `olaf` | 奥拉夫 | 战士/坦克 · 上单/打野 | 已迁移 | 护盾、治疗、复活/减CD | [olaf.md](olaf.md) |
| `orianna` | 奥莉安娜 | 法师/辅助 · 中单/辅助 | 已迁移 | 护盾、硬控 | [orianna.md](orianna.md) |
| `ornn` | 奥恩 | 坦克/战士 · 上单 | 已迁移 | 位移、硬控、持续伤害 | [ornn.md](ornn.md) |
| `pantheon` | 潘森 | 战士/刺客 · 上单/打野 | 已迁移 | 位移、护盾、硬控、持续伤害 | [pantheon.md](pantheon.md) |
| `pyke` | 派克 | 刺客/辅助 · 辅助 | 已迁移 | 潜行、斩杀、位移、治疗、硬控 | [pyke.md](pyke.md) |
| `qiyana` | 奇亚娜 | 刺客/战士 · 中单 | 已迁移 | 潜行、位移、硬控 | [qiyana.md](qiyana.md) |
| `quinn` | 奎因 | 射手/刺客 · 上单/打野 | 已迁移 | 位移、硬控 | [quinn.md](quinn.md) |
| `rakan` | 洛 | 辅助 · 辅助 | 已迁移 | 护盾、治疗、硬控 | [rakan.md](rakan.md) |
| `rammus` | 拉莫斯 | 坦克/辅助 · 打野/辅助 | 已迁移 | 位移、硬控 | [rammus.md](rammus.md) |
| `reksai` | 雷克塞 | 战士/打野 · 打野 | 已迁移 | 双形态/多技能、位移、治疗 | [reksai.md](reksai.md) |
| `rell` | 芮尔 | 坦克/辅助 · 辅助 | 已迁移 | 位移、护盾、硬控、持续伤害 | [rell.md](rell.md) |
| `renata` | 瑞兹 | 辅助/法师 · 辅助 | 已迁移 | 护盾、硬控、复活/减CD | [renata.md](renata.md) |
| `renekton` | 鳄鱼 | 战士/坦克 · 上单 | 已迁移 | 多段重施、斩杀、位移、护盾、治疗 | [renekton.md](renekton.md) |
| `rengar` | 雷恩加尔 | 刺客/战士 · 打野/上单 | 已迁移 | 潜行、位移、治疗、硬控 | [rengar.md](rengar.md) |
| `riven` | 锐雯 | 战士/刺客 · 上单 | 已迁移 (shard 缺) | 多段重施、斩杀、位移、护盾、治疗 | [riven.md](riven.md) |
| `rumble` | 兰博 | 法师/战士 · 上单 | 已迁移 | 充能/弹药、护盾、持续伤害 | [rumble.md](rumble.md) |
| `ryze` | 瑞兹 | 法师/战士 · 中单 | 已迁移 | 硬控 | [ryze.md](ryze.md) |
| `samira` | 莎弥拉 | 射手/刺客 · ADC/辅助 | 已迁移 | 弹道拦截/反弹、位移 | [samira.md](samira.md) |
| `sejuani` | 瑟庄妮 | 坦克/战士 · 打野/辅助 | 已迁移 | 位移、硬控 | [sejuani.md](sejuani.md) |
| `senna` | 赛娜 | 射手/辅助 · ADC/辅助 | 已迁移 | 潜行、全球流、护盾、治疗、硬控 | [senna.md](senna.md) |
| `seraphine` | 萨勒芬妮 | 辅助/法师 · ADC/辅助 | 已迁移 | 护盾、治疗、硬控 | [seraphine.md](seraphine.md) |
| `sett` | 瑟提 | 战士/坦克 · 上单 | 已迁移 (brawl 魁) | 位移、护盾、硬控 | [sett.md](sett.md) |
| `shaco` | 萨科 | 刺客 · 打野/辅助 | 已迁移 | 潜行、斩杀、位移、硬控 | [shaco.md](shaco.md) |
| `shen` | 慎 | 坦克/战士 · 上单/辅助 | 已迁移 | 全球流、位移、护盾、硬控 | [shen.md](shen.md) |
| `shyvana` | 希瓦娜 | 战士/打野 · 打野/上单 | 已迁移 | 双形态/多技能、护盾、硬控 | [shyvana.md](shyvana.md) |
| `singed` | 辛吉德 | 坦克/法师 · 上单 | 已迁移 | 硬控、持续伤害 | [singed.md](singed.md) |
| `sion` | 赛恩 | 坦克/战士 · 上单/打野 | 已迁移 | 全球流、位移、护盾、治疗、硬控 | [sion.md](sion.md) |
| `sivir` | 希维尔 | 射手 · ADC | 已迁移 | 回旋/环绕弹道、护盾、治疗 | [sivir.md](sivir.md) |
| `skarner` | 斯卡纳 | 坦克/战士 · 打野/上单 | 已迁移 | 全球流、位移、护盾、硬控 | [skarner.md](skarner.md) |
| `smolder` | 斯莫德 | 射手 · ADC | 已迁移 | 全球流、位移、硬控 | [smolder.md](smolder.md) |
| `sona` | 琴女 | 辅助/法师 · 辅助 | 已迁移 | 护盾、治疗、硬控、复活/减CD | [sona.md](sona.md) |
| `soraka` | 索拉卡 | 辅助/法师 · 辅助 | 已迁移 | 链条/禁区、全球流、治疗、硬控 | [soraka.md](soraka.md) |
| `swain` | 斯维因 | 法师/坦克 · 中单/辅助 | 已迁移 | 多段重施、召唤物/分身、治疗、持续伤害 | [swain.md](swain.md) |
| `sylas` | 塞拉斯 | 法师/刺客 · 中单/打野 | 已迁移 | 偷取/附身、多段重施、链条/禁区、召唤物/分身、斩杀 | [sylas.md](sylas.md) |
| `syndra` | 辛德拉 | 法师 · 中单 | 已迁移 | 硬控 | [syndra.md](syndra.md) |
| `tahm_kench` | 塔姆 | 坦克/辅助 · 上单/辅助 | 已迁移 | 潜行、位移、护盾、治疗、硬控 | [tahm_kench.md](tahm_kench.md) |
| `taliyah` | 塔莉垭 | 法师 · 打野/中单 | 已迁移 | 位移、硬控 | [taliyah.md](taliyah.md) |
| `talon` | 泰隆 | 刺客 · 中单 | 已迁移 | 回旋/环绕弹道、潜行、不可选中、位移、治疗 | [talon.md](talon.md) |
| `taric` | 塔里克 | 辅助/坦克 · 辅助 | 已迁移 | 充能/弹药、护盾、治疗、硬控 | [taric.md](taric.md) |
| `teemo` | 提莫 | 射手/法师 · 上单 | 已迁移 | 充能/弹药、潜行、持续伤害 | [teemo.md](teemo.md) |
| `thresh` | 锤石 | 辅助 · 辅助 | 已迁移 | 多段重施、链条/禁区、位移、护盾、硬控 | [thresh.md](thresh.md) |
| `tristana` | 崔丝塔娜 | 射手 · ADC | 已迁移 | 位移、硬控 | [tristana.md](tristana.md) |
| `trundle` | 特朗德尔 | 战士/坦克 · 上单/打野 | 已迁移 | 治疗、硬控 | [trundle.md](trundle.md) |
| `tryndamere` | 泰达米尔 | 战士/刺客 · 上单 | 已迁移 | 位移、治疗 | [tryndamere.md](tryndamere.md) |
| `twisted_fate` | 崔斯特 | 法师/射手 · 中单/ADC | 已迁移 | 全球流、硬控 | [twisted_fate.md](twisted_fate.md) |
| `twitch` | 图奇 | 射手/刺客 · ADC | 已迁移 | 潜行 | [twitch.md](twitch.md) |
| `udyr` | 乌迪尔 | 战士/坦克 · 上单/打野 | 已迁移 | 双形态/多技能、多段重施、护盾、治疗、硬控 | [udyr.md](udyr.md) |
| `urgot` | 乌加斯 | 战士/射手 · 上单 | 已迁移 | 斩杀、位移、护盾、硬控 | [urgot.md](urgot.md) |
| `varus` | 韦鲁斯 | 射手/炮手 · ADC | 已迁移 | 链条/禁区、硬控 | [varus.md](varus.md) |
| `vayne` | 薇恩 | 射手/刺客 · ADC | 已迁移 | 潜行、位移、硬控 | [vayne.md](vayne.md) |
| `veigar` | 维迦 | 法师/刺客 · 中单 | 已迁移 | 斩杀、硬控 | [veigar.md](veigar.md) |
| `velkoz` | 维克兹 | 法师 · 辅助/中单 | 已迁移 | 充能/弹药、多段重施、硬控、持续伤害 | [velkoz.md](velkoz.md) |
| `vex` | 薇古丝 | 法师 · 中单 | 已迁移 | 斩杀、位移、护盾、硬控 | [vex.md](vex.md) |
| `vi` | 蔚 | 战士/刺客 · 打野 | 已迁移 | 位移、护盾、硬控 | [vi.md](vi.md) |
| `viego` | 佛耶戈 | 战士/刺客 · 上单/打野 | 已迁移 | 偷取/附身、潜行、斩杀、位移、治疗 | [viego.md](viego.md) |
| `viktor` | 维克托 | 法师 · 中单 | 已迁移 | 护盾、硬控、持续伤害 | [viktor.md](viktor.md) |
| `vladimir` | 弗拉基米尔 | 法师/战士 · 中单 | 已迁移 | 治疗 | [vladimir.md](vladimir.md) |
| `volibear` | 沃里克 | 战士/坦克 · 上单/打野 | 已迁移 (storm 霆) | 多段重施、位移、护盾、治疗、硬控 | [volibear.md](volibear.md) |
| `warwick` | 沃里克 | 战士/打野 · 打野 | 已迁移 | 多段重施、全球流、治疗、硬控 | [warwick.md](warwick.md) |
| `wukong` | 悟空 | 战士 · 上单/打野 | 已迁移 | 召唤物/分身、位移、硬控 | [wukong.md](wukong.md) |
| `xayah` | 霞 | 射手 · ADC | 已迁移 | 全球流、位移、硬控 | [xayah.md](xayah.md) |
| `xerath` | 泽拉斯 | 法师/炮台 · 中单/辅助 | 已迁移 | 硬控 | [xerath.md](xerath.md) |
| `yasuo` | 亚索 | 战士/刺客 · 上单/中单/ADC | 已迁移 | 弹道拦截/反弹、位移、护盾、硬控 | [yasuo.md](yasuo.md) |
| `yone` | 永恩 | 战士/刺客 · 上单/中单 | 已迁移 | 全球流、护盾、硬控 | [yone.md](yone.md) |
| `yorick` | 约里克 | 战士/坦克 · 上单 | 已迁移 | 治疗、硬控、复活/减CD | [yorick.md](yorick.md) |
| `yuumi` | 悠米 | 辅助/法师 · 辅助 | 已迁移 | 偷取/附身、不可选中、护盾、治疗 | [yuumi.md](yuumi.md) |
| `zac` | 扎克 | 坦克/战士 · 打野 | 已迁移 | 治疗、硬控、复活/减CD | [zac.md](zac.md) |
| `zed` | 劫 | 刺客 · 打野/中单 | 已迁移 | 多段重施、召唤物/分身 | [zed.md](zed.md) |
| `zeri` | 泽丽 | 射手 · ADC | 已迁移 | 位移 | [zeri.md](zeri.md) |
| `ziggs` | 吉格斯 | 法师/炮台 · ADC/中单 | 已迁移 | 位移、硬控 | [ziggs.md](ziggs.md) |
| `zilean` | 时光守护者 | 法师/辅助 · 中单/辅助 | 已迁移 | 复活/减CD | [zilean.md](zilean.md) |
| `zoe` | 佐杨 | 法师/刺客 · 中单 | 已迁移 | 偷取/附身、护盾、硬控 | [zoe.md](zoe.md) |
| `zyra` | 荆棘之兴 | 法师/辅助 · 辅助/中单 | 已迁移 | 硬控 | [zyra.md](zyra.md) |
