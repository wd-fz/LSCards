# LSCards 卡牌脚本接口

[编程入门与完整示例](SCRIPTING.md) · [工坊指南](CONTENT.md) · [规则文本字段](RULE_REFERENCE.md)

本页由 `dart tool/script_reference.dart` 从高级编辑器使用的接口表生成。在编辑器打开「编程参考」可以搜索中文说明并插入对应语句。

## 事件

同一个词条中的所有事件都必须适用于绑定的牌型。标注「仅词条」的事件只能写在词条库，查询事件的每条执行路径都要返回整数。

| 声明 | 牌型 | 说明 |
| --- | --- | --- |
| `on deploy` | 单位、指令 | 部署 |
| `on beforeAttack` | 单位 | 攻击前 |
| `on hurt` | 单位、总部 | 受到伤害后 |
| `on death` | 单位 | 亡计 |
| `on turnStart` | 单位、总部 | 己方回合开始时 |
| `on turnEnd` | 单位、总部 | 己方回合结束时 |
| `on enterFront` | 单位 | 进入前线时 |
| `on enemyPlay` | 反制 | 敌方出牌时。target 是指定目标，无目标为 none。激活反制时不会触发脚本 |
| `on enemyAttack` | 反制 | 敌方攻击时。source 是攻击者，target 是被攻击单位或总部 |
| `on kill` | 单位、总部 | 击毁敌军后。target 可读取被击毁单位离场时的属性，无法再对它施加效果 |
| `on allyDeploy` | 单位、总部 | 其他友军部署后 |
| `on enemyDeploy` | 单位、总部 | 敌军部署后 |
| `on allyDeath` | 单位、总部 | 其他友军阵亡后 |
| `on enemyDeath` | 单位、总部 | 敌军阵亡后 |
| `on allyMarch` | 单位、总部 | 其他友军进入前线时 |
| `on enemyMarch` | 单位、反制、总部 | 敌军进入前线时 |
| `on resistance` | 单位、总部 | 己方结算抵抗后 |
| `on smokeLifted` | 单位 | 失去烟幕时 |
| `on recalled` | 单位 | 被撤回手牌时 |
| `on afterAttack` | 单位 | 攻击后 |
| `on enemyGrowth` | 单位、反制、总部 | 敌方增加指挥点槽后 |
| `on hqHurt` | 单位、反制、总部 | 己方总部受伤后 |
| `on allyOrder` | 单位、总部 | 己方指令结算后 |
| `on enemyOrder` | 单位、总部 | 敌方指令结算后 |
| `on enemyHqHurt` | 单位、总部 | 敌方总部受伤后 |
| `on beforeHqHurt` | 反制 | 己方总部即将受伤时 |
| `on price` | 单位、指令 | 只读查询 · 手牌费用，返回新费用 |
| `on entry` | 单位 | 只读查询 · 入场前，返回防御变化。负数为无视重甲的自伤 |
| `on incoming` | 单位、总部 | 只读查询 · 受到伤害前，返回实际承受的伤害 |
| `on activate` | 单位 | 仅词条 · 被脚本主动触发的词条 |
| `on stacksChanged` | 单位、总部 | 仅词条 · 此词条在场上增减时，level 是新层数，value 是实际变化量，移除时 level 为 0 |
| `on signal("信号名")` | 单位、总部 | 收到己方脚本发出的同名信号 |

## 函数

类型后的问号标出可选参数。`owner` 可传玩家或单位，`any` 可传任意有值的表达式，`void` 表示没有返回值。编号、计数名和信号名使用带引号的常量。条件、目标筛选和查询只能调用只读函数。

