# 制卡与卡包指南

## 做一张“海峡联络队”

这张步兵部署时检查两件事。敌方必须控制前线，己方至少有一个在场单位。条件都成立时，先抽一张牌，再对敌方总部造成 3 点伤害。

1. 在「制卡工坊」点「新建卡牌」，输入名称，保留自动分配的编号。把部署费用改成 0，预览下方会提示免费连锁风险。改回 2 后警告消失。
2. 在「效果」里添加能力，触发器选「部署时」。添加「全部满足」条件组，加入「敌方控制前线」和「己方在场单位数至少 1」。可以继续嵌套「满足任一」或「非」。
3. 将伤害目标设为敌方总部，数值设为 3。再添加一次己方抽牌，拖动左侧手柄，把抽牌移到伤害之前。自动说明会跟随顺序变化。关闭自动生成后可以自写文案，结算仍由效果树决定。
4. 在「构图」中选择本地插画或复用已有插图。拖动调整焦点，滚轮或双指缩放，双击重置镜头。没有插画时会显示兵种军标。
5. 点击「沙盒试牌」，选择第一张手牌并部署到己方空位。指挥点从 99 变为 97，敌方总部损失 3 点防御。因为打出的牌补回了一张，手牌数量不变。点右上角箭头返回，继续修改或保存。
6. 保存后当前卡包立即生效。打开「卡包与分享」菜单导出备份。导入整包和恢复内置版都会先询问，替换前请导出需要保留的自定义内容。

![海峡联络队的条件组、实时预览与效果顺序](images/effects.png)

沙盒只保留本次需要的卡牌、总部及召唤引用，临时生成靶子。测试总部时会直接替换己方总部。试牌不会覆盖正式对局、卡组或战绩。

## 交换内容

| 格式 | 入口与用途 |
| --- | --- |
| `.kpack` | 工坊导入、导出整包。导出包含当前的有效草稿，保存才会更新本机活动卡包 |
| `LSC1.`、`.lscard` | 工坊分享单卡。内置图集可按引用复用，自带插画随码传输，图片较大时建议用文件。普通卡编号冲突时自动分配新编号 |
| `LSD1.` | 卡组构筑页的分享码。导入会重新检查当前卡池、阵营和张数，不携带卡图或新规则 |
| `LSR1.`、对局 JSON | 在「战斗记录」导入。整局会先重放校验，结束后可换视角。分享码包含双方卡组和整场行动 |

分享码由前缀、点号和去掉末尾填充的 Base64URL 组成，内部是 zlib 压缩的规范化 UTF-8 JSON。分享前请自行核对自定义图片的使用权。

## 从源码构建卡包

```sh
flutter pub get
dart run tool/build_pack.dart
dart run tool/verify.dart assets/harbor.kpack
```

修改 [content](../content) 下的阵营、卡牌、文案或构图文件后再运行打包脚本。默认保留当前 `assets/harbor.kpack` 中的原始插画，由 [sound_bank.dart](../tool/sound_bank.dart) 合成 WAV 音效。传入一个包含 `harbor.png`、`tide.png` 和 `ridge.png` 的目录可替换整套插图。后两张默认各为 4 × 4 图集，`index` 从左上角 0 起按行递增。

`dart run tool/build_pack.dart --no-art` 会用无插图版本覆盖输出文件。需要复原插图时再传入原始图片目录或恢复先前备份。

| ZIP 路径 | 内容 |
| --- | --- |
| `manifest.json` | `format` 和 `engine` 目前均为 1，含包 ID 和两个哈希 |
| `rules/factions.json`、`rules/cards.json` | 阵营指向所属总部。卡牌包括基础属性、词条与能力数组 |
| `locale/zh_CN.json` | `name.<id>`、`text.<id>`、`auto.<id>` 及界面文案 |
| `assets/appearance.json`、`assets/art/` | 构图、图集网格、缩放、焦点、双色印刷、暗角、扫光和原始图片 |
| `assets/training.json` | 内置训练的初始布局，独立于正式对局规则。工坊导入的包中这项可省略 |
| `assets/sfx/` | 部署、开火、阵亡、推进、回合、反制与胜利提示音 |

`rulesHash` 对 `rules/` 各相对路径和解析后的 JSON 一起规范化并计算 SHA-256，数组顺序有意义。`cosmeticHash` 对 `locale/` 和 `assets/` 各文件的路径与字节摘要组成的对象计算 SHA-256。ZIP 时间戳与清单自身不参与这两项计算。改动插画不会让对局失效。改动规则后，切回原规则包即可找回对应的存档和历史。

## 效果定义

示例中的能力可以写成以下对象，放在卡牌的 `abilities` 数组里。

```json
{
  "trigger": "deploy",
  "condition": {
    "join": "all",
    "children": [
      {"test": "frontline", "side": "enemy"},
      {"test": "unitCount", "side": "ally", "compare": "atLeast", "value": 1}
    ]
  },
  "effects": [
    {"type": "draw", "selector": {"target": "self"}, "amount": 1},
    {"type": "damage", "selector": {"target": "enemyHq"}, "amount": 3}
  ]
}
```

- 可用枚举见 [nodes.dart](../lib/core/tcte/nodes.dart)，可直接编辑的样例见 [cards.json](../content/cards.json)。一个操作只能手动选择一个目标，多段手动指向须同时满足所有选择器。反制与其他自动触发不能临时向玩家询问目标。
- 伤害、治疗、抽牌、召唤使用正数。召唤引用必须指向已标记为衍生物的单位。反制的取消效果只在敌方出牌或攻击时有效。每张卡最多 16 个能力，每个能力最多 32 个效果，条件深度最多 10 层。
- 体检错误会阻止试牌、保存和导出。警告允许继续。运行时另有独立的连锁预算，详见[架构说明](../ARCHITECTURE.md)。
- 图片支持 PNG、JPEG、WebP。单张最多 8 MiB，任一边不超过 8192 像素，总面积不超过 16,777,216 像素。卡包文件上限 50 MiB，内容合计最多 48 MiB、256 个文件，最多 32 个阵营、512 张卡。

## 添加本地训练关卡

在 [training.json](../content/training.json) 中添加一个局面，再到 [zh_CN.json](../content/zh_CN.json) 中填写 `training.<id>.title`、`.topic` 和 `.hint`。关卡的 `cover` 引用一张已有卡牌，`faction` 与 `enemy` 分别是双方阵营，`credits` 是本回合可支配指挥点，`defense` 是敌方总部剩余防御。

双方总部固定在各自支援线的 2 号位。其余 `pieces` 按卡牌阵营归属，`slot` 从 0 到 4，`front: true` 表示共享前线。手牌 `hand` 和己方抽牌堆 `deck` 按数组顺序排列。敌方盖牌写在 `secrets`，反制效果需要抽牌时可用 `enemyDeck` 指定。

运行上方的打包脚本，并在 [测试用例](../test/training_solutions.dart) 中增加一条可行路线。战场上的总部编号分别是 1 和 2，单位从 3 开始按数组顺序编号。运行 `dart test test/core/training_test.dart` 核验。游戏接受任何能在本回合取胜的路线。
