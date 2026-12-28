# 工坊规则文本速查

[从示例开始](ADVANCED_EDITOR.md) · [领航炮手的完整规则](examples/buoy.json) · [导入与导出](CONTENT.md)

按工坊「规则文本」的格式填写。枚举值区分大小写。先选模板、点「复制规则」再改其中一项，可以直接观察预览变化。

| 位置 | 常用字段 |
| --- | --- |
| 最外层 | 能力数组。清空能力用 `[]`，指令和反制仍需有有效效果才能保存 |
| 能力 | `trigger`、`effects` 必填。可用 `condition`、`skill`、`branch`、`limit`、`uses`、`lifetime`、`stackLimit`、`bearer` |
| 条件 | 单项用 `test`，按需补 `side`、`compare`、`value`、`key`、`trait`、`kind` 或公式 `measure`。多项用 `join` 和条件数组 `children` |
| 效果 | `type` 必填。`selector` 默认自身。数值默认 `amount = 1`，防御变化默认 `defense = 0`。选用的数值公式优先于常数 |
| 目标 | `target` 必填。可选 `side`、`kind`、`trait`、`includeHq`、`lane`、`maxAttack` 和复合筛选 `where`。部分效果可选 `allowEmpty`、`radius`、`shuffled`、`skip`、`take` 或 `takeFrom`、`union` |
| 公式 | `metric` 必填。可选 `side`、`where`、`key`、`factor`、`divisor`、`offset`、`cap`。公式放入 `amountFrom`、`defenseFrom`、`takeFrom`、`repeat` 或条件的 `measure` |
| 牌筛选 | `family`、`kind`、`nation`、`rarity`、`skill`、`id`、`external`、`trait`、`without`。场上可增加 `lane` 及按上下文选择 `other`、`sameName` |
| 数值筛选 | `minAttack`、`maxAttack`、`minHealth`、`maxHealth`、`minPrintedHealth`、`minCost`、`maxCost`、`minOperation`、`maxOperation`、`minTraits`、`maxTraits`。所有条件同时满足 |
| 调整 | `adjust` 可填 `attack`、`health`、`cost`、`operation`，副本还可选 `resistance`、`grant`、`second`。默认改变量，`absolute = true` 表示指定值 |

## 触发时机 trigger

指令的持续时机用于 `next`、`turn` 或 `ongoing`。本回合结束后，`turn` 会先于 `refill` 和 `turnStart` 失效，这两个时机须用 `next` 或 `ongoing`。授予亡计另用 `death` 和 `bearer`。旧版 `capture` 仅在夺取前线时响应，通常建议选 `enterFront`。

| 取值 | 编辑器显示 | 可选来源 |
| --- | --- | --- |
| `deploy` | 部署 | 单位与总部、指令 |
| `beforeAttack` | 攻击前 | 单位与总部 |
| `hurt` | 受到伤害后 | 单位与总部 |
| `death` | 亡计 | 单位与总部 |
| `turnStart` | 己方回合开始时 | 单位与总部、持续指令 |
| `turnEnd` | 己方回合结束时 | 单位与总部、持续指令 |
| `enterFront` | 进入前线时 | 单位与总部 |
| `enemyPlay` | 敌方出牌时 | 反制 |
| `enemyAttack` | 敌方攻击时 | 反制 |
| `kill` | 击毁敌军后 | 单位与总部 |
| `capture` | 夺取前线时 | 单位与总部 |
| `allyDeploy` | 其他友军部署后 | 单位与总部、持续指令 |
| `enemyDeploy` | 敌军部署后 | 单位与总部、持续指令 |
| `allyDeath` | 其他友军阵亡后 | 单位与总部、持续指令 |
| `enemyDeath` | 敌军阵亡后 | 单位与总部、持续指令 |
| `allyMarch` | 其他友军进入前线时 | 单位与总部、持续指令 |
| `enemyMarch` | 敌军进入前线时 | 单位与总部、反制、持续指令 |
| `resistance` | 己方结算抵抗后 | 单位与总部、持续指令 |
| `smokeLifted` | 失去烟幕时 | 单位与总部 |
| `recalled` | 被撤回手牌时 | 单位与总部 |
| `afterAttack` | 攻击后 | 单位与总部 |
| `enemyGrowth` | 敌方增加指挥点槽后 | 单位与总部、反制、持续指令 |
| `hqHurt` | 己方总部受伤后 | 单位与总部、反制、持续指令 |
| `allyOrder` | 己方指令结算后 | 单位与总部 |
| `enemyOrder` | 敌方指令结算后 | 单位与总部、持续指令 |
| `passive` | 常驻 | 单位与总部、指令 |
| `refill` | 己方补充指挥点后 | 持续指令 |
| `enemyHqHurt` | 敌方总部受伤后 | 单位与总部、持续指令 |
| `beforeHqHurt` | 己方总部即将受伤时 | 反制 |

