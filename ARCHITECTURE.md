# 架构与传输层接入

LSCards 的对局规则在设备上运行。人机、热座、沙盒、推演和训练使用本地回环。1.5.0 的好友联机在相同控制器外接入 WebSocket，只有进入房间时才会建链。公网不可用时，启动、存档、单机和局域网均可独立运行。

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

- [规则内核](lib/core/core.dart)只用 Dart。回合操作由 `Legality` 枚举，所有结算由 `GameEngine.apply` 完成。联机会话额外允许绑定座位在对方回合认输。每个操作共享一个深度 24、步数 1024 的预算。超限返回原状态及一条 `budget.depth` 或 `budget.steps` 错误，支付、随机数和事件一并回滚。
- [指挥点](lib/core/engine/credits.dart)分别记录余额与槽数，均封顶 24。开局后每次轮到己方，按已有总槽数判断是否低于 12，满足才加 1，再按槽数回满。空槽与已填充槽共用同一个结算分支，填充只取实际新增槽数。工具 [CreditAudit](tool/credit_audit.dart) 在引擎外按卡牌面值独立复算。
- [投影视图](lib/core/engine/view.dart)只暴露己方手牌及反制、已揭示的敌方手牌、公共战场、弃牌和可用操作。对手的手牌总数包含已激活的反制，公开指挥点隐藏激活费用。公开余额和实际余额在 0 或 24 遇到边界时，`coveredCost` 记录已被补给或扣减抵消的差额，防止下一次公开支付泄露反制。该值为零时不写入快照。激活后不能主动撤回。Commander 为情报保留公开位置，已知的牌从手中转入反制区或返回时不会突然消失或重排。位置映射由已验证的行动重建，不参与规则状态哈希。热座交接期间 `PlaySession.view` 为空。AI 也只读座位视图。对局每次确认后立即更新可操作的视图和战报。
- [转换](lib/core/engine/conversion.dart)由同一效果解释器执行。战场范围在修改前取一次目标与邻位并集，解除钳击并保留单位编号、位置、来源和已用行动。手牌与牌库原位替换，随机目标无放回。合法行动预先枚举可选的手牌位置，界面选完才提交一次 `Play`，AI 只评估公开信息和己方手牌。战报用转换事件更新牌名，对隐藏区域只记录数量。
- [交火预览](lib/core/engine/exchange.dart)和结算共用反击、免疫与重甲判断。预览只使用公开视图，按直接交火估算双方损失。仅根据公开的单位能力标记结果不确定性，问号不透露是否有未触发的反制。预览不执行效果树，也不推进随机状态。
- [回放](lib/state/replay.dart)逐步验证信封和终局哈希。[战况图](lib/state/report.dart)从完赛回放提取每步公开的总部防御、前线归属与累计事件，定位直接使用原始步号。只有已完赛对局的非终局帧可发起推演。新会话复用该帧不可变状态，使用独立本地回环，不附带后续动作、历史或存档引用。所有临时模式都不能作为正式开局或回放导入。
- [战术训练](lib/state/training.dart)只从应用自带卡包读取局面，校验后创建独立的临时会话。得分取决于本回合的实际胜负和操作数。最佳记录按任务 ID、规则哈希和初始状态哈希分别保存。
- [战场输入](lib/ui/battle/selection.dart)将点击交给详情页。拖动的来源和当前合法动作必须同时匹配才会提交。需要部署目标的卡先暂存插入序号，选定目标或确认单独部署后再发送唯一的 `Play`。取消、错误落点、查看详情均不发信封。
- [模组编辑](lib/pack/mod.dart)在不可变的 [KPack](lib/pack/kpack.dart) 上生成下一份内容。阵营 ID 与总部 ID 在外观编辑时保持不变。新增主国自动生成总部。删除阵营前检查剩余主国和跨阵营的衍生物引用。单卡编辑使用独立草稿，试牌时只生成临时规则。
- [本地模组库](lib/state/pack_shelf.dart)用随机槽位标记一份本地副本，同一份文件导入两次也有各自的卡组、对局和战报。原生端先写入新的独立文件，再以临时文件改名更新目录。Web 端用 IndexedDB 的单个读写事务比较原目录并同时提交文件和索引，避免两个标签页互相覆盖。
- [官方仓库](lib/pack/official_catalog.dart)验证 Ed25519 签名、修订号、最低客户端及下载地址。[下载器](lib/state/official_store.dart)限制流量与超时，核对长度和 SHA-256，交给同一个 `KPack.decode` 和 `withMod`。Web 使用无请求体的 Fetch，原生使用 HTTP 客户端。两者共用数据模型和校验代码，打开商店前不会请求目录。
- [安装索引](lib/state/pack_shelf.dart)在 `mods-v1` 中独立记录只读版本和当前启用版本。原生端在文件锁内比较索引、刷新并改名，Web 复用单次 IndexedDB 事务。每版本有独立文件，按短名、包 ID 和独立牌库规则哈希定位存档。安装、更新和创建副本均不切换正在使用的牌库。卸载不清除存档。
- [启用集合](lib/state/active_mods.dart)兼容单选字段 `active` 和 `activeOfficial`。多选时用 `enabled` 存放个人槽位和官方版本键。按成员存档槽位排序后生成本机组合槽，`groups` 为停用的组合保留成员与规则摘要，以便检查未完对局和房间凭据。选择、停用和编辑先验证完整候选组合，再用原索引比较提交。冷启动校验失败时退回内置牌库，保留索引供修复或停用。
- [组合牌库](lib/pack/composition.dart)按可移植包 ID 排序，一次性合并规则、预组和素材。只有一份可信历史合包单独启用时才恢复对应版本的训练和回放。组合不继承任一单包的对局状态。临时编号仅处理[工坊默认编号冲突](lib/pack/workshop_ids.dart)，脚本通过编译器记录的卡牌引用更新。显式编号冲突、不同定义的同号词条和多份内置覆盖会终止选择。上线前仍核对组合规则摘要，随机本地槽位不参与。
- [应用资源](pubspec.yaml)只声明基础包 `assets/harbor.kpack`。Android 和 Web 的产物检查拒绝额外的卡包。工坊按需从独立签名目录下载，单国旧副本仍在原来的本地槽位。官方目录移除的条目只在「已安装」中管理，旧目录缓存不会重新列出已下架的下载。
- [网页旧存档](lib/state/pack_shelf.dart)沿用 `web-deepshawn`。旧索引只有开关时启动基础牌库，保留恢复提示。已安装且规则兼容时可离线打开。只有官方包 ID、目录标识和规则摘要都匹配才复用旧槽位。中日合包 1.0.0 与 1.0.1 共享旧槽和三关追加训练。1.1.0 使用按新规则摘要划分的官方槽，沿用本体训练。个人副本仍独立保存。
- [存档](lib/state/desk.dart)以本地槽位隔离。卡组按模组 ID 归档，对局按规则哈希归档。首次读取旧的 `active.kpack` 或 IndexedDB 的 `active` 记录时复制旧卡组、存档和战报到 `legacy` 槽位。内置内容保留原存储键。设置和内置训练成绩跨模组共用。详见[模组指南](docs/CONTENT.md)。
- 游戏状态保存 XorShift32 的完整进度。规范化 JSON 对对象键递归排序并保留数组顺序，UTF-8 编码后计算 SHA-256。系统时间只用于局外选种，动画和音效不会推进随机数。

