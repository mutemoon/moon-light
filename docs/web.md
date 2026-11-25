# 网页与控制面

| 目录 | 内容 |
| --- | --- |
| web/proto | 由 `zig build proto` 生成的契约 + 校验、调用、票据封装 |
| web/server | 控制面：Hono on ocd；D1（Drizzle）、Durable Objects、KV |
| web/site | 官网：首页、账号、排行、战绩（Vite + React）。大厅与开房在客户端 |

约定跟随 `~/Documents/GitHub/workspace/AGENTS.md`：无注释、无 any/`!`、按领域分目录、迁移由 drizzle-kit 生成。

## 命令（在 web/ 下）
| 命令 | 作用 |
| --- | --- |
| `pnpm install` | 装依赖 |
| `pnpm run check` | 类型检查 + 测试 + 构建；收工必过 |
| `pnpm -C server dev` / `pnpm -C site dev` | 本地起控制面 8790 / 网页 5391 |
| `pnpm -C server db:generate` | 改 schema 后生成迁移 |
| `zig build gamed net-tools` | 真对局进程测试需要的两个程序；缺了该测试会跳过 |

测试起真 workerd（wrangler dev）+ 临时 D1，不打桩；邮件从日志取链接。失败看日志：`MOON_LOG=1 node --test tests/flows.test.ts`。

## 分工
官网只有首页、账号、排行、战绩。好友、开房、排队、进对局都在客户端大厅（`src/lobby.zig`）。
空座就是空座：房主手动加机器人，开局时空座以位图写进票据。投降规则见 `src/sim/surrender.zig`。
客户端用 `--control 网址` 或构建参数 `-Dcontrol=网址` 指定控制面；默认连正式服，`-Dcontrol=` 置空则无大厅。会话存在 `~/.moon-moba-session`（仅本人可读）。

## 控制面结构
| 对象 | 职责 |
| --- | --- |
| Hub（每账号一个） | WebSocket 推送、在线态、唯一活动（房间/排队/对局三选一，原子占用） |
| RoomDirectory（单例） | 公开房间列表；私有房不登记 |
| RoomObject（每房码一个） | 座位、密码、房主、开局；30 分钟无操作解散 |
| QueueObject（单例） | 每秒一轮配对；窗口 200 分起每秒宽 10 分；人数 `RANKED_SIZE` |
| Fleet（单例） | 对局服务器心跳；15 秒无心跳不派局，90 秒判失联并作废其对局 |
| Limiter（每键一个） | 令牌桶限速 |

- 加接口：改 `src/net/api.zig` → `zig build proto` → `server/src/index.ts` 里 `bind(app, 名字, …)`。请求与响应两头都校验。
- 结算幂等：第一条语句抢 `settled_by`，其余语句都以它为条件，同一 batch 内原子。
- 票据：AES-GCM 封装，布局由 Zig 生成；测试要求与 Zig 逐字节相同。
- 段位：Elo（定级 5 局 K=48，之后 24），只有排位局计分，自定义不计。

## 上线前必须
1. 换 `FLEET_KEY`（64 位十六进制），同时给 gamed 的 `MOON_FLEET_KEY`；示例值只用于本地。
2. `MAIL_MODE=aliyun` 与 `MAIL_FROM`、阿里云密钥；否则收不到验证邮件。
3. nginx 必须覆盖 `X-Real-IP`，限速靠它。
4. 用 HTTPS：密码与会话不能走明文。备案前没有域名证书时不要对外开放注册。