## 效果 type

右栏列出常用参数。`amountFrom` 指动态数值，`match` 用于筛选牌，`selector.where` 用于筛选单位。指定牌时用 `token` 填写卡牌 ID。选择目标会更新下一步可用的 `previous`。

| 取值 | 编辑器显示 | 关联参数 |
| --- | --- | --- |
| `damage` | 造成伤害 | `selector`、`amountFrom` |
| `heal` | 增加防御 | `selector`、`amountFrom` |
| `buff` | 改变攻防 | `selector`、`amountFrom`、`defenseFrom` |
| `grant` | 添加词条 | `selector`、`trait` |
| `remove` | 移除词条 | `selector`、`trait` |
| `draw` | 抽牌 | `amountFrom` |
| `credits` | 增减指挥点 | `amountFrom` |
| `summon` | 召唤衍生物 | `amountFrom`、`token` |
| `recall` | 撤回手牌 | `selector` |
| `suppress` | 抑制 | `selector` |
| `pin` | 压制 | `selector` |
| `immunity` | 免疫 | `selector` |
| `link` | 钳击 | `selector`、`amountFrom` |
| `retreat` | 撤退 | `selector` |
| `cancel` | 取消该行动 | — |
| `intel` | 情报 | — |
| `control` | 控制 | `selector` |
| `convert` | 转换 | `selector`、`token`、`scope` |
| `promote` | 晋升老兵 | `selector` |
| `barrage` | 齐射 | `selector`、`amountFrom` |
| `destroy` | 消灭 | `selector` |
| `capacity` | 增加空指挥点槽 | `amountFrom` |
| `filledCapacity` | 增加已填充的指挥点槽 | `amountFrom` |
| `destroyCapacity` | 摧毁指挥点槽 | `amountFrom` |
| `create` | 加入手牌 | `amountFrom`、`adjust`、`origin`、`token` |
| `mark` | 改变计数 | `amountFrom`、`key` |
| `shuffleIn` | 洗入牌库 | `amountFrom`、`adjust`、`origin`、`token` |
| `seek` | 检索并抽牌 | `amountFrom`、`match` |
| `discard` | 丢弃手牌 | `amountFrom`、`match`、`zone` |
| `reinforce` | 部署卡牌副本 | `amountFrom`、`adjust`、`destination`、`origin`、`token` |
| `modifyCards` | 修改手牌或牌库 | `adjust`、`match`、`zone`、`traits` |
| `setCapacity` | 设定指挥点槽 | `amountFrom` |
| `nextCredits` | 下回合增减指挥点 | `amountFrom` |
| `income` | 每回合增减指挥点 | `amountFrom` |
| `skipDraw` | 暂停抽牌 | — |
| `skipTurn` | 跳过回合 | `amountFrom` |
| `erase` | 移除单位 | `selector` |
| `setDefense` | 设定防御力 | `selector`、`amountFrom` |
| `setAttack` | 设定攻击力 | `selector`、`amountFrom` |
| `setOperation` | 设定行动费用 | `selector`、`amountFrom` |
| `triggerResistance` | 结算抵抗 | `selector` |
| `fight` | 立即交火 | `selector` |
| `distribute` | 逐点随机分配伤害 | `selector`、`amountFrom` |
| `split` | 均分伤害 | `selector`、`amountFrom` |
| `volley` | 同时造成伤害 | `selector`、`amountFrom` |
| `duplicate` | 复制场上单位 | `selector`、`amountFrom`、`adjust`、`destination` |
| `pieceMark` | 改变单位计数 | `selector`、`amountFrom`、`key` |
| `protect` | 免受抑制 | `selector` |
| `remember` | 记录目标 | `selector`、`key` |
| `eraseRemembered` | 移除已记录的目标 | `key` |
| `passive` | 常驻能力 | `passive` |
| `redirect` | 转移总部伤害 | — |
| `victory` | 获得胜利 | — |
| `orderDiscount` | 下一张指令减费 | `amountFrom` |
| `select` | 选取一组单位 | `selector` |
| `topDeck` | 放回牌库顶 | `selector` |
| `adjustUnit` | 调整场上数值 | `selector`、`adjust` |
| `quickAction` | 临时行动费与闪击 | `selector` |
| `scaleOperation` | 按倍数调整行动费 | `selector`、`amountFrom` |
| `redeploy` | 原阵线替换 | `selector`、`token`、`farewell` |
| `discover` | 开发卡牌 | `key`、`adjust`、`match` |
| `randomReward` | 随机强化或授予词条 | `selector`、`traits` |

## 数值来源 metric

默认 `factor = 1`、`divisor = 1`、`offset = 0`、`cap = 999`。先乘再除，向零取整，然后加偏移，最后按绝对值封顶。分母为 1 至 99，倍率为非零整数且绝对值最多 99。上一步目标数需要前面至少有一个效果。