| 调用与返回值 | 只读 | 说明 |
| --- | --- | --- |
| `min(int, int) → int` | 是 | 取较小的数 |
| `max(int, int) → int` | 是 | 取较大的数 |
| `abs(int) → int` | 是 | 取绝对值 |
| `clamp(int, int, int) → int` | 是 | 将第一个数限制在后两个数之间 |
| `at(units, int) → unit` | 是 | 取列表中指定位置的单位。从 0 开始，越界为 none |
| `adjacent(unit, unit) → bool` | 是 | 两个单位是否相邻 |
| `neighbors(unit) → units` | 是 | 相邻的己方单位，不含总部 |
| `has(unit, text) → bool` | 是 | 是否有指定编号的词条 |
| `stacks(unit, text) → int` | 是 | 读取词条层数，没有时为 0 |
| `count(units, text) → int` | 是 | 统计带指定词条的单位数 |
| `get(owner, text) → int` | 是 | 读取玩家或单位计数，默认 0 |
| `roll(int) → int` | 否 | 从 0 到参数减 1 取随机整数。非正参数返回 0 |
| `pick(units) → unit` | 否 | 随机选一个单位，空列表返回 none |
| `shuffle(units) → units` | 否 | 将单位列表随机排序，保留原列表 |
| `set(owner, text, int)` | 否 | 写入玩家或单位计数，范围 0 至 999 |
| `add(owner, text, int)` | 否 | 增减玩家或单位计数 |
| `damage(unit, int)` | 否 | 造成指定数值的能力伤害 |
| `blast(units, int)` | 否 | 对列表中的单位同时造成伤害 |
| `destroy(unit)` | 否 | 摧毁单位，触发亡计 |
| `heal(unit, int)` | 否 | 增加单位或总部防御，允许突破初始值 |
| `buff(unit, int, int)` | 否 | 调整攻击与防御，允许负值及超出初始防御 |
| `setAttack(unit, int)` | 否 | 将单位攻击设为指定值 |
| `setDefense(unit, int)` | 否 | 将单位或总部防御设为指定值，降至 0 会被击毁 |
| `setOperation(unit, int)` | 否 | 将单位行动费用设为指定值 |
| `control(unit)` | 否 | 在战线允许时获得敌方单位的控制权 |
| `convert(unit, text)` | 否 | 将场上单位转换为指定单位，不触发部署或亡计 |
| `link(unit, int)` | 否 | 与另一个友方单位钳击，各增加指定攻击力 |
| `suppress(unit)` | 否 | 抑制单位，清除附加能力与词条 |
| `pin(unit)` | 否 | 压制单位 |
| `recall(unit)` | 否 | 将单位移回手牌 |
| `retreat(unit)` | 否 | 令前线单位撤退 |
| `ready(unit)` | 否 | 使单位可以行动 |
| `immune(unit)` | 否 | 使单位获得免疫 |
| `grant(unit, text, int?)` | 否 | 赋予或叠加词条，省略数量时为 1 |
| `remove(unit, text, int?)` | 否 | 移除指定层数的词条，省略数量时全部移除 |
| `activate(unit, text)` | 否 | 令目标现有的词条响应 activate 或再次结算入场变化 |
| `summon(player, text) → unit` | 否 | 召唤单位至支援线，返回单位或 none |
| `create(player, text)` | 否 | 将指定牌加入手牌 |
| `shuffleIn(player, text)` | 否 | 将指定牌洗入牌库 |
| `draw(player, int)` | 否 | 抽牌，最多 9 张 |
| `discard(player)` | 否 | 随机弃一张手牌 |
| `credits(player, int)` | 否 | 增减指挥点，独立于点槽，最多 24 点 |
| `slots(player, int)` | 否 | 增加空点槽或摧毁点槽 |
| `filledSlots(player, int)` | 否 | 增加并填满新点槽 |
| `intel(player, int)` | 否 | 侦察对方手牌 |
| `cancel()` | 否 | 反制取消敌方打出或攻击 |
| `redirect()` | 否 | 反制将本次总部伤害转向对面 |
| `emit(text, int)` | 否 | 向友方场上单位和总部发送自定义信号和数值 |
| `trace(any)` | 否 | 仅在本地试算中显示表达式的值 |

## 变量与属性