## 卡牌编程与词条库

[高级编辑器](lib/ui/editor/script_editor.dart)把 `.ls` 源码作为草稿的一部分。编辑区只编译当前文本，试算走现有规则实验室。点「应用」后连同暂存的词条定义一起写入 [CardDraft](lib/pack/card_draft.dart)，可按历史撤回。模组总览的[词条库](lib/ui/editor/keyword_manager.dart)按固定编号维护名称、说明、层数上限和程序，批量分配先校验所有变更，再一次替换卡表和定义。通过[依赖索引](lib/pack/keyword_library.dart)计算直接引用、间接引用和单卡分享闭包，依赖冲突会停止导入。

- [语言](lib/core/script/language.dart)仅加载 UTF-8 源码。[解析器](lib/core/script/parser.dart)从有界文本生成语法树，[静态检查](lib/core/script/check.dart)检查类型、变量作用域、所有返回路径、访问范围和调用图。副作用与随机函数不能通过包装函数绕过条件和查询的只读限制。函数、事件、属性和手选目标由[一份接口表](lib/core/script/api.dart)驱动，供编译器、补全、[参考文档](docs/SCRIPT_API.md)共同使用。
- [解释器](lib/core/script/machine.dart)只有局部变量与受限的 `ScriptHost`。整数中间结果裁剪至 ±999999，乘积小于 JavaScript 的精确整数上限。没有反射、导入、宿主回调注册、系统时钟或 I/O。随机操作复用当前对局的随机序列。手选过滤、费用、入场预览与受伤前修正使用[只读视图](lib/core/script/board.dart)，不会提供隐藏单位、秘密反制和手牌内容。对局结束后只读计算仍可运行，支持战绩和回放读取最后一手牌。
- [行动接口](lib/core/script/actions.dart)在现有 `_Resolution` 事务中调用相同的伤害、召唤、抽牌、撤退、钳击、转换和胜负逻辑。按标识重新查找单位，避免写入已经离场的对象。脚本和普通效果共享深度与步数预算。除零、超限等失败使整个行动回滚。真实出牌时严格计算费用，预览不能因异常脚本中断。仅本地试算记录源文件位置与局部值。
- `rules/cards.json` 中的 `script` 和 `keywords` 都是可选字段。`rules/keywords.json` 存储共享定义，按编号调度后执行单卡脚本。原始 `resistance` 层数在读取时映射到统一定义，旧包不写入新字段。显式定义或脚本使用模组引擎格式 2 和单卡分享格式 LSC2。规则哈希覆盖代码、绑定和定义，读入时重新解析，文件不能提供字节码。`mod:` 计数和 `kw:` 在场层数通过原状态序列化路径保存。
- [信号群岛](tool/example_script.dart)是可在 `build/examples/` 生成的教学样例。用 `dart tool/script_reference.dart --check` 检查接口表和教程语法。[教程回归](test/core/script_guide_test.dart)直接从 Markdown 提取代码并在引擎里验证。跨端验收见[部署说明](docs/DEPLOYMENT.md)。

