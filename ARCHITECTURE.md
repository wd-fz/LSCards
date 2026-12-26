# 架构与传输层接入

LSCards 在设备上运行完整对局。人机、热座、沙盒、推演和训练都走同一条输入路径。当前只提供本地回环，没有启用外部服务或建立网络连接。

```text
玩家手势 / Opponent
     │ GameAction
     ▼
PlaySession → MatchController.dispatch → MatchTransport.send
                     ▲                         │
                     └──── incoming（含本端回送）┘
                     │ 校验 matchId、序号、座位、前置哈希
                     ▼
              GameEngine.apply ───→ 新 MatchState + 有序 GameEvent
                     │                           │
                PlayerView                  AnimationDirector
                     └──────────→ 牌桌 ←──────────┘
```

## 状态与边界

- [规则内核](lib/core/core.dart)只用 Dart。所有合法输入由 `Legality` 枚举，所有结算由 `GameEngine.apply` 完成。每个操作共享一个深度 24、步数 1024 的预算。超限返回原状态及一条 `budget.depth` 或 `budget.steps` 错误，支付、随机数和事件一并回滚。
- [指挥点](lib/core/engine/credits.dart)将已盖反制与结算中的反制费用计入占用。可用余额上限为容量减占用。列举动作、预备补给预测、实际支付、效果补给与退款共用这一计算。工具 [CreditAudit](tool/credit_audit.dart) 在引擎外按卡牌面值独立复算。
- [投影视图](lib/core/engine/view.dart)只暴露己方手牌及反制、已揭示的敌方手牌、公共战场、弃牌、各区数量和可用操作。投影给对方的指挥点余额按撤回全部反制计算，公共事件不包含激活或撤回的金额。热座交接期间 `PlaySession.view` 为空。AI 也只读座位视图。动画可以跳过，跳过后只同步已结算的视图。
- [交火预览](lib/core/engine/exchange.dart)和结算共用反击、免疫与重甲判断。预览只使用公开视图，按直接交火估算双方损失。对方有盖牌或单位有可能影响结果的触发能力时显示问号。预览不执行效果树，也不推进随机状态。
- [回放](lib/state/replay.dart)逐步验证信封和终局哈希。[战况图](lib/state/report.dart)从完赛回放提取每步公开的总部防御、前线归属与累计事件，定位直接使用原始步号。只有已完赛对局的非终局帧可发起推演。新会话复用该帧不可变状态，使用独立本地回环，不附带后续动作、历史或存档引用。所有临时模式都不能作为正式开局或回放导入。
- [战术训练](lib/state/training.dart)只从应用自带卡包读取局面，校验后创建独立的临时会话。得分取决于本回合的实际胜负和操作数。最佳记录按任务 ID、规则哈希和初始状态哈希分别保存。
- [战场输入](lib/ui/battle/selection.dart)将点击交给详情页。拖动的来源和当前合法动作必须同时匹配才会提交。需要部署目标的卡先暂存插入序号，选定目标或确认单独部署后再发送唯一的 `Play`。取消、错误落点、查看详情均不发信封。
- [模组编辑](lib/pack/mod.dart)在不可变的 [KPack](lib/pack/kpack.dart) 上生成下一份内容。阵营 ID 与总部 ID 在外观编辑时保持不变。新增主国自动生成总部。删除阵营前检查剩余主国和跨阵营的衍生物引用。单卡编辑使用独立草稿，试牌时只生成临时规则。
- [本地模组库](lib/state/pack_shelf.dart)用随机槽位标记一份本地副本，同一份文件导入两次也有各自的卡组、对局和战报。原生端先写入新的独立文件，再以临时文件改名更新目录。Web 端用 IndexedDB 的单个读写事务比较原目录并同时提交文件和索引，避免两个标签页互相覆盖。
- [存档](lib/state/desk.dart)以本地槽位隔离。卡组按模组 ID 归档，对局按规则哈希归档。首次读取旧的 `active.kpack` 或 IndexedDB 的 `active` 记录时复制旧卡组、存档和战报到 `legacy` 槽位。内置内容保留原存储键。设置和内置训练成绩跨模组共用。详见[模组指南](docs/CONTENT.md)。
- 游戏状态保存 XorShift32 的完整进度。规范化 JSON 对对象键递归排序并保留数组顺序，UTF-8 编码后计算 SHA-256。系统时间只用于局外选种，动画和音效不会推进随机数。

