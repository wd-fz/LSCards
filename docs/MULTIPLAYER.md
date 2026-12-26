# 好友联机与房间协议 · 1.6.1

## 开始一局

| 设备 | 公网房间 | 局域网房间 |
| --- | --- | --- |
| 原生客户端 | 创建、输入邀请码、重连 | 内置房主服务、附近房间、手动地址、重连 |
| [网页](https://cards.wd-fz.org/) | 创建、输入邀请码、重连 | 无入口，网页传输层也拒绝局域网地址 |

<p>
  <a href="images/friends-native.png"><img src="images/friends-native.png" alt="原生客户端可以在公网与局域网之间切换" width="48%"></a>
  <a href="images/friends-web.png"><img src="images/friends-web.png" alt="网页只有公网房间和邀请码入口" width="48%"></a>
</p>

1. 两人先选择同一套规则。要玩自制模组，房主先在工坊导出 `.kpack`，好友自行导入并启用。房间不会下载或执行对方提供的模组文件。
2. 打开「好友联机」。公网房主点击「创建房间」，将 10 位邀请码发给好友。字母不区分大小写，可以保留中间的短横线。邀请码只用于找到房间和领取空座。
3. 两人选择卡组并准备。点击自己的座位或「更换卡组」重新选牌，系统会自动取消自己的准备。房主在双方就绪后点击「进入战场」。第一局随机决定先手，下一局交换先后手。
4. 点击手牌看详情，拖动出牌。换牌和行动按当前回合执行。在「对局菜单」中可以认输，即使当前是对方的回合。打开菜单不会暂停对方。
5. 对局结束自动回到原房间，保留邀请码、战报和战况图。双方可以各自更换卡组或沿用原卡组。一人点「再来一局」，另一人点「接受再战」即以新种子开局。等待期间可以撤回邀请，更换卡组也会撤回邀请。退出后可在「好友联机 → 联机战绩」查看当前模组的胜负和最近 10 场回放。

### 断网也能玩的局域网

两台原生设备连接同一路由器或热点。无需互联网、DNS 或公网账号。在「局域网」下创建房间，好友从「附近的房间」直接加入。房主会显示 IPv4 地址和随机端口，找不到广播时可手动输入，例如 `192.168.1.8:42716`，再填写邀请码。

- 原生服务使用 IPv4 WebSocket 和 UDP。发现端向 UDP `42715` 发送 `LSC1? <16位随机十六进制数>`。有空座的房主单播返回 `LSC1! <相同随机数> <TCP端口> <邀请码> <规则哈希>`。来访地址从数据报来源取得。回复不含重连密钥。
- 只在打开局域网页面时搜索，约每 6 秒刷新一次。网络权限、系统对广播的限制或端口占用可能影响自动发现。允许本地网络访问，检查无线客户端隔离和防火墙。封锁设备间所有通信的访客 Wi-Fi 也会阻断手动连接。
- 输入的地址只接受私网、链路本地、共享地址段或回环 IPv4 及端口。服务端拒绝带 Origin 的浏览器请求。房主和访客都通过实际 WebSocket 连接，房主自己的客户端走回环。
- **只在可信局域网开房。** 附近设备能发现未满房间，局域网 WS 没有 TLS。明文流量可能被同网设备读取或篡改。不要对公网转发端口。房主应保持应用在前台，关闭房间或结束房主进程会移除内存中的对局，访客无法独立接管。

### 断线与记录

- 短暂断线后房间阻止新操作，客户端按 1、2、4、8、16 秒间隔自动重试，最长间隔为 16 秒。可点击「重新连接」。刷新网页或暂离后，在同一设备、同一站点和同一模组的「最近的房间」点「重连」。公网房间从最后一次有效的房间变更或确认动作开始，空闲约两小时后清理。心跳不续期。
- 每个模组槽位及规则哈希独立保存最多 6 份设备重连信息。局域网房主只在当前进程保留自己的凭据。清除站点数据、卸载、删除模组、移除重连信息或改用另一台设备，都可能失去原座位。其他窗口用同一凭据接管时，旧连接会收到 `replaced` 并停止重试。
- 房间只有两名玩家。没有旁观、公开匹配、离线判负或排名。掉线不会直接算输，双方在线且同步后才能认输。游戏未结束时，对方只可等待重连或离开。未确认操作不会自动重发，请核对恢复后的盘面。
- 结算记录保存在本机 `friends.v1.<rulesHash>.results`。重连凭据单独保存在 `friends.v1.<rulesHash>.tickets`，不会进入 `LSR1` 回放、卡组码或模组导出。进行中的公网对局由房间保存已确认日志，局域网由房主保留。联机不访问本地 `matches.v2` 检查点或胜负统计。存储配额用完时会提示，当前连接仍可继续。
- **好友信任模型**。双方设备知道完整牌组、种子和操作，可以推算隐藏手牌、牌序及反制。正常 UI 只投影本方视角。哈希与双端验算能发现不同步和无效操作，无法阻止修改客户端读取信息、故意拒绝确认或同时操控两端。公网 WSS 保护传输，房间服务也能读取对战数据。不要在卡组名称中包含私人信息。

## 传输与版本

| 项目 | 当前值 |
| --- | --- |
| 公网入口 | `wss://lscards-api.wd-fz.org/v1/rooms/<address>` |
| 原生局域网 | `ws://<IPv4>:<port>/v1/rooms/<address>` |
| 地址 | 去掉邀请码空白和短横线，转为大写，对 ASCII 计算 SHA-256，输出 64 位小写十六进制 |
| 邀请码 | 安全随机生成，字符表 `23456789ABCDEFGHJKLMNPQRSTUVWXYZ`，共 10 位 |
| 房间层 | `v = 1`，新增房间消息单独演进 |
| [ActionEnvelope 与 MatchHello](../lib/network/envelope.dart) | `protocol = 2`，`rulesRevision = 4`，与 1.4 的存档编码兼容 |
| 规则 | `KPack.rulesHash` 必须完全一致。`cosmeticHash` 不同会提示，可继续 |
| 消息 | UTF-8 JSON 文本，每个客户端帧最多 8192 字节。重连快照允许更大，客户端限制约 1.5 MiB、4096 个动作 |
| 心跳 | 连接后约每 22 秒发送文本 `ping`，返回 `pong`。Worker 由 Hibernation API 自动处理。约 55 秒未收到消息时，在下一次心跳检测断线 |
| 探活 | `GET https://lscards-api.wd-fz.org/health` 返回服务名、房间层、操作协议和规则版本，不产生房间 |

### 入房和开战

所有 JSON 消息以 `t` 区分类别。表中方向以客户端为参照。除 `open` 和请求重新同步的 `sync` 外，客户端业务消息带当前 `round`。房间初始为 0，每局递增。重连沿用原局号。

| 消息 | 方向 | 字段与约束 |
| --- | --- | --- |
| `open` | 发 | `v, op, code, key, protocol, rulesRevision, rulesHash, cosmeticHash`。`op` 为 `create / join / resume`。客户端用安全随机源生成每个座位独立的 32 字节 `key`，编码为 64 位小写十六进制，仅在首帧发送 |
| `welcome` | 收 | `v, seat`。创建者为 `a`，另一名玩家为 `b`。服务端只持有密钥的 SHA-256 摘要。邀请码、密钥不放在请求 URL 或查询串中 |
| `lobby` | 收 | `round, connected, ready, deck, different`。`ready` 只给出两方已选主国或空值，`deck` 只包含接收方自己的就绪卡组 |
| `ready` | 发 | `deck` 为完整卡组 JSON，取消用 `null`。客户端执行现有 39 张牌、主国、盟国、稀有度和上限校验 |
| `start` | 发 | 由绑定到 `a` 的连接请求。两位玩家必须都在线并准备 |
| `sync` | 收 | `round, setup, actions, head, different, votes, next`。`setup` 是既有 `Lineup`，模式为 `online`，包含双方卡组、共享种子和先手。首局面尚未确认时 `head` 为空且日志为空 |
| `refuse` | 发 | 对端卡组无效时，在首局面确认前退回准备阶段 |
| `hello` | 发 | `hello, sequence, active, winner`。内层为现有 `MatchHello`。恢复时先通过 `ReplayTimeline.verify` 检查所有操作和最终哈希 |
| `live` | 收 | `round, head, peer, votes, next`。两端的握手与当前局面相符后放行。客户端再次用 `MatchHello.compare` 核对 `peer` |

### 一次操作的提交

`head` 包含 `matchId, sequence, hash, active, winner`。`after` 是其中的后三项，`winner` 在结束前为 `null`。哈希由现有 Dart 确定性引擎产生。房间不把客户端上传的任意状态对象直接覆盖到牌桌。

```text
发起端                       房间                      另一端
GameEngine 预演
  offer(envelope,after) ──→ 核对身份、前置哈希和序号
                              offer(id,… ) ─────────→ 独立预演
                              ←────────────── ack(id,after)
                             结果相同才追加确认记录
  ←──── commit(envelope,after) ────────────────────→
MatchTransport.incoming                         MatchTransport.incoming
GameEngine.apply                           GameEngine.apply
```

- `envelope` 沿用 `protocol, matchId, sequence, playerId, beforeHash, action`。对局 ID 是规范化 `Lineup.toJson()` 哈希的前 24 位。操作分别为 `mulligan, play, advance, attack, disarm, reserve, end, resign`，参数见 [GameAction](../lib/core/actions/action.dart)。
- 服务端要求发送连接绑定当前玩家、序号严格等于上一个确认值加一、前置哈希和对局 ID 匹配。只有 `resign` 允许由等待座位提出。最后一个日志位置保留给认输。每局最多一个未确认提议。
- 另一端用同一 `GameEngine.apply` 在不可变状态上预演。非法动作或结果不同发送 `reject(id)`。确认必须来自另一条绑定连接，携带房间为本次提议生成的一次性 `id`。确认后的 `commit` 才会进入双方 `MatchTransport.incoming` 并产生公开事件。
- 重复序号、旧确认或过期局号不能重复推进局面。断开时丢弃未确认提议。若房间已经提交但回送途中断线，重连快照包含该操作。当前进程拒绝回退已确认的局面。重新同步要验证全部信封、重放结果以及双方握手。
- `pause(connected)` 用于断线和同步等待。客户端发送 `sync` 可重取快照。终局可以发送 `again`。`leave` 在大厅释放访客座位或关闭房间，在终局关闭房间。对战中暂离通过关闭连接保留座位。

### 在原房间更换卡组

- 终局仍沿用本局的 `round`。发送 `{"t":"again","round":1,"yes":true,"deck":…}` 确认下一局的卡组，`deck` 格式与 `ready` 相同。省略时沿用原卡组。`yes:false` 撤销投票并丢弃暂存卡组。相同投票重复送达不会覆盖已确认的卡组。
- `votes`、`sync` 和 `live` 带当前已确认的座位列表 `votes` 和按接收方生成的 `next`。`next.ready.a`、`next.ready.b` 为已确认的主国 ID 或 `null`。`next.deck` 仅包含接收者本人已确认的卡组，未确认时为 `null`。重连时仍用原 `setup` 验证终局。
- 双方同意才递增局号并发布新的 `setup`。两端重新校验卡组和握手。未升级的局域网房主没有 `next` 字段，新客户端会提示沿用原卡组。房间协议、引擎协议和规则版本均不变。

### 故障处理

`error` 带 `code` 和可选 `fatal`。后者要求停止自动重试。以下错误均不会写入确认日志。

| 错误 | 处理 |
| --- | --- |
| `protocol, rules, pack` | 使用相同版本和卡包规则 |
| `missing, expired, closed, full` | 核对邀请码或使用最近房间里的原座位 |
| `auth, replaced` | 身份不匹配或已被同一凭据的新连接接管 |
| `ready, host, playing, paused` | 等待另一端就绪或恢复到允许操作的阶段 |
| `actor, illegal, deck, invalid` | 拒绝冒充座位、非法动作、不合法卡组和错误格式 |
| `duplicate, stale, round, match, sequence, hash, desync` | 检查当前日志和对局，必要时重新同步。无法验证时停止操作 |
| `size, rate, limit` | 控制帧长、降低发送频率，或在动作上限前结束对局 |

实现见 [共享客户端](../lib/network/room_client.dart)、[局域网服务](../lib/network/lan_io.dart)、[房间对象](../worker/src/index.ts) 和 [部署与验证](DEPLOYMENT.md)。
