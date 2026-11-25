# 联机平台架构

标记：【定】按此做 · 【测】有数据 · 【猜】默认值，待验证 · 【问】等用户定（括号内是默认）。

## 1. 进程
```
官网 (静态+岛) ─┐ HTTPS JSON + SSE           ┌─ PostgreSQL
客户端 (Zig) ───┼──> control 控制面 ──────────┤
   │            │      │  ▲ 内部 HTTP(签名)   └─ 邮件
   │ UDP        │      ▼  │ 心跳/战绩
   └───────────────> gamed 对局进程 (Zig，每机 1 个，内含 N 局)
   └─ 局域网：同一个 gamed 嵌在主机客户端里，UDP 广播发现，不经控制面
```
| 进程 | 语言 | 状态 | 重启影响 |
| --- | --- | --- | --- |
| web | TS【问（Astro 静态）】 | 无 | 无 |
| control | TS/Node【问】 | 全在 PG；内存只有 SSE 连接 | 客户端重连 |
| gamed | Zig【定】 | 对局在内存 | 停止接新局，等对局结束再退；崩溃则该机对局作废不计分 |
| client | Zig | 预测与插值 | 断线可回局 |

- gamed 只信控制面签名，不连数据库；控制面不碰对局逻辑。
- `src/sim` 只有一份：单机、局域网、gamed、回放、客户端预测共用。

## 2. 协议复用【定】
| 层 | 唯一源 | 另一端怎么得到 |
| --- | --- | --- |
| 对局线（UDP、回放） | Zig 类型本身，`net/codec.zig` 编译期展开 | 客户端与 gamed 编译同一文件；网页回放用 wasm32 编译同一文件 |
| 控制面 JSON | `net/api.zig` 的类型与 `routes` 表 | `zig build proto` → `web/proto/gen.ts`（类型、校验表、路由表） |
| 数值与枚举 | `sim/data.zig`、`sim/types.zig` | 被 api.zig 引用后一并生成 |

- 裸 `f32` 上线是编译错误；每个数必须选范围和精度。位置 = 2×17 位，1/8 单位。
- 布局指纹 = 类型结构的 FNV64；握手先比指纹，不同即 `version_mismatch`。布局改动必须同改黄金字节测试。
- 服务端施加的命令一律是解码后的值，所以客户端、服务器、回放看到的逐位相同。
- 未知字段、越界、尾随字节都拒绝。`api.zig` 只增不改；破坏性改动开 `/v2`。

## 3. 网络模型【定】
权威服务器 + 快照差量，不用锁步：视野必须由服务器裁剪；锁步等最慢者；跨平台浮点不保证一致。

| 项 | 取值 |
| --- | --- |
| 模拟 | 30Hz 固定步；快照 30Hz，弱网降 15Hz【猜】 |
| 传输 | UDP，单包 ≤1200 字节，不依赖 IP 分片；可靠流与不可靠快照同包 |
| 包头 | 连接 id、序号 u16、确认 u16 + 32 位位图；AEAD（XChaCha20-Poly1305，std.crypto） |
| 握手 | 连接令牌由控制面 Ed25519 签发：match、seat、过期、密钥；无状态 cookie 防反射放大 |
| 命令 | 每包重发未确认命令（平均 3.3 字节/条【测】），序号去重；每席令牌桶限速 |
| 快照 | 以客户端已确认的快照为基线做字段级差量；每席环形存 32 份；基线过期发全量 |
| 可见性 | 视野裁剪在编码之前；看不见的实体不发。净 id 按席分配，实体句柄不泄露生成信息 |
| 优先级 | 超预算时按 距离×类型×饥饿时间 排序，自己与敌方英雄必发 |
| 事件 | `sim.Event` 改成可编码版本（指针换成英雄+技能号），附 tick，去重 |
| 客户端 | 他人插值 100ms（自适应 2–4 快照）；自己移动预测+回滚校正；技能只预测前摇动画，不预测命中 |
| 时钟 | 往返估计 + 命令提前量，目标服务端缓冲 1–2 tick |
| 断线 | 60 秒内凭原令牌回局，期间机器人接管【猜】 |
| 带宽目标 | 下行 ≤ 12 KB/s·人，上行 ≤ 3 KB/s·人【猜】 |

## 4. gamed 性能
基线【测，M 系列 8 核，safe 构建，10 分钟机器人局】：tick p50 26µs、p99 437µs、最大 1.8ms；每局 World 3.7MB + Nav 6.2MB；命令编解码一来回 85ns。