### 可视化编程

[积木树](lib/core/script/blocks.dart)是源代码的可编辑视图。打开画布时，原有扫描器和解析器记录注释和每个语法节点的源码范围。没有结构修改时保留原始字节。修改后由[写入器](lib/core/script/block_edit.dart)按运算优先级发射源码，重新检查解析预算。每次编辑保留未改动子树的身份，插入副本则创建新的节点。尚未写完事件的函数或手选目标可暂存于编辑会话内，进入对局仍须通过正常的编译和卡包校验。

[作用域分析](lib/core/script/block_scope.dart)根据插入位置计算可见的绑定、循环上下文和插槽类型。重命名沿实际声明更新引用，函数参数按原索引迁移实参。[积木库](lib/pack/block_catalog.dart)从 ScriptApi、当前模组和局部定义生成候选项。界面、查找、诊断和试算共用源码偏移。[画布](lib/ui/editor/block_studio.dart)对长动作列表分段显示，源码预览仅构建视窗内的行。视图状态、剪贴板和历史记录均留在编辑会话中，模组、回放和联机协议没有新增字段。

## 工坊高级规则

[模板库](lib/pack/recipes.dart)、[专属规则拆解](lib/pack/expansions.dart)和[规则文本](lib/pack/rule_source.dart)产生同一种 [Ability](lib/core/tcte/nodes.dart) 列表。拆解只作用于正在编辑的草稿，不重写已下载的模组。名称索引从卡牌与当前草稿汇总，复制能力时一并保留相互依赖的分支。[校验器](lib/pack/program_lint.dart)在保存、文件导入和试算时检查引用、上下文、时机与数值范围。文本模式另行拒绝未知字段，只允许传递能力列表。