| 写法 | 说明 |
| --- | --- |
| `me  ·  player` | 本方玩家 |
| `foe  ·  player` | 对方玩家 |
| `active  ·  player` | 当前行动的玩家 |
| `self  ·  unit` | 脚本所属单位或总部。指令、反制没有自身单位 |
| `target  ·  unit` | 本次打出时选择的目标，或事件提供的目标 |
| `source  ·  unit` | 事件来源。无来源为 none |
| `hq  ·  unit` | 本方总部 |
| `enemyHQ  ·  unit` | 敌方总部 |
| `none  ·  unit` | 没有单位 |
| `allies  ·  units` | 本方场上单位，不含总部 |
| `others  ·  units` | 除自身之外的本方单位 |
| `enemies  ·  units` | 可见敌方单位，不含总部 |
| `board  ·  units` | 双方可见单位，不含总部 |
| `value  ·  int` | 事件携带的整数、信号数值或查询初始值 |
| `level  ·  int` | 当前词条的层数。卡牌脚本中为 1 |
| `turn  ·  int` | 当前回合数 |
| `cardId  ·  text` | 本牌的编号 |
| `playedId  ·  text` | 本次事件涉及的牌编号 |
| `playedKind  ·  text` | 涉及牌的类型，如 "tank" 或 "order" |
| `event  ·  text` | 当前事件名 |
| `unit.attack  ·  int` | 攻击力 |
| `unit.defense  ·  int` | 当前防御 |
| `unit.health  ·  int` | 当前防御 |
| `unit.maxDefense  ·  int` | 防御上限 |
| `unit.cost  ·  int` | 卡牌费用 |
| `unit.operation  ·  int` | 行动费用 |
| `unit.armor  ·  int` | 重甲层数 |
| `unit.uid  ·  int` | 对局中的单位编号 |
| `unit.slot  ·  int` | 所在线中从 0 开始的位置 |
| `unit.owner  ·  player` | 当前控制者 |
| `unit.kind  ·  text` | 卡牌类型 |
| `unit.id  ·  text` | 卡牌编号 |
| `unit.nation  ·  text` | 阵营编号 |
| `unit.front  ·  bool` | 是否在前线，或玩家是否控制前线 |
| `unit.wounded  ·  bool` | 是否受伤 |
| `unit.alive  ·  bool` | 是否还在场上 |
| `unit.fresh  ·  bool` | 是否刚部署 |
| `unit.suppressed  ·  bool` | 是否被抑制 |
| `unit.pinned  ·  bool` | 是否被压制 |
| `unit.hq  ·  bool` | 是否是总部，或玩家的总部 |
| `unit.air  ·  bool` | 是否为空中单位 |
| `unit.ground  ·  bool` | 是否为地面单位 |
| `unit.immune  ·  bool` | 是否免疫 |
| `player.credits  ·  int` | 当前指挥点 |
| `player.slots  ·  int` | 当前点槽 |
| `player.handSize  ·  int` | 手牌数量 |
| `player.deckSize  ·  int` | 牌库剩余张数 |
| `player.losses  ·  int` | 己方累计损失的单位数 |
| `player.lostSlots  ·  int` | 累计损失的点槽数 |
| `player.front  ·  bool` | 是否在前线，或玩家是否控制前线 |
| `player.hq  ·  unit` | 是否是总部，或玩家的总部 |
| `player.units  ·  units` | 玩家的场上单位 |
| `player.other  ·  player` | 另一位玩家 |
| `player.nation  ·  text` | 阵营编号 |
| `units.length  ·  int` | 列表长度 |
| `units.empty  ·  bool` | 列表是否为空 |

## 语法和手选目标

| 写法 | 说明 |
| --- | --- |
| `target enemy` | 手选敌方单位。可追加 where 条件。 |
| `target ally` | 手选友方单位。可追加 where 条件。 |
| `target unit` | 手选任意单位。可追加 where 条件。 |
| `target enemyAll` | 手选敌方单位或总部。可追加 where 条件。 |
| `target allyAll` | 手选友方单位或总部。可追加 where 条件。 |
| `target any` | 手选任意单位或总部。可追加 where 条件。 |
| `on … when …` | 仅在条件为真时执行事件。条件不能改变局面或取随机数。 |
| `fn 名称(参数: 类型): 类型` | 自定义函数。类型有 int、bool、text、unit、units、player 和 void。 |
| `let 名称 = 表达式` | 定义只读局部变量，可用中文命名。 |
| `var 名称 = 表达式` | 定义可变局部变量，支持 =、+=、-=、*=、/= 和 %=。 |
| `if … else …` | 按条件分支。逻辑运算使用 &&、\|\| 和 !。 |
| `for 单位 in 列表` | 遍历一次列表快照，单位状态跟随实际结算。 |
| `repeat 次数` | 重复执行，单次上限 64 次。 |
| `break` | 退出当前循环。 |
| `continue` | 跳到下一轮循环。 |
| `return` | 提前结束本段代码，或返回函数和查询的结果。 |
| `[下标]` | 列表从 0 开始。超出范围返回 none。 |
| `// 注释` | 注释不会参与执行。 |

## 系统词条与兼容词条编号

用 `has(u, "guard")` 检查守护。自创词条用当前模组中定义的固定编号。`resistance` 的默认行为来自可编辑的兼容定义。

| 写法 | 说明 |
| --- | --- |
| `抵抗 · resistance` | 入场时，若已有其他抵抗友军，获得 {n} 防御。否则自身受到 {n} 点伤害，无视重甲。 |
| `闪击 · blitz` | 系统战斗词条 |
| `守护 · guard` | 系统战斗词条 |
| `伏击 · ambush` | 系统战斗词条 |
| `烟幕 · smoke` | 系统战斗词条 |
| `重甲 · armor` | 系统战斗词条 |
| `奋战 · doubleStrike` | 系统战斗词条 |
| `动员 · mobilize` | 系统战斗词条 |
| `山地 · mountain` | 系统战斗词条 |
| `冲击 · shock` | 系统战斗词条 |
| `隐蔽 · covert` | 系统战斗词条 |
| `协力 · cooperation` | 系统战斗词条 |
| `收缴 · salvage` | 系统战斗词条 |
| `被收缴 · captured` | 系统战斗词条 |
| `老兵 · veteran` | 系统战斗词条 |