| 手段 | 做法 |
| --- | --- |
| 线程 | 1 收发线程/网卡队列 + W 个工作线程；一局固定属于一个工作线程，局内无锁；跨线程只有 SPSC 环 |
| 调度 | 每局 tick 相位错开；超时按 EDF 追赶；连续超 3 tick 上报并拒新局 |
| 系统调用 | Linux：recvmmsg/sendmmsg + SO_REUSEPORT + UDP GSO；io_uring 为第二实现，同一 `Transport` 接口；macOS 走 std.Io |
| 内存 | 每局一块 arena，开局定容，tick 内零分配（测试用失败分配器守住）；局结束整块归还到池 |
| Nav | 可走性位图全局共享只读 + 每局差量；A* 的 g/stamp/heap 归工作线程，不归局 → 每局 ≤0.2MB |
| World | 按组件实际上限定容（英雄 6、塔 22…）而不是每组件 2048 → 目标 ≤0.8MB |
| 热点 | p99 来自寻路：每 tick 寻路预算 + 排队；分离用均匀网格；`seen` 每 tick 每队算一次成位集 |
| 快照 | 每局先量化一次成 SoA，再按席差量：同队共享视野位集，SIMD 比较 |
| 布局 | 热组件 SoA、冷字段（`Buff.stats` 等）外移；保持 `Game` API 不变 |
| 防护 | 每 IP 连接限速、未认证零回包放大、解码全程边界检查、模糊测试常驻 |
| 观测 | tick 直方图、每席丢包/RTT/带宽、每局内存；Prometheus 文本口；USDT 可选 |
| 发布 | SIGTERM 排空；二进制自带指纹，控制面只派同指纹的局 |

容量目标：单核 ≥300 局、每局 ≤1.5MB（含快照环）【猜】，由 `net -- load` 验收。
固定约束，现在就定，之后不改：局内单线程、无全局可变状态（`terrain.ensure()` 在起线程前调用）、不在 tick 里做 IO、命令是唯一输入。

## 5. 局域网【定】
- 主机客户端内嵌 gamed（同代码、单工作线程），玩家与本机之间也走真实 UDP 环回。
- 发现：UDP 广播 + IPv6 组播，端口 27600，每秒一次 `{指纹, 房间, 人数, 端口}`；也可手输 IP。
- 无账号：令牌由主机临时密钥签发；可设房间密码；不计 rank，不上传战绩。

## 6. 数据库
PostgreSQL 17【问】。无 Redis：在线态与排队进 PG（UNLOGGED 表 + LISTEN/NOTIFY），单机能到数千在线【猜】。

| 表 | 要点 |
| --- | --- |
| account | id uuidv7；name citext 唯一；status；created_at |
| credential | account_id；email citext 唯一；argon2id 串；verified_at；与 account 分表，读档案碰不到密码 |
| email_token | sha256(token)；用途 verify/reset；过期；单次使用 |
| session | sha256(token) 主键；平台；过期；撤销；last_seen 只按分钟写 |
| friendship | (lo_id, hi_id) 主键且 lo<hi；state；requester；屏蔽另表 block |
| room / room_seat | code 唯一（未关闭的部分索引）；seat 以 (room,team,slot) 为主键；一人一席唯一索引；version 乐观锁 |
| queue_ticket | 一人一张（唯一索引）；`FOR UPDATE SKIP LOCKED` 取；UNLOGGED |
| season / rating | (account,season) 主键；mu、sigma、tier、division、points |
| match | id；mode；proto 指纹；server；状态机 allocating→running→finished/void；按月分区 |
| match_player | (match,account)；席位、战绩、points_delta；按 account,started_at 建索引 |
| match_result_inbox | match 主键；gamed 上报原文；结算幂等 |
| rating_event | 只增；结算前后值，rating 可由它重算 |
| server | gamed 心跳、容量、指纹、排空标志 |
| outbox | 邮件与推送；与业务同事务写入，后台投递 |
| audit_log | 登录、改密、封禁；只增，按月分区 |

规则：外键齐全；时间 timestamptz；枚举用 CHECK；所有写有幂等键；迁移只前进、先扩后缩、`lock_timeout` 2s；每条迁移在 CI 上对上一版代码跑一遍。应用角色无 DDL 权限。每日基础备份 + WAL 归档，每月演练恢复。测试用 PGlite（无需安装 PG），CI 再对真 PG 跑一遍。