不含新字段的能力仍按旧格式写入 `trigger` 或 `advanced`。新能力在 `program` 中保存触发参数，旧客户端缺少能解析的触发头时会拒绝导入。序列化后的规则参与卡包哈希，展示文案、插画、试算设置和诊断不参与。模组不能执行任意代码。

[解释器](lib/core/tcte/interpreter.dart)在既有结算预算内执行所有规则。普通能力按顺序检查条件，「否则」直接复用前一项的结果，反制仍在揭开前收集匹配的能力。玩家选择由 [develop](lib/core/engine/development.dart) 枚举并通过 `Play.option` 传递。公式使用[整数运算](lib/core/tcte/values.dart)，[筛选器](lib/core/engine/filters.dart)用于场上目标、牌库检索、开发与常驻能力。合法性检查、AI、试算、联机、回放共用这些入口。

[事件监听](lib/core/tcte/observers.dart)处理触发限次与双方事件。[持续指令](lib/core/tcte/schedules.dart)按卡牌和能力序号登记层数，执行时按稳定顺序从规则表查回定义。玩家计数放在 `Commander.campaign`，单位计数和附加亡计放在 `Piece.marks`。自定义计数用 `mod:` 前缀，零值移除。临时次数记录不直接展示。总部和单位详情仅解读当前可见的公开信息。

[规则试算](lib/state/rule_lab.dart)把草稿与模组放入独立的试牌场面。通过 `GameEngine.apply` 的可选记录参数收集[判定、公式、选取与执行结果](lib/core/tcte/trace.dart)。最近 40 步的只读状态可回退，包含当时的随机状态。诊断仅在内存中保留，不写入操作信封、存档、房间或战绩。试牌用的陪练单位不进入正式模组的牌池。