## 队形与版本

- [队形](lib/core/models/match.dart)按所属排与控制方分组。`Piece.uid` 表示永久身份，`slot` 只表示从左至右的顺序。向有 n 张牌的队列插入时，合法位置是 0 至 n。离场后压紧排序，保持其他单位的相对顺序以及触发顺序。
- [结算](lib/core/engine/combat.dart)在同批单位离场前记录相邻关系，随后统一补位。亡计读取已记录的邻居，其余操作按新阵形判断守护。[动画](lib/state/animation_director.dart)按事件保存变化前后的队形，牌桌按 UID 插值。动画不回写规则状态。
- 山地在入场后、部署能力前结算。单位的 `maxHealth` 记录当前增益下的防御峰值，增加防御时允许突破。钳击记录搭档 UID 与加成，单独序列化基础攻击，重建后只加一次。解除时保留其余搭档与后续增益。压制使用 `pinnedUntil` 记录解除时点，免疫在目标下回合开始、抽牌前解除。
- [隐蔽与情报](lib/core/engine/signals.dart)通过两种独立的投影工作。隐蔽的敌方单位保留标识符、位置和控制方，卡牌编号替换为 `Piece.hiddenId`，攻防与其他词条不可读。翻面时 `unmask` 事件携带当时的单位快照。动画不能从动作结束后的局面提前读出暗牌。明牌按每一张牌在手中的索引记录。出牌时 `Commander.withoutCard` 同步平移索引，不靠卡名去重。
- 控制方 `owner` 可变，原持有者 `origin` 决定单位离场的去向。协力通过回合开始的阵营集合 `formation` 判断，士气伤害按玩家分别累计。抑制通过 `Piece.suppress` 同步结算与动画，防御取当前值和基础值中较小的一个。
- [卡组](lib/deck/deck.dart)按主国、盟国、稀有度和卡牌编号校验。`CardDef.eliteOutside` 同时约束构筑、补齐、征召和开局。体检器禁止专属盟国拥有精英牌。`assets/presets.json` 为可选的开局模板。进入对局后双方使用实际卡牌序列，无需共享模板。
- 协议 2 与早期固定位置的回放不兼容。存储键包含协议代次和规则哈希，旧记录不会被新局覆盖。进行中每步写 JSON，终局与分享码再压缩。续局时复用逐步校验生成的公开事件，重建「最近行动」。热座交接前不提供这组事件。卡包 ZIP 的格式版本与对局协议版本各自独立。
- 1.1.x 旧回放没有 `rulesRevision` 时按修订 2 验证。1.2.0 的修订 3 保留旧版卡组资格。1.3.0 起新局使用修订 4，禁止从盟国带入精英。旧存档只能在验证原始规则及操作历史后恢复。[旧牌表](lib/pack/previous.dart)与[旧稀有度](lib/pack/rarity_upgrade.dart)都需要重算结果与原始哈希一致。修订 2 续局在交界处校正溢出余额和烟幕，混合记录用 `legacy` 标明旧版哈希和步数。修订 3 的在途对局保留原始卡组，用户不能拿违规清单重新开局。
- 1.4 保留修订 4。旧牌表没有新增的 20 个编号，存量对局不会写入不需要的情报、协力或控制状态。`KPack.beforeSignals` 仅在重建规则与已发布的 1.3 摘要完全相符时生效。续局和回放使用战报自带的卡组，不会用新版预组覆盖当前手牌和抽牌堆。
- 网页构建同时包含 WebAssembly 和 JavaScript。卡包与字体由站点分发，静态地形按尺寸缓存，牌面和命中效果分开重绘。原生端保留连续倾斜与柔和投影，网页端合并小幅指针移动并减少模糊绘制。网页版中，鼠标停在手牌上 64 毫秒后，牌面抬起，宽屏侧栏展示详情。允许光标在半径 6 个逻辑像素内轻微移动。点击、拖动、移出手牌和切换局面会取消等待中的预览，触屏操作无需等待。时间只用于界面表现。
- [浏览器瞄准线](web/aim.js)使用独立的 SVG 图层，不接收触摸或鼠标事件。Flutter 负责识别拖动，向图层传递起点和指针位置。手势经过同一目标时不重绘整张牌桌，目标变更时才更新落点高亮。松开时用当前布局和合法行动表重新定位，取消或离场立即清除图层。页面没有加载脚本时沿用 Flutter 的 `Draggable` 和 `AimPainter`。两条路径共用 [BattleInput](lib/ui/battle/selection.dart) 和[战场落点判断](lib/ui/battle/board.dart)，脚本不持有卡牌数据或派发行动。