| 取值 | 编辑器显示 | 选择来源 |
| --- | --- | --- |
| `units` | 单位数 | `side`、`where` |
| `attackSum` | 单位攻击力总和 | `side`、`where` |
| `attackLead` | 敌方比己方多出的单位总攻击力 | — |
| `healthSum` | 单位防御力总和 | `side`、`where` |
| `kinds` | 兵种数 | `side`、`where` |
| `pieces` | 在场牌数 | `side`、`where` |
| `hqHealth` | 总部防御力 | `side` |
| `capacity` | 指挥点槽数 | `side` |
| `credits` | 可用指挥点 | `side` |
| `handSize` | 手牌数 | `side` |
| `deckSize` | 牌库张数 | `side`、`where` |
| `discardSize` | 弃牌区张数 | `side`、`where` |
| `marks` | 玩家计数 | `side`、`key` |
| `casualties` | 本局阵亡单位数 | `side` |
| `lostSlots` | 本局损失的指挥点槽 | `side` |
| `sharedCapacity` | 双方较少的指挥点槽数 | — |
| `turn` | 当前回合数 | — |
| `selfAttack` | 自身攻击力 | 需要自身 |
| `selfHealth` | 自身防御力 | 需要自身 |
| `printedHealth` | 本牌基础防御力 | 需要自身 |
| `selfResistance` | 自身抵抗值 | 需要自身 |
| `selfMark` | 自身计数 | `key`、需要自身 |
| `sourceAttack` | 触发源攻击力 | — |
| `sourceHealth` | 触发源防御力 | — |
| `sourceOperation` | 触发源行动费用 | — |
| `sourceCost` | 触发源部署费用 | — |
| `targetAttack` | 选定目标攻击力 | 需要目标 |
| `targetHealth` | 选定目标防御力 | 需要目标 |
| `targetTotal` | 选定目标攻防之和 | 需要目标 |
| `targetOperation` | 选定目标行动费用 | 需要目标 |
| `eventAmount` | 本次事件数值 | — |
| `previousCount` | 上一步目标数 | — |

## 目标 target

| 取值 | 编辑器显示 |
| --- | --- |
| `manual` | 选定目标 |
| `self` | 自身 |
| `source` | 触发源 |
| `ownHq` | 己方总部 |
| `enemyHq` | 敌方总部 |
| `allAllies` | 全体友军 |
| `allEnemies` | 全体敌军 |
| `randomAlly` | 一个随机友军 |
| `randomEnemy` | 一个随机敌军 |
| `adjacent` | 相邻友军 |
| `all` | 全场单位 |
| `previous` | 上一步的目标 |
| `matching` | 选定目标及其同方同名单位 |

## 条件 test

| 取值 | 编辑器显示 |
| --- | --- |
| `frontline` | 前线归属 |
| `unitCount` | 在场单位数 |
| `kind` | 目标牌型 |
| `trait` | 目标词条 |
| `hqHealth` | 总部防御 |
| `health` | 目标防御 |
| `inFront` | 目标在前线 |
| `knownCards` | 敌方明牌数量 |
| `namedUnits` | 其他带指定特性的单位数 |
| `marks` | 计数器数值 |
| `handSize` | 手牌数 |
| `capacity` | 指挥点槽数 |
| `measure` | 比较动态数值 |
| `nation` | 玩家主国 |
| `selfTrait` | 自身当前词条 |
| `cardTrait` | 本牌原有词条 |
| `targetNation` | 目标所属主国 |

## 条件组合 join

| 取值 | 编辑器显示 |
| --- | --- |
| `all` | 全部满足 |
| `any` | 满足任一 |
| `not` | 条件不成立 |

## 数量比较 compare

| 取值 | 编辑器显示 |
| --- | --- |
| `atLeast` | 至少 |
| `atMost` | 至多 |
| `equal` | 等于 |

## 分支 branch

| 取值 | 编辑器显示 |
| --- | --- |
| `sequence` | 按顺序执行 |
| `fallback` | 否则 |
| `choice` | 玩家任选一项 |
| `random` | 随机一项 |

## 持续时间 lifetime

| 取值 | 编辑器显示 |
| --- | --- |
| `instant` | 随卡牌结算 |
| `next` | 下次满足时 |
| `turn` | 本回合持续 |
| `ongoing` | 整局持续 |
| `granted` | 授予单位亡计 |

## 每回合限次 limit

| 取值 | 编辑器显示 |
| --- | --- |
| `none` | 不限次数 |
| `perUnit` | 每个单位单独计次 |
| `perCard` | 同名卡牌共用次数 |
| `shared` | 同名特性共用次数 |

## 常驻规则 passive

使用 `trigger = passive` 和 `type = passive`。同一种常驻规则不可在同一张牌上重复出现。根据类型和牌型，仍需通过卡牌体检。