[工坊教程](docs/ADVANCED_EDITOR.md) · [卡包结构](docs/CONTENT.md#高级规则与专属规则的文件格式) · [联机协议](docs/MULTIPLAYER.md#自定义部署选择)

## 战斗表现

[抽牌队列](lib/state/draw_batch.dart)以本次结算中每个抽牌事件的对象身份，关联对应玩家手里的具体一张牌。`Commander.withDraw` 追加关联，`withoutCard` 在弃牌或使用手牌时移除并重排。关联表仅存在内存中，大小受手牌上限约束，只供本方视图查询，不写进事件 JSON、存档、回放、状态哈希或网络消息。动画排队时先登记即将入手的牌，落定前手牌区只保留不可见的手势区域。新的输入可中止飞牌并立即按已提交的状态操作。对方继续只显示牌背和公开数量。

游戏控制器先提交动作。界面不等待整段演出再交给下一名操作者。玩家接手会中止旧的表现队列，当前手势继续交给牌桌。只有击毁总部的那批事件占用结算入口。播放进度不写入对局、存档或传输消息。

[战场绘图层](lib/ui/battle/stage.dart)通过条件导入只在浏览器中启用。[网页实现](lib/ui/battle/stage_web.dart)用独立的、穿透指针输入的 Canvas 2D 绘制战场，Flutter 控件继续负责布局、交互和无障碍。两条路径共用 BattleEffects、卡牌特效、位移曲线和震动。浏览器根据可见牌面及插画的变化更新贴图，不读取窗口、私有牌区或 Flutter 引擎内部节点。空闲时预备可操作单位的普通牌面和已公开攻击力对应的数字。复用前检查牌面、字号、方向、尺寸和插画变化。战场被完全覆盖时，Flutter 保留命中检测和无障碍，暂停合成被遮挡的阵型。闪卡着色器仍在变化时交回 Flutter。连续的射击和同目标伤害可以在同一次布局中准备，仍然分别完成和播放声音。亮牌只接收已公开的事件。牌桌切换、取消、读回失败和尺寸变化会释放或放弃当前绘制，过期异步结果不能替换后续动作。

原生客户端以及浏览器绘图层不可用时用 Flutter 时钟。两种路径都向同一个 AnimationDirector 报告完成。网页最后一帧提交后再交回控制器。减少动态、即时模式和手动跳过继续生效。

总部防御从正数变为零或更低时，[BattleScreen](lib/ui/battle/screen.dart)优先播放终局这一批事件。旧队列可以跳过，最后一击由 [AnimationDirector](lib/state/animation_director.dart) 按实战事件推进。[房间](lib/ui/friends/lobby.dart)只对当前这局保留战场，直到动画完成或玩家跳过，再显示已提交的结果。投降和加载已结束的牌局没有额外等待。所有等待都限定在表现层，普通对局输入、状态提交、存档、联机确认和对端动画各自独立。

[BattleScreen](lib/ui/battle/screen.dart) 把提交中的动作和播放中的特效分开。画面队列只保存前后视图和公开事件。轮到玩家时，手牌、单位和落点统一使用最新确认的视图，离场残影及亮牌层不拦截指针。按下时清空旧特效并停止声音，手势接收组件保持挂载，首个拖动可直接生效。联机确认中的操作仍会防止重复提交，热座交接仍会遮住手牌。电脑思考定时器在跳过和退出时立即取消。

[AnimationDirector](lib/state/animation_director.dart) 按公开事件顺序更新临时阵型。[BattleCue](lib/state/battle_cue.dart) 从当前事件发生前的可见单位读取兵种、声像和命中位置，隐蔽牌只使用通用反馈。翻面后才允许采用真实兵种。单机、联机和回放共用这条路径，不把视觉状态、音量或采样写入动作和存档。

[战场指引](lib/ui/battle/guide.dart)只根据当前座位的合法行动提示下一步手势。竖屏将回合和指引放在战场上方，横屏与桌面使用右侧栏，聚焦卡牌后让位给卡牌详情。卡面和详情共用 [词条排版](lib/ui/cards/rule_text.dart)，用局部粗体显示战斗词条及触发时机。模组文本、搜索和导出数据都保留原文。

[CardShowcase](lib/ui/battle/showcase.dart) 在对战和回放中按事件顺序展示卡牌。指令在进入反制窗口前发出一次 `order`，反制实际触发时发出 `reveal`。战报按公开事件逐步更新单位身份，隐蔽单位显示牌背。未触发的反制不进入对方的战报、音效或播放队列。对局摘要可选保存最近五张公开出牌的编号，本地对局与好友联机仍分开存储。

[ConversionEffects](lib/ui/battle/conversion_effects.dart) 用独立的绘制时钟呈现同一次操作的公开转换。轮到本方操作时直接使用最新战场位置，对方行动和回放从首个转换事件开始播放。单位按编号合并，手牌和牌库按所属方和区域合并，既不取隐藏牌名也不取下标。正常速度 460 毫秒，快速 240 毫秒，瞬时和减少动态模式沿用单次声音提示。事件队列不会等待这段动画。绘制层忽略指针，下一次输入在原位置生效。

[BattleEffects](lib/ui/battle/battle_effects.dart) 以棋盘尺寸、卡牌矩形和同一动画时钟绘制弹道、冲击及状态提示。跳过时取消时钟和当前声音，快速结算每个动作只选最高优先级音效。回放定位和联机追赶积压时静音。[TableAudio](lib/ui/battle/audio.dart) 只解码允许的提示音，每个牌桌至多保留四个活动声部。缺少新版采样时可回退至旧版通用提示音，设备不可用时静音继续。

[原生混音器](lib/ui/battle/mixer_native.dart) 用 SoLoud 管理设备和按牌桌区分的采样。[浏览器混音器](lib/ui/battle/mixer_web.dart) 在 Wasm 和 JavaScript 端都使用 Web Audio。牌桌打开时一次提交所有短音效的解码请求，播放时直接调度完整的 `AudioBufferSourceNode`，避免首帧绘制挤占音频回调。解码前复制字节，保证浏览器取得缓冲区所有权后仍能读取原卡包。停播或移除牌桌时断开声部并关闭对应的 `AudioContext`。

## 队形与版本

- [队形](lib/core/models/match.dart)按所属排与控制方分组。`Piece.uid` 表示永久身份，`slot` 只表示从左至右的顺序。向有 n 张牌的队列插入时，合法位置是 0 至 n。离场后压紧排序，保持其他单位的相对顺序以及触发顺序。
- [结算](lib/core/engine/combat.dart)在同批单位离场前记录相邻关系，随后统一补位。亡计读取已记录的邻居，其余操作按新阵形判断守护。[动画](lib/state/animation_director.dart)按事件保存变化前后的队形，牌桌按 UID 插值。动画不回写规则状态。
- 山地在入场后、部署能力前结算。单位的 `maxHealth` 记录当前增益下的防御峰值，增加防御时允许突破。钳击记录搭档 UID 与加成，单独序列化基础攻击，重建后只加一次。解除时保留其余搭档与后续增益。压制使用 `pinnedUntil` 记录解除时点，免疫在目标下回合开始、抽牌前解除。
- [隐蔽与情报](lib/core/engine/signals.dart)通过两种独立的投影工作。隐蔽的敌方单位保留标识符、位置和控制方，卡牌编号替换为 `Piece.hiddenId`，攻防与其他词条不可读。翻面时 `unmask` 事件携带当时的单位快照。动画不能从动作结束后的局面提前读出暗牌。明牌按每一张牌在手中的索引记录。出牌时 `Commander.withoutCard` 同步平移索引，不靠卡名去重。
- 控制方 `owner` 可变，原持有者 `origin` 决定单位离场的去向。协力通过回合开始的阵营集合 `formation` 判断，士气伤害按玩家分别累计。抑制通过 `Piece.suppress` 同步结算与动画，防御取当前值和基础值中较小的一个。
- [卡组](lib/deck/deck.dart)按主国、盟国、稀有度和卡牌编号校验。`CardDef.eliteOutside` 同时约束构筑、补齐、征召和开局。体检器禁止专属盟国拥有精英牌。`assets/presets.json` 为可选的开局模板。进入对局后双方使用实际卡牌序列，无需共享模板。
- 协议 2 与早期固定位置的回放不兼容。存储键包含协议代次和规则哈希，旧记录不会被新局覆盖。进行中每步写 JSON，终局与分享码再压缩。续局时复用逐步校验生成的公开事件，重建「最近行动」。热座交接前不提供这组事件。卡包 ZIP 的格式版本与对局协议版本各自独立。
- 1.1.x 旧回放没有 `rulesRevision` 时按修订 2 验证。1.2.0 的修订 3 保留旧版卡组资格。1.3.0 到 1.8.1 的新局使用修订 4，禁止从盟国带入精英。旧存档只能在验证原始规则及操作历史后恢复。[旧牌表](lib/pack/previous.dart)与[旧稀有度](lib/pack/rarity_upgrade.dart)都需要重算结果与原始哈希一致。修订 2 续局在交界处校正溢出余额和烟幕，混合记录用 `legacy` 标明旧版哈希和步数。修订 3 的在途对局保留原始卡组，用户不能拿违规清单重新开局。
- 1.10.0 通过 `KPack.beforeInterdiction` 复原 1.9.0，原有效果的结算不变。`destroyCapacity` 使用玩家效果的目标去重规则。只改槽数，扣到 0 为止，实际减少量作为负数写入 `EventType.capacity`。战报、动画和费用校验使用同一事件。
- 1.9.0 使用修订 5。通过 `KPack.beforeSupply` 复原 1.8 的卡表。旧存档续局时用 `cappedThrough` 标记修订 3 和 4 的历史步数，在这个范围内按旧费用上限核验，允许旧版撤回反制。之后的动作遵循当前规则。修订 2 的 `legacy` 前缀优先核验。
- 1.8.0 用 `KPack.beforeRally` 和 `KPack.beforeSupport` 分别复原 1.7.2、1.7.1。收缴复制牌用保留格式 `:阵营:原牌ID` 表示。由 `RuleBook.resolve` 按需生成，不进入收藏与初始卡组。再次收缴只替换阵营。只有受收缴影响的对局才额外记录回合开始时的阵容，保证旧回放按原摘要核验。
- 流亡归属由 `CardDef.belongsTo` 和 `Deck.partners` 处理，先匹配主国，再求所有剩余牌的可选盟国交集。晋升使用单位词条记录，群解复用伤害、阵亡和亡计批处理，一次操作仍只产生一个操作序号。
- 1.7.1 的 `KPack.beforeReinforcements` 去掉新增的 16 张牌，恢复原先 14 张牌的触发时机与文字，核对完整规则摘要。新时机 `enterFront` 对首次进入和己方增援都生效。旧时机 `capture` 保留原语义。战报的 `EventType.capture` 仍记录前线控制权变化。
- 1.7.0 的 `KPack.beforeConvert` 从内置包剔除新增的九张牌和两关训练，验证 1.6.x 的完整规则摘要后继续交给旧版恢复逻辑。普通效果省略默认范围，普通出牌省略手牌目标，原有模组的摘要保持不变。
- 1.6.0 在 `KPack.beforeCounters` 中按历史摘要复原 1.4 至 1.5.1 的 23 张反制。启用旧战报前校验完整规则摘要。阵营图标按阵营 ID 存于模组的 `assets/insignia/`，只参与外观摘要。
- 1.4 保留修订 4。旧牌表没有新增的 20 个编号，存量对局不会写入不需要的情报、协力或控制状态。`KPack.beforeSignals` 仅在重建规则与已发布的 1.3 摘要完全相符时生效。续局和回放使用战报自带的卡组，不会用新版预组覆盖当前手牌和抽牌堆。
- 网页构建同时包含 WebAssembly 和 JavaScript。卡包与字体由站点分发，静态地形按尺寸缓存，牌面和命中效果分开重绘。原生端保留连续倾斜与柔和投影，网页端合并小幅指针移动并减少模糊绘制。网页版中，鼠标停在手牌上 64 毫秒后，牌面抬起，宽屏侧栏展示详情。允许光标在半径 6 个逻辑像素内轻微移动。点击、拖动、移出手牌和切换局面会取消等待中的预览，触屏操作无需等待。时间只用于界面表现。
- [浏览器瞄准线](web/aim.js)使用独立的 SVG 图层，不接收触摸或鼠标事件。Flutter 负责识别拖动，向图层传递起点和指针位置。手势经过同一目标时不重绘整张牌桌，目标变更时才更新落点高亮。松开时用当前布局和合法行动表重新定位，取消或离场立即清除图层。页面没有加载脚本时沿用 Flutter 的 `Draggable` 和 `AimPainter`。两条路径共用 [BattleInput](lib/ui/battle/selection.dart) 和[战场落点判断](lib/ui/battle/board.dart)，脚本不持有卡牌数据或派发行动。

## 好友房间与传输

[好友大厅](lib/ui/friends/hub.dart)按玩家选择创建 [RoomClient](lib/network/room_client.dart)，将 `Desk.playable` 提供给单机和联机共用的卡组选择器。原生端的 [LAN 服务](lib/network/lan_io.dart) 通过条件导入与网页隔离。[Web 适配器](lib/network/socket_web.dart) 限定生产 WSS 地址。客户端没有后台寻找公网房间的任务。

```text
                       同一套房间消息
原生客户端 ── 局域网 WS ──── 原生房主 HttpServer ──── WS ── 房主自己的客户端
原生或网页 ── 公网 WSS ──── Worker → GameRoom ──── WSS ── 原生或网页
```

- 原生房主监听随机 TCP 端口，使用 UDP `42715` 回答空房查询，发现失败时保留手动连接。房间与确认日志保存在房主进程。局域网服务与客户端都可调用已有 [MatchController](lib/state/match_controller.dart) 检查动作。
- [TypeScript Worker](worker/src/index.ts) 按邀请码摘要将升级请求路由到一个 SQLite-backed Durable Object。`lobby` 的单行记录保存座位凭据摘要、卡组和开局信息，`moves` 用整数主键记录每次确认。连接与临时提议使用 `acceptWebSocket` 和 `serializeAttachment`，休眠唤醒后只需读取大厅及最新提交即可继续。心跳使用自动响应，alarm 清理未登录连接和过期房间。
- 每次入房先核对房间协议 1、[操作协议 2 和规则修订 5](lib/network/envelope.dart) 以及 `KPack.rulesHash`。外观哈希不同只产生提示。双方就绪后房主请求开战。服务器分配种子和先手，双方独立校验卡组并生成 `Lineup(mode: MatchMode.online)`。对局 ID 仍取规范化开局哈希的前 24 个十六进制字符。
- 联机换牌时，双方在第 0 步就能通过各自的 `PlayerView.legal` 选择起手牌。`PlaySession` 复用 `Legality.openingChoices` 的结果验证选牌。后手先确认时，`MatchUpdate.queued` 表示已在本机锁定，控制器版本仍为 0。收到第一步回送后，后手自动发送带新哈希的第二步。两次提交仍共用原有的 `Mulligan` 结算、随机数次序和回放格式。
- [RoomTicket](lib/network/room_protocol.dart) 在设备上保留待确认的换牌下标，按房间、座位、局号和对局 ID 区分。恢复时，只有经过握手且仍可合法换牌的座位才会再发。已经入账、已结束或属于上一局的选择直接清除。锁定选择不进入登录帧。
- 初始局面和重连局面都经过 `MatchHello.compare`。对局 ID、规则、协议或状态不一致时不开放出牌。`PlaySession.online` 只提供本方 `PlayerView`，不触发陪练或热座交接。双方确认的事件进入同一动画队列，等待对方时可以查看卡牌。
- [房间页面](lib/ui/friends/lobby.dart) 根据已确认的胜负直接切回选牌界面。局域网和公网都将下一局的卡组暂存于座位的 `nextDeck`，不修改已结束的 `Lineup` 和操作日志。双方确认后才换用所选卡组、交换先手并生成新种子。

### 提交与恢复

1. `dispatch` 仍只允许一个本地操作等待回送。联机传输在 `preview` 中调用相同的 `GameEngine.apply`，用返回的不可变状态算出预期哈希、下一行动方和胜者。控制器尚未修改当前局面、随机数、存档或事件流。
2. 房间检查绑定座位、对局 ID、连续序号和 `beforeHash`。一次只转交一个提议。另一端独立验算，回复带一次性提议编号的确认。只有两端结果完全匹配才写入日志，并将同一 `ActionEnvelope` 回送至双方 `MatchTransport.incoming`。提交时控制器再次验证，并将事件交给现有战场。
3. 连接异常、超时或拒绝确认会解除正在等待的 `dispatch`。重连以设备保存的凭据恢复座位，同时撤销旧连接。房间发回已确认日志，客户端核对先前确认的前缀，以 `MatchController.resume` 和 `ReplayTimeline.verify` 逐步验证所有信封与终局哈希。未确认的动作不会自动重发。
4. [FriendVault](lib/state/friend_vault.dart) 复用 `ModStore.scope`，用 `friends.v1` 单独保存重连信息和完成的回放。`BattleVault` 拒绝写入好友对局。在联机前中断的单机对局不会被覆盖。沿用 `LSR1` 格式和历史规则兼容路径。

### 信任边界与验证

公网房间只负责确认顺序和双方提交的一致性。两个设备持有完整牌组和确定性种子，正常 UI 对隐藏牌做视角投影。修改客户端仍能推演手牌或拒绝应答。该模式适合互相信任的好友，不能作为有排名或奖励的竞技服务。局域网 WS 为明文，邀请码在同一网络可被发现。

具体消息与异常处理见[联机协议](docs/MULTIPLAYER.md)，费用边界和上线步骤见[部署说明](docs/DEPLOYMENT.md)。自动验证包括[双端对局](test/core/friends_test.dart)、[Worker 休眠和恢复](worker/test/room.test.mjs)、[隔离网络实测](tool/test_lan_offline.sh)和[网页与原生端互通](tool/test_web_pair.py)。