## 对接外部传输

以 [MatchTransport](lib/network/transport.dart) 为边界，在 `lib/network/` 新增适配器。可以用 MQTT 或 WebRTC，但选择、建链、鉴权和重连由适配器及其上层房间管理负责。引擎不依赖具体协议。

1. 双方约定两个座位及同一份 [Lineup](lib/state/match_controller.dart) JSON，包含双方卡组、名称与原始顺序、无符号 32 位种子、模式、难度和先手方 `first`（缺省为 `a`）。先手先换牌并先行，后手多一张起手牌并获得预备补给。使用不同于既有对局的新种子。控制器会校验卡组，`matchId` 取开局 JSON 哈希的前 24 个十六进制字符。沙盒不进入此流程。
2. 建立本地控制器并传入适配器。适配器先阻止动作流量，握手使用独立的控制消息。双方交换 [MatchHello](lib/network/envelope.dart) 的 `toJson()`，用 `fromJson()` 解码，再用 `compare` 核对。
3. 协议版本（当前为 2）、对局 ID、引擎规则修订号 `rulesRevision`（当前为 4）、卡包规则哈希和当前状态哈希必须一致。未携带修订号的握手视为修订 1。仅外观不同可提示后继续。两端确认通过后再解锁输入及 `incoming`。握手期间收到的游戏消息不得提前交给控制器。

```dart
// transport 在完成握手前暂停投递。peerHelloJson 由房间控制通道提供。
final game = MatchController.start(pack, lineup, transport: transport);
final outboundHello = game.hello.toJson();
final result = game.hello.compare(MatchHello.fromJson(peerHelloJson));
if (result != Handshake.compatible && result != Handshake.appearanceDiffers) {
  await game.close();
  throw StateError(result.name);
}
```

| 比较结果 | 处理 |
| --- | --- |
| `compatible` | 继续 |
| `appearanceDiffers` | 可以继续。双方可能看到不同译文、插画或音效 |
| `wrongProtocol`、`wrongMatch` | 拒绝，核对客户端版本和开局参数 |
| `wrongRules` | 拒绝，统一引擎规则版本和卡包后重新建局 |
| `desynchronized` | 暂停，重放双方认可的记录，重新握手 |

### 操作与断线

- `send(ActionEnvelope)` 编码并发送。信封包含 `protocol`、`matchId`、`sequence`、`playerId`、`beforeHash` 和 `action`。传输层把经过确认的操作按全局次序投给**双方**，包括发起方。单纯写入成功不会推进对局。若协议不回送，适配器须在对端确认后补上本地回送。
- 协议版本在解码时检查。控制器拒绝错局、重复、缺号、越权、前置哈希不符或非法动作。首个操作序号是 1，每次成功加 1。仅允许一个本地待确认操作。适配器必须给发送和确认设置超时，断开时终止输入流或报告错误。不要直接改写状态、跳号或猜测缺失操作。
- 远程会话需绑定本地座位，只允许从该座位调用 `dispatch`，订阅 `changes` 并按序刷新该座位的 `view`。在 `PlaySession` 增加远程装配入口，关闭本地 AI 和交接逻辑，复用现有牌桌。当前应用只装配本地模式。
- 恢复时协商双方确认的日志前缀，用 `MatchController.resume(pack, log, transport: newTransport)` 逐步验证、重建，并比较新的 `hello`。终局也要核对最终哈希。见[独立双端、重连与断流测试](test/core/sync_test.dart)和[乱序及冲突测试](test/core/session_test.dart)。

### 信任边界

完整状态和 `MatchLog` 包含双方卡组、种子和行动记录。视角脱敏只约束正常 UI 和 AI。当前确定性同步适用于相互信任的客户端，不能防止改造客户端推算暗牌。接入公共通道前还需要身份与座位绑定、访问控制、传输保护、消息大小限制、断线裁决和独立的隐藏信息方案。哈希用于核对一致性，不提供发送者身份保证。