| 取值 | 编辑器显示 | 关联参数 |
| --- | --- | --- |
| `incomingLimit` | 单次伤害上限 | `amount` |
| `combatLimit` | 交火伤害上限 | `amount` |
| `combatMultiplier` | 交火伤害倍数 | `amount`、`match` |
| `combatBonus` | 交火额外伤害 | `amount`、`match` |
| `extraAttack` | 额外攻击机会 | — |
| `priorityTarget` | 必须优先攻击 | — |
| `untargetable` | 指令不可指定 | — |
| `alsoTank` | 同时视为坦克 | — |
| `cannotAttack` | 不能主动攻击 | — |
| `fixedAttack` | 攻击力固定 | — |
| `cannotDiscard` | 不能被弃置 | — |
| `visible` | 在手牌中公开 | — |
| `deployOnDraw` | 抽到即部署 | — |
| `autoDeploy` | 满足场面条件自动部署 | `amount`、`match` |
| `autoDraw` | 指定回合自动抽取 | `amount` |
| `discount` | 按场面减费 | `amount`、`match` |
| `suppressProof` | 免受抑制 | — |
| `holdUntil` | 达到指定手牌数才保留 | `amount` |
| `research` | 视为研发牌 | — |

## 阵列 lane

| 取值 | 编辑器显示 |
| --- | --- |
| `support` | 支援线 |
| `front` | 前线 |

## 所属方 side

`any` 用于前线归属时表示无人控制。计数、指挥点等单方指标只能选择己方或敌方。

| 取值 | 编辑器显示 |
| --- | --- |
| `ally` | 己方 |
| `enemy` | 敌方 |
| `any` | 双方 |

## 筛选类别 family

| 取值 | 编辑器显示 |
| --- | --- |
| `unit` | 单位 |
| `air` | 空军 |
| `land` | 地面单位 |
| `nonCounter` | 单位或指令 |
| `collectible` | 可组入卡组的牌 |

## 牌型 kind

| 取值 | 编辑器显示 |
| --- | --- |
| `headquarters` | 总部 |
| `infantry` | 步兵 |
| `tank` | 坦克 |
| `artillery` | 火炮 |
| `fighter` | 战斗机 |
| `bomber` | 轰炸机 |
| `order` | 指令 |
| `counter` | 反制 |

## 稀有度 rarity

| 取值 | 编辑器显示 |
| --- | --- |
| `standard` | 普通 |
| `limited` | 限定 |
| `special` | 特殊 |
| `elite` | 精英 |

## 词条 trait

可供筛选的词条中有些只能在战斗中获得。例如 `captured` 和 `veteran` 不能直接写入初始词条。

| 取值 | 编辑器显示 |
| --- | --- |
| `blitz` | 闪击 |
| `guard` | 守护 |
| `ambush` | 伏击 |
| `smoke` | 烟幕 |
| `armor` | 重甲 |
| `doubleStrike` | 奋战 |
| `mobilize` | 动员 |
| `mountain` | 山地 |
| `shock` | 冲击 |
| `covert` | 隐蔽 |
| `cooperation` | 协力 |
| `salvage` | 收缴 |
| `captured` | 被收缴 |
| `veteran` | 老兵 |
| `resistance` | 抵抗 |

## 副本来源 origin

| 取值 | 编辑器显示 |
| --- | --- |
| `specified` | 指定卡牌 |
| `self` | 本牌副本 |
| `lastLoss` | 最近阵亡的单位 |
| `chosen` | 选定目标的副本 |

## 部署区域 destination

| 取值 | 编辑器显示 |
| --- | --- |
| `support` | 支援线 |
| `front` | 前线 |
| `supportFirst` | 优先支援线 |
| `frontFirst` | 优先前线 |

## 作用区域 zone

| 取值 | 编辑器显示 |
| --- | --- |
| `hand` | 手牌 |
| `deck` | 牌库 |
| `both` | 手牌和牌库 |

## 重新部署前的亡计 farewell

| 取值 | 编辑器显示 |
| --- | --- |
| `none` | 不触发亡计 |
| `front` | 只触发前线亡计 |
| `support` | 只触发支援线亡计 |
| `all` | 触发全部亡计 |

## 转换范围 scope

| 取值 | 编辑器显示 |
| --- | --- |
| `unit` | 指定单位 |
| `formation` | 目标及相邻单位 |
| `chosenHand` | 手选另一张己方手牌 |
| `randomHand` | 随机手牌 |
| `allHand` | 所有手牌 |
| `topDeck` | 牌库顶 |
| `randomDeck` | 牌库随机 |
| `allDeck` | 整个牌库 |

此表由 [tool/rule_reference.dart](../tool/rule_reference.dart) 从引擎枚举和中文界面文案生成。