## 7. 控制面
- 鉴权：邮箱 + 密码，argon2id（19MiB、t=2、p=1）；不透明会话令牌 32 字节，库内只存哈希；网页 HttpOnly + SameSite=Lax cookie，客户端存系统钥匙串。
- 注册与找回一律同样回应，不泄露邮箱是否存在；按 IP 与邮箱双重限速；改密撤销全部会话；未验证邮箱不能加好友、进房、排位。
- 好友：请求/接受/删除/屏蔽；在线态经 SSE 推送，只推给已接受的好友。
- 房间：6 位邀请码、换座、机器人席、房主踢人、密码；全员 ready 且房主开始 → 分配。
- 匹配：每秒一轮；以 mu 为主、等待时间放宽窗口；组队取最高与平均折中。对局数不足时不塞机器人。
- 段位：内部 OpenSkill（mu/sigma），对外 7 档（陶→坯→釉→窑→裂→金缮→月）；定级 5 局；掉线作废与惩罚分开记【猜】。
- 分配：选同指纹、未排空、最空的 gamed；下发席位与令牌公钥；10 秒无应答换机。
- 结算：gamed 带签名上报 + 回放；inbox 幂等；rating 在单事务内更新。

## 8. Agent 自验工具链【定】
约定：每条命令无交互、可重放（给种子）、末行一个 JSON 且含 `ok`、退出码一致；失败输出带复现命令。
| 命令 | 证明 | 阶段 |
| --- | --- | --- |
| `zig build check-core` | 测试+lint+符号+协议不过期+TS 校验；不需 GPU | 1 |
| `zig build net -- fingerprint` | 布局指纹 | 1 |
| `zig build net -- record F seed min humans` / `verify F` | 同输入逐位重放；报第一个分叉 tick | 1 |
| `zig build net -- bench` | tick p50/p99、编解码、每局内存 | 1 |
| `net -- soak` | 进程内服务器+机器人客户端，虚拟时钟，丢包/抖动/乱序/重复；断言状态收敛、带宽 | 2 |
| `net -- fog` | 把每席收到的字节解码，断言无不可见实体 | 2 |
| `net -- load` | 真 UDP，N 局满员，报 p99 与内存 | 2 |
| `look -- net:PROFILE` | 带网络的客户端出图（延迟 0/80/200ms） | 3 |
| `pnpm ctl` | 起 PGlite+控制面+假邮箱，跑场景脚本（注册→好友→房间→结算） | 4–5 |
| `pnpm db:check` | 迁移从零、从上一版、schema 快照差异、慢查询 EXPLAIN | 4 |
| `pnpm e2e` | 官网 + 控制面 + gamed + 无头客户端整条链 | 6 |

## 9. CI/CD
| 触发 | 做什么 |
| --- | --- |
| push / PR | Linux：check-core、记录并重放 2 个种子；以后加 web、db、soak |
| 手动 | macOS 完整 `zig build check`（私有库 macOS 分钟计费 10 倍，故不自动） |
| 每夜 | 长模糊、soak 矩阵、基准与上次比（退步 >15% 失败） |
| tag v* | 可复现构建 gamed（静态 musl）、control 镜像、mac 客户端；SBOM + 签名；staging 自动、生产人工批准 |
发布：迁移（扩）→ control 滚动 → gamed 新旧并存按指纹分流、旧的排空 → 迁移（缩）。回滚 = 指回旧镜像，库向后兼容一版。第三方 action 按提交 SHA 固定；部署走 OIDC，不存长期密钥。

## 10. 阶段（每段单独可验收）
| 段 | 内容 | 验收 |
| --- | --- | --- |
| 1 | 位编解码、命令线、api.zig→TS、席位名单、状态哈希、录制重放、模糊、CI | check-core；record+verify；改一处数值 verify 必报分叉 |
| 2 | 传输、握手、快照差量、视野裁剪、gamed、内存瘦身 | soak 在 5% 丢包 + 100ms 抖动下收敛；fog；load 达标 |
| 3 | 客户端联网（预测/插值/重连）+ 局域网 | 两进程同机打完一局；look net 图；拔线回局 |
| 4 | DB、迁移、鉴权、好友、SSE | ctl 场景；db:check；越权与限速用例 |
| 5 | 房间、匹配、段位、分配、结算 | ctl：6 个无头客户端排位到结算；重复上报不重复计分 |
| 6 | 官网（首页、账号、下载、战绩、回放） | e2e；Lighthouse ≥95；截图 |
| 7 | 打包、部署、备份演练、监控 | staging 一键起、回滚演练、恢复演练 |

## 11. 待定【问】
| 问题 | 默认 | 影响 |
| --- | --- | --- |
| 控制面语言 | TypeScript/Node（直接用 gen.ts，生态成熟） | 阶段 4 |
| 数据库 | PostgreSQL | 阶段 4 |
| 玩家地区与托管 | 一台 VPS + Docker Compose + Caddy，海外区 | 阶段 7；大陆需备案 |
| 邮件 | Resend，开发用本地假邮箱 | 阶段 4 上线 |
| 3v3 还是 5v5 | 3v3，协议按 `team_size` 编译期展开 | 匹配、带宽 |
| 首发平台 | macOS 客户端 + Linux 服务端 | CI 矩阵 |
