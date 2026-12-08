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
| `aatrox` | 暗裔魔剑 | 战士 · 上单 | 已迁移 (pyre 炽) | 多段重施、链条/禁区、位移、治疗、硬控 | [aatrox/README.md](aatrox/README.md) |
| `ahri` | 九尾妖狐 | 法师 · 中单 | 已迁移 | 回旋/环绕弹道、多段重施、位移、治疗、硬控 | [ahri/README.md](ahri/README.md) |
| `akali` | 刺客 | 刺客 · 上单/中单 | 已迁移 | 多段重施、潜行、斩杀、位移 | [akali/README.md](akali/README.md) |
| `akshan` | 正义仲裁者 | 射手/刺客 · 中单 | 已迁移 | 回旋/环绕弹道、多段重施、潜行、斩杀、护盾 | [akshan/README.md](akshan/README.md) |
| `alistar` | 牛头酋长 | 坦克/辅助 · 辅助 | 已迁移 | 位移、治疗、硬控、持续伤害 | [alistar/README.md](alistar/README.md) |
| `amumu` | 阿木木 | 先锋坦克 · 打野 | 已迁移 | 充能/弹药、位移、硬控、持续伤害 | [amumu/README.md](amumu/README.md) |
| `anivia` | 冰晶凤凰 | 战斗法师 · 中单 | 已迁移 | 召唤物/分身、硬控、持续伤害、复活/减CD | [anivia/README.md](anivia/README.md) |
| `annie` | 安妮 | 爆发法师 · 中单/辅助 | 已迁移 | 召唤物/分身、护盾、硬控、复活/减CD | [annie/README.md](annie/README.md) |
| `aphelios` | 月男 | 射手 · ADC | 已迁移 | 双形态/多技能、回旋/环绕弹道、充能/弹药、护盾、治疗 | [aphelios/README.md](aphelios/README.md) |
| `ashe` | 艾希 | 射手 · ADC/辅助 | 已迁移 | 充能/弹药、全球流、治疗、硬控 | [ashe/README.md](ashe/README.md) |
| `aurora` | 奥瑞利安 | 爆发法师/刺客 · 中单/上单 | 已迁移 | 多段重施、潜行、斩杀、不可选中、位移 | [aurora/README.md](aurora/README.md) |
| `bard` | 琴瑟仙女 | 开团辅助 · 辅助 | 已迁移 | 充能/弹药、治疗、硬控 | [bard/README.md](bard/README.md) |
| `belveth` | 卑弥呼 | 游击战士 · 打野 | 已迁移 | 多段重施、斩杀、位移、治疗、硬控 | [belveth/README.md](belveth/README.md) |
| `blitzcrank` | 机器人 | 开团辅助 · 辅助 | 已迁移 | 护盾、硬控、持续伤害 | [blitzcrank/README.md](blitzcrank/README.md) |
| `brand` | 布兰德 | 爆发法师 · 打野/辅助 | 已迁移 | 硬控 | [brand/README.md](brand/README.md) |
| `braum` | 布隆 | 守护坦克 · 辅助 | 已迁移 | 弹道拦截/反弹、护盾、硬控 | [braum/README.md](braum/README.md) |
| `briar` | 血魔 | 突进战士 · 打野 | 已迁移 | 多段重施、斩杀、位移、治疗、硬控 | [briar/README.md](briar/README.md) |
| `caitlyn` | 皮城女警 | 射手 · ADC | 已迁移 | 充能/弹药、位移 | [caitlyn/README.md](caitlyn/README.md) |
| `camille` | 青钢影 | 战士/刺客 · 上单 | 已迁移 (cord 弦) | 多段重施、不可选中、位移、护盾、治疗 | [camille/README.md](camille/README.md) |
| `cassiopeia` | 卡西奥佩娅 | 法师 · 中单 | 已迁移 | 治疗、硬控、持续伤害 | [cassiopeia/README.md](cassiopeia/README.md) |
| `corki` | 库奇 | 射手 · ADC | 已迁移 | 充能/弹药、位移、持续伤害 | [corki/README.md](corki/README.md) |
| `darius` | 诺手 | 战士/坦克 · 上单/打野 | 已迁移 (grit 砺) | 多段重施、斩杀、不可选中、位移、硬控 | [darius/README.md](darius/README.md) |
| `diana` | 黛安娜 | 刺客/战士 · 打野/中单 | 已迁移 | 回旋/环绕弹道、位移、护盾、复活/减CD | [diana/README.md](diana/README.md) |
| `draven` | 德莱文 | 射手 · ADC | 已迁移 | 回旋/环绕弹道、全球流、硬控 | [draven/README.md](draven/README.md) |
| `drmundo` | 蒙多医生 | 战士/坦克 · 上单/打野 | 已迁移 | 多段重施、治疗、持续伤害、复活/减CD | [drmundo/README.md](drmundo/README.md) |
| `ekko` | 艾克 | 刺客 · 打野/中单 | 已迁移 | 回旋/环绕弹道、全球流、位移、护盾、治疗 | [ekko/README.md](ekko/README.md) |
| `elise` | 伊莉丝 | 刺客/战士 · 打野 | 已迁移 | 双形态/多技能、多段重施、召唤物/分身、位移、治疗 | [elise/README.md](elise/README.md) |
| `evelynn` | 伊芙琳 | 刺客 · 打野 | 已迁移 | 多段重施、潜行、斩杀、位移、治疗 | [evelynn/README.md](evelynn/README.md) |
| `ezreal` | 伊泽瑞尔 | 射手 · ADC | 已迁移 | 全球流、位移、复活/减CD | [ezreal/README.md](ezreal/README.md) |
| `fiddlesticks` | 费德提克 | 特化 · 打野 | 已迁移 | 偷取/附身、潜行、斩杀、位移、治疗 | [fiddlesticks/README.md](fiddlesticks/README.md) |
| `fiora` | 剑姬 | 战士/刺客 · 上单 | 已迁移 (glint 甄) | 治疗、硬控 | [fiora/README.md](fiora/README.md) |
| `fizz` | 菲兹 | 刺客 · 中单 | 已迁移 | 位移、硬控 | [fizz/README.md](fizz/README.md) |
| `galio` | 加里奥 | 守护坦克 · 中单/辅助 | 已迁移 | 位移、护盾、硬控 | [galio/README.md](galio/README.md) |
| `gangplank` | 普朗克 | 特化 · 上单 | 已迁移 | 充能/弹药、全球流、治疗 | [gangplank/README.md](gangplank/README.md) |
| `garen` | 盖伦 | 重装战士 · 上单 | 已迁移 | 斩杀、位移、护盾、硬控、持续伤害 | [garen/README.md](garen/README.md) |
| `gnar` | 纳尔 | 特化 · 上单 | 已迁移 | 双形态/多技能、回旋/环绕弹道、位移、硬控 | [gnar/README.md](gnar/README.md) |
| `gragas` | 格雷福斯 | 战士/坦克 · 打野 | 已迁移 | 多段重施、治疗、硬控 | [gragas/README.md](gragas/README.md) |
| `graves` | 男枪 | 射手 · 打野 | 已迁移 | 充能/弹药、位移、复活/减CD | [graves/README.md](graves/README.md) |
| `gwen` | 格温 | 战士/刺客 · 上单 | 已迁移 | 多段重施、位移、治疗 | [gwen/README.md](gwen/README.md) |
| `hecarim` | 赫卡里姆 | 战士/刺客 · 打野 | 已迁移 | 召唤物/分身、全球流、位移、治疗、硬控 | [hecarim/README.md](hecarim/README.md) |
| `heimerdinger` | 黑默丁格 | 法师/辅助 · 辅助/中单 | 已迁移 | 充能/弹药、召唤物/分身、硬控 | [heimerdinger/README.md](heimerdinger/README.md) |
| `hwei` | 彗 | 法师/辅助 · 中单/辅助 | 已迁移 | 双形态/多技能、护盾、硬控 | [hwei/README.md](hwei/README.md) |
| `illaoi` | 俄洛伊 | 战士/坦克 · 上单 | 已迁移 | 位移、治疗 | [illaoi/README.md](illaoi/README.md) |
| `irelia` | 刀妹 | 战士/刺客 · 上单/中单 | 已迁移 (plume 翎) | 多段重施、位移、治疗、硬控、持续伤害 | [irelia/README.md](irelia/README.md) |
| `ivern` | 艾翁 | 辅助/法师 · 打野 | 已迁移 | 充能/弹药、多段重施、召唤物/分身、护盾、硬控 | [ivern/README.md](ivern/README.md) |
| `janna` | 风暴之怒 | 辅助 · 辅助 | 已迁移 | 多段重施、护盾、治疗、硬控、持续伤害 | [janna/README.md](janna/README.md) |
| `jarvan` | 嘉文四世 | 战士 · 打野 | 已迁移 | 多段重施、位移、护盾、硬控 | [jarvan/README.md](jarvan/README.md) |
| `jax` | 贾克斯 | 战士 · 上单/打野 | 已迁移 | 多段重施、位移、硬控 | [jax/README.md](jax/README.md) |
| `jayce` | 未来守护者 | 战士 · 上单 | 已迁移 | 双形态/多技能、位移、硬控、持续伤害 | [jayce/README.md](jayce/README.md) |
| `jhin` | 烬 | 射手 · ADC | 已迁移 | 充能/弹药、多段重施、潜行、斩杀 | [jhin/README.md](jhin/README.md) |
| `jinx` | 爆莉 | 射手 · ADC | 已迁移 | 全球流、斩杀、硬控 | [jinx/README.md](jinx/README.md) |
| `kaisa` | 卡莎 | 射手 · ADC | 已迁移 | 潜行、斩杀、位移、护盾、硬控 | [kaisa/README.md](kaisa/README.md) |
| `kalista` | 复仇之矛 | 射手 · ADC | 已迁移 | 充能/弹药、召唤物/分身、位移、硬控 | [kalista/README.md](kalista/README.md) |
| `karma` | 扇子妈 | 法师/辅助 · 中单/辅助 | 已迁移 | 护盾、治疗、硬控 | [karma/README.md](karma/README.md) |
| `katarina` | 卡特琳娜 | 刺客 · 中单 | 已迁移 | 位移、复活/减CD | [katarina/README.md](katarina/README.md) |
| `kayle` | 凯尔 | 战士/法师 · 上单 | 已迁移 | 斩杀、治疗 | [kayle/README.md](kayle/README.md) |
| `kayn` | 凯隐 | 战士/刺客 · 打野 | 已迁移 | 双形态/多技能、多段重施、全球流、斩杀、不可选中 | [kayn/README.md](kayn/README.md) |
| `kennen` | 凯南 | 法师 · 上单 | 已迁移 | 位移、硬控 | [kennen/README.md](kennen/README.md) |
| `khazix` | 卡兹克 | 刺客 · 打野 | 已迁移 | 潜行、位移、治疗、硬控 | [khazix/README.md](khazix/README.md) |
| `kindred` | 千珏 | 射手 · 打野 | 已迁移 | 斩杀、位移、治疗、硬控 | [kindred/README.md](kindred/README.md) |
| `kled` | 克烈 | 战士 · 上单 | 已迁移 | 双形态/多技能、弹道拦截/反弹、位移、护盾、硬控 | [kled/README.md](kled/README.md) |
| `leblanc` | 乐芙兰 | 刺客/爆发 · 中单 | 已迁移 | 链条/禁区、召唤物/分身、潜行、位移、硬控 | [leblanc/README.md](leblanc/README.md) |
| `leesin` | 李青 | 战士/刺客 · 打野 | 已迁移 | 潜行、斩杀、位移、护盾、治疗 | [leesin/README.md](leesin/README.md) |
| `leona` | 蕾欧娜 | 坦克/辅助 · 辅助 | 已迁移 | 护盾、硬控 | [leona/README.md](leona/README.md) |
| `lissandra` | 冰晶凤凰 | 法师 · 中单 | 已迁移 | 位移、治疗、硬控 | [lissandra/README.md](lissandra/README.md) |
| `lucian` | 卢锡安 | 射手 · ADC | 已迁移 | 位移、护盾、治疗、复活/减CD | [lucian/README.md](lucian/README.md) |
| `lulu` | 璐璐 | 辅助/法师 · 辅助 | 已迁移 | 护盾、硬控 | [lulu/README.md](lulu/README.md) |
| `lux` | 拉克丝 | 法师/辅助 · 中单/辅助 | 已迁移 | 多段重施、护盾、硬控 | [lux/README.md](lux/README.md) |
| `malzahar` | 马尔扎哈 | 法师 · 中单 | 已迁移 | 硬控、持续伤害 | [malzahar/README.md](malzahar/README.md) |
| `maokai` | 茂凯 | 坦克/战士 · 上单/打野/辅助 | 已迁移 | 硬控 | [maokai/README.md](maokai/README.md) |
| `masteryi` | 易大师 | 刺客/战士 · 上单/打野 | 已迁移 | 治疗 | [masteryi/README.md](masteryi/README.md) |
| `mel` | 梅尔 | 法师/辅助 · 中单/辅助 | 已迁移 | 弹道拦截/反弹、斩杀、硬控 | 原创扩展 |
| `mel` | 梅尔 | 法师/辅助 · 中单/辅助 | 已迁移 | 弹道拦截/反弹、斩杀、硬控 | 原创扩展 |
| `milio` | 米利奥 | 辅助 · 辅助 | 已迁移 | 护盾、治疗、硬控 | [milio/README.md](milio/README.md) |
| `missfortune` | 女枪 | 射手 · ADC | 已迁移 | 持续伤害 | [missfortune/README.md](missfortune/README.md) |
| `mordekaiser` | 莫德凯撒 | 战士/法系重装 · 上单/中单 | 已迁移 (soot 玄) | 多段重施、护盾、治疗、持续伤害、复活/减CD | [mordekaiser/README.md](mordekaiser/README.md) |
| `morgana` | 莫甘娜 | 辅助/法师 · 辅助/中单 | 已迁移 | 链条/禁区、斩杀、护盾、治疗、硬控 | [morgana/README.md](morgana/README.md) |
| `naafiri` | 纳菲理 | 刺客 · 中单/打野 | 已迁移 | 斩杀、位移、护盾 | [naafiri/README.md](naafiri/README.md) |
| `nami` | 娜美 | 辅助/法师 · 辅助 | 已迁移 | 治疗、硬控 | [nami/README.md](nami/README.md) |
| `nasus` | 沙漠死神 | 战士/坦克 · 上单 | 已迁移 | 治疗、持续伤害、复活/减CD | [nasus/README.md](nasus/README.md) |
| `nautilus` | 诺提勒斯 | 坦克/辅助 · 辅助 | 已迁移 | 护盾、硬控、持续伤害 | [nautilus/README.md](nautilus/README.md) |
| `neeko` | 妮蔻 | 法师/爆发 · 中单/辅助 | 已迁移 | 偷取/附身、召唤物/分身、潜行、位移、硬控 | [neeko/README.md](neeko/README.md) |
| `nidalee` | 奈德丽 | 刺客/战士 · 打野 | 已迁移 | 双形态/多技能、位移、治疗、持续伤害 | [nidalee/README.md](nidalee/README.md) |
| `nilah` | 妮拉 | 战士/刺客 · ADC/中单 | 已迁移 | 位移、护盾、治疗、硬控、复活/减CD | [nilah/README.md](nilah/README.md) |
| `nocturne` | 梦魇 | 刺客/战士 · 打野 | 已迁移 | 链条/禁区、全球流、位移、治疗、硬控 | [nocturne/README.md](nocturne/README.md) |
| `nunu` | 努努和威朗普 | 坦克/辅助 · 打野/辅助 | 已迁移 | 护盾、治疗、硬控 | [nunu/README.md](nunu/README.md) |
| `olaf` | 奥拉夫 | 战士/坦克 · 上单/打野 | 已迁移 | 护盾、治疗、复活/减CD | [olaf/README.md](olaf/README.md) |
| `orianna` | 奥莉安娜 | 法师/辅助 · 中单/辅助 | 已迁移 | 护盾、硬控 | [orianna/README.md](orianna/README.md) |
| `ornn` | 奥恩 | 坦克/战士 · 上单 | 已迁移 | 位移、硬控、持续伤害 | [ornn/README.md](ornn/README.md) |
| `pantheon` | 潘森 | 战士/刺客 · 上单/打野 | 已迁移 | 位移、护盾、硬控、持续伤害 | [pantheon/README.md](pantheon/README.md) |
| `pyke` | 派克 | 刺客/辅助 · 辅助 | 已迁移 | 潜行、斩杀、位移、治疗、硬控 | [pyke/README.md](pyke/README.md) |
| `qiyana` | 奇亚娜 | 刺客/战士 · 中单 | 已迁移 | 潜行、位移、硬控 | [qiyana/README.md](qiyana/README.md) |
| `quinn` | 奎因 | 射手/刺客 · 上单/打野 | 已迁移 | 位移、硬控 | [quinn/README.md](quinn/README.md) |
| `rakan` | 洛 | 辅助 · 辅助 | 已迁移 | 护盾、治疗、硬控 | [rakan/README.md](rakan/README.md) |
| `rammus` | 拉莫斯 | 坦克/辅助 · 打野/辅助 | 已迁移 | 位移、硬控 | [rammus/README.md](rammus/README.md) |
| `reksai` | 雷克塞 | 战士/打野 · 打野 | 已迁移 | 双形态/多技能、位移、治疗 | [reksai/README.md](reksai/README.md) |
| `rell` | 芮尔 | 坦克/辅助 · 辅助 | 已迁移 | 位移、护盾、硬控、持续伤害 | [rell/README.md](rell/README.md) |
| `renata` | 瑞兹 | 辅助/法师 · 辅助 | 已迁移 | 护盾、硬控、复活/减CD | [renata/README.md](renata/README.md) |
| `renekton` | 鳄鱼 | 战士/坦克 · 上单 | 已迁移 | 多段重施、斩杀、位移、护盾、治疗 | [renekton/README.md](renekton/README.md) |
| `rengar` | 雷恩加尔 | 刺客/战士 · 打野/上单 | 已迁移 | 潜行、位移、治疗、硬控 | [rengar/README.md](rengar/README.md) |
| `riven` | 锐雯 | 战士/刺客 · 上单 | 已迁移 (shard 缺) | 多段重施、斩杀、位移、护盾、治疗 | [riven/README.md](riven/README.md) |
| `rumble` | 兰博 | 法师/战士 · 上单 | 已迁移 | 充能/弹药、护盾、持续伤害 | [rumble/README.md](rumble/README.md) |
| `ryze` | 瑞兹 | 法师/战士 · 中单 | 已迁移 | 硬控 | [ryze/README.md](ryze/README.md) |
| `samira` | 莎弥拉 | 射手/刺客 · ADC/辅助 | 已迁移 | 弹道拦截/反弹、位移 | [samira/README.md](samira/README.md) |
| `sejuani` | 瑟庄妮 | 坦克/战士 · 打野/辅助 | 已迁移 | 位移、硬控 | [sejuani/README.md](sejuani/README.md) |
| `senna` | 赛娜 | 射手/辅助 · ADC/辅助 | 已迁移 | 潜行、全球流、护盾、治疗、硬控 | [senna/README.md](senna/README.md) |
| `seraphine` | 萨勒芬妮 | 辅助/法师 · ADC/辅助 | 已迁移 | 护盾、治疗、硬控 | [seraphine/README.md](seraphine/README.md) |
| `sett` | 瑟提 | 战士/坦克 · 上单 | 已迁移 (brawl 魁) | 位移、护盾、硬控 | [sett/README.md](sett/README.md) |
| `shaco` | 萨科 | 刺客 · 打野/辅助 | 已迁移 | 潜行、斩杀、位移、硬控 | [shaco/README.md](shaco/README.md) |
| `shen` | 慎 | 坦克/战士 · 上单/辅助 | 已迁移 | 全球流、位移、护盾、硬控 | [shen/README.md](shen/README.md) |
| `shyvana` | 希瓦娜 | 战士/打野 · 打野/上单 | 已迁移 | 双形态/多技能、护盾、硬控 | [shyvana/README.md](shyvana/README.md) |
| `singed` | 辛吉德 | 坦克/法师 · 上单 | 已迁移 | 硬控、持续伤害 | [singed/README.md](singed/README.md) |
| `sion` | 赛恩 | 坦克/战士 · 上单/打野 | 已迁移 | 全球流、位移、护盾、治疗、硬控 | [sion/README.md](sion/README.md) |
| `sivir` | 希维尔 | 射手 · ADC | 已迁移 | 回旋/环绕弹道、护盾、治疗 | [sivir/README.md](sivir/README.md) |
| `skarner` | 斯卡纳 | 坦克/战士 · 打野/上单 | 已迁移 | 全球流、位移、护盾、硬控 | [skarner/README.md](skarner/README.md) |
| `smolder` | 斯莫德 | 射手 · ADC | 已迁移 | 全球流、位移、硬控 | [smolder/README.md](smolder/README.md) |
| `sona` | 琴女 | 辅助/法师 · 辅助 | 已迁移 | 护盾、治疗、硬控、复活/减CD | [sona/README.md](sona/README.md) |
| `soraka` | 索拉卡 | 辅助/法师 · 辅助 | 已迁移 | 链条/禁区、全球流、治疗、硬控 | [soraka/README.md](soraka/README.md) |
| `swain` | 斯维因 | 法师/坦克 · 中单/辅助 | 已迁移 | 多段重施、召唤物/分身、治疗、持续伤害 | [swain/README.md](swain/README.md) |
| `sylas` | 塞拉斯 | 法师/刺客 · 中单/打野 | 已迁移 | 偷取/附身、多段重施、链条/禁区、召唤物/分身、斩杀 | [sylas/README.md](sylas/README.md) |
| `syndra` | 辛德拉 | 法师 · 中单 | 已迁移 | 硬控 | [syndra/README.md](syndra/README.md) |
| `tahm_kench` | 塔姆 | 坦克/辅助 · 上单/辅助 | 已迁移 | 潜行、位移、护盾、治疗、硬控 | [tahm_kench/README.md](tahm_kench/README.md) |
| `taliyah` | 塔莉垭 | 法师 · 打野/中单 | 已迁移 | 位移、硬控 | [taliyah/README.md](taliyah/README.md) |
| `talon` | 泰隆 | 刺客 · 中单 | 已迁移 | 回旋/环绕弹道、潜行、不可选中、位移、治疗 | [talon/README.md](talon/README.md) |
| `taric` | 塔里克 | 辅助/坦克 · 辅助 | 已迁移 | 充能/弹药、护盾、治疗、硬控 | [taric/README.md](taric/README.md) |
| `teemo` | 提莫 | 射手/法师 · 上单 | 已迁移 | 充能/弹药、潜行、持续伤害 | [teemo/README.md](teemo/README.md) |
| `thresh` | 锤石 | 辅助 · 辅助 | 已迁移 | 多段重施、链条/禁区、位移、护盾、硬控 | [thresh/README.md](thresh/README.md) |
| `tristana` | 崔丝塔娜 | 射手 · ADC | 已迁移 | 位移、硬控 | [tristana/README.md](tristana/README.md) |
| `trundle` | 特朗德尔 | 战士/坦克 · 上单/打野 | 已迁移 | 治疗、硬控 | [trundle/README.md](trundle/README.md) |
| `tryndamere` | 泰达米尔 | 战士/刺客 · 上单 | 已迁移 | 位移、治疗 | [tryndamere/README.md](tryndamere/README.md) |
| `twisted_fate` | 崔斯特 | 法师/射手 · 中单/ADC | 已迁移 | 全球流、硬控 | [twisted_fate/README.md](twisted_fate/README.md) |
| `twitch` | 图奇 | 射手/刺客 · ADC | 已迁移 | 潜行 | [twitch/README.md](twitch/README.md) |
| `udyr` | 乌迪尔 | 战士/坦克 · 上单/打野 | 已迁移 | 双形态/多技能、多段重施、护盾、治疗、硬控 | [udyr/README.md](udyr/README.md) |
| `urgot` | 乌加斯 | 战士/射手 · 上单 | 已迁移 | 斩杀、位移、护盾、硬控 | [urgot/README.md](urgot/README.md) |
| `varus` | 韦鲁斯 | 射手/炮手 · ADC | 已迁移 | 链条/禁区、硬控 | [varus/README.md](varus/README.md) |
| `vayne` | 薇恩 | 射手/刺客 · ADC | 已迁移 | 潜行、位移、硬控 | [vayne/README.md](vayne/README.md) |
| `veigar` | 维迦 | 法师/刺客 · 中单 | 已迁移 | 斩杀、硬控 | [veigar/README.md](veigar/README.md) |
| `velkoz` | 维克兹 | 法师 · 辅助/中单 | 已迁移 | 充能/弹药、多段重施、硬控、持续伤害 | [velkoz/README.md](velkoz/README.md) |
| `vex` | 薇古丝 | 法师 · 中单 | 已迁移 | 斩杀、位移、护盾、硬控 | [vex/README.md](vex/README.md) |
| `vi` | 蔚 | 战士/刺客 · 打野 | 已迁移 | 位移、护盾、硬控 | [vi/README.md](vi/README.md) |
| `viego` | 佛耶戈 | 战士/刺客 · 上单/打野 | 已迁移 | 偷取/附身、潜行、斩杀、位移、治疗 | [viego/README.md](viego/README.md) |
| `viktor` | 维克托 | 法师 · 中单 | 已迁移 | 护盾、硬控、持续伤害 | [viktor/README.md](viktor/README.md) |
| `vladimir` | 弗拉基米尔 | 法师/战士 · 中单 | 已迁移 | 治疗 | [vladimir/README.md](vladimir/README.md) |
| `volibear` | 沃里克 | 战士/坦克 · 上单/打野 | 已迁移 (storm 霆) | 多段重施、位移、护盾、治疗、硬控 | [volibear/README.md](volibear/README.md) |
| `warwick` | 沃里克 | 战士/打野 · 打野 | 已迁移 | 多段重施、全球流、治疗、硬控 | [warwick/README.md](warwick/README.md) |
| `wukong` | 悟空 | 战士 · 上单/打野 | 已迁移 | 召唤物/分身、位移、硬控 | [wukong/README.md](wukong/README.md) |
| `xayah` | 霞 | 射手 · ADC | 已迁移 | 全球流、位移、硬控 | [xayah/README.md](xayah/README.md) |
| `xerath` | 泽拉斯 | 法师/炮台 · 中单/辅助 | 已迁移 | 硬控 | [xerath/README.md](xerath/README.md) |
| `yasuo` | 亚索 | 战士/刺客 · 上单/中单/ADC | 已迁移 | 弹道拦截/反弹、位移、护盾、硬控 | [yasuo/README.md](yasuo/README.md) |
| `yone` | 永恩 | 战士/刺客 · 上单/中单 | 已迁移 | 全球流、护盾、硬控 | [yone/README.md](yone/README.md) |
| `yorick` | 约里克 | 战士/坦克 · 上单 | 已迁移 | 治疗、硬控、复活/减CD | [yorick/README.md](yorick/README.md) |
| `yuumi` | 悠米 | 辅助/法师 · 辅助 | 已迁移 | 偷取/附身、不可选中、护盾、治疗 | [yuumi/README.md](yuumi/README.md) |
| `zac` | 扎克 | 坦克/战士 · 打野 | 已迁移 | 治疗、硬控、复活/减CD | [zac/README.md](zac/README.md) |
| `zed` | 劫 | 刺客 · 打野/中单 | 已迁移 | 多段重施、召唤物/分身 | [zed/README.md](zed/README.md) |
| `zeri` | 泽丽 | 射手 · ADC | 已迁移 | 位移 | [zeri/README.md](zeri/README.md) |
| `ziggs` | 吉格斯 | 法师/炮台 · ADC/中单 | 已迁移 | 位移、硬控 | [ziggs/README.md](ziggs/README.md) |
| `zilean` | 时光守护者 | 法师/辅助 · 中单/辅助 | 已迁移 | 复活/减CD | [zilean/README.md](zilean/README.md) |
| `zoe` | 佐杨 | 法师/刺客 · 中单 | 已迁移 | 偷取/附身、护盾、硬控 | [zoe/README.md](zoe/README.md) |
| `zyra` | 荆棘之兴 | 法师/辅助 · 辅助/中单 | 已迁移 | 硬控 | [zyra/README.md](zyra/README.md) |
