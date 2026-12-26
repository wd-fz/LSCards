# 岬湾战线 · LSCards

一款本地可玩的原创战术卡牌游戏。选择主国和盟国，编组部队争夺前线。可以与电脑交手、双人热座或邀请好友联机，也可以自建阵营、设计卡牌，把整个模组分享给朋友。

[在浏览器中开局](https://cards.wd-fz.org/) · [下载 Android 1.5.1 测试包](https://github.com/wd-fz/LSCards/releases/download/test-51914619622-1/LSCards-test.apk) · [发布说明](https://github.com/wd-fz/LSCards/releases/tag/test-51914619622-1) · [校验文件](https://github.com/wd-fz/LSCards/releases/download/test-51914619622-1/SHA256SUMS.txt) · [规则与资料来源](docs/RULES.md) · [性能与对战验证](docs/VALIDATION.md)

**更新 Android 测试包前，请先[导出本机数据](#存档与备份)。** 不同运行器构建的 APK 使用独立测试签名，可能无法覆盖安装。请先在旧应用中导出模组、卡组码和回放码，再卸载旧版。卸载会清除本机对局、模组和训练进度。

![岬湾战线的指挥部与黄昏海岸](docs/images/home.png)

## 1.5.1 战场反馈

[观看 18 秒有声演示 · MP4](https://raw.githubusercontent.com/wd-fz/LSCards/main/docs/images/battle-1.5.1.mp4)

[![岬湾战线实战，轰炸机越过前线向坦克投弹](docs/images/air-raid.webp)](https://raw.githubusercontent.com/wd-fz/LSCards/main/docs/images/battle-1.5.1.mp4)

步兵点射、坦克直射、火炮抛射，战斗机用机枪扫射，轰炸机投下两枚炸弹。反击使用反击方的武器。受击数字表示实际扣除的防御，完全抵消会显示「抵挡」或「免疫」。前线易手、修复、钳击、抑制和击毁也有各自的动画和音效。

在 **设置** 或对局菜单中调节 **战场音效** 和音量。回放自动播放时沿用音量，手动跳转时保持安静。开启「跳过动画」或系统减少动态效果后，每个动作只保留一声主要提示。29 个音效全部随卡包提供，离线可用。原有存档、回放和联机规则保持兼容。

## 1.5.0 好友联机

如果 [网页版](https://cards.wd-fz.org/) 仍显示旧版本，可用 `Ctrl+Shift+R`（Mac 用 `⌘+Shift+R`）强制刷新。**请保留站点数据**，清除它会同时删除本地存档和房间重连凭据。

- **公网**支持网页和原生设备互通。房主点「好友联机 → 创建房间」，另一方填入 10 位邀请码。两人选好卡组后点击「准备」，房主即可进入战场。
- **局域网**只在原生端提供。两台设备接入同一网络后可自动发现房间，或填写房主显示的 IPv4 地址、端口和邀请码。完全断网也能玩，房主需保持应用开启。附近设备可以发现空房，请使用可信网络。
- **模组**需要双方事先导入同一套规则。协议版本、规则版本和卡包规则哈希必须一致，插画、音效等外观差异只会提示。
- **断线与再战**支持自动重连，也可从「最近的房间」返回。结算时双方同意即可再战，下一局交换先手。联机战绩和回放在「好友联机 → 联机战绩」，本机原有对局和进度单独保留。
- **请只邀请信任的好友。** 双方各自运行同一套游戏引擎，完整卡组和种子可被修改后的客户端读取，无法保证隐藏信息不被推算。

[联机操作与协议](docs/MULTIPLAYER.md) · [Cloudflare Free 部署和本地测试](docs/DEPLOYMENT.md) · [架构](ARCHITECTURE.md)

## 1.4 系列更新

**1.4.1** 采用两种 5:7 原创卡面。单位卡左上方标出出牌费，下方紧跟行动费，左右下角显示实时攻防。点牌看详情，拖动才出牌。网页独立绘制瞄准线。模组工坊可分别[保存空白卡框与 4:3 插画](docs/CONTENT.md#导出卡框和插画)。

新增 20 张带独立插画的卡牌。每套联合预组都收录了主国和盟国各两张新牌。「蓝色航道」适合尝试情报与隐蔽，「钢铁壁垒」可以夺取敌军单位。想试试自制牌，可以在 1.4 版模组工坊导入[侦听中队](https://raw.githubusercontent.com/wd-fz/LSCards/main/docs/examples/signal-team.lscard)，用沙盒体验[连续部署效果](docs/CONTENT.md#先侦察再检查明牌数)。

![全新卡面，包括步兵、火炮、战斗机、轰炸机、坦克、指令、反制与总部](docs/images/field-prints.png)

在 **战术训练 → 第 25 关「断桥追击」** 验证抑制。把两张「断桥行动」依次拖到同一名灯塔守卫上。第一张将 4 防打到 1，第二次抑制保留伤势，随后伤害使其阵亡。点击单位可对照卡面当前值与基础值。[查看逐步示例](docs/RULES.md#抑制保留伤势) · [查看第二次抑制的连续截图](docs/VALIDATION.md#android-11-实测)

[打开 1.4 实战回放码](docs/replays/v1.4.0.txt)，复制整行到「战斗记录 → 导入回放」。第 12 步至第 16 步可以看到受伤和阵亡。第 14 步切换双方视角，可以对照同一名隐蔽单位的正反面。第 22 步前线易主。

想自己试这场对局，可以用「卡组构筑 → 导入卡组」分别载入[听潮纵队](docs/examples/listening-column.txt)和[雪岭截击](docs/examples/bridge-intercept.txt)。两副都使用 1.4 内置牌库。新开局会重新洗牌，要重现原来的牌序，可以从回放里点「接手此步」。

## 第一局

选择 **开始对战 → 人机演习 → 进入战场**。可以用预选卡组，也可选 5 副纯主国或 5 副联合预组，再指定先后手。第一次玩可以先选「新兵」，或从「战术训练」开始。

- **点牌看详情，拖动才出牌。** 起手时按牌下的「换掉」标记要换的牌，再一起确认。长按、鼠标右键仍可看详情，鼠标在手牌上停留会展开预览。
- **查看情报**时点双方的手牌数量。敌方已揭示的手牌和己方被侦察的手牌会分别列出。点明牌可看详情。
- **部署单位**时拖到己方支援线两端或两张牌之间。需要指定部署目标时，再点高亮目标。钳击也可以选择「单独部署」。整排会自动补位。
- **打出指令**时拖到目标上。无目标指令和反制可拖到战场任意位置。拖出战场松手即可取消。手牌左上角的方章标明出牌费用，单位卡在方章正下方标明行动费用。每回合补满指挥点，上限逐步升至 12。补给不能占用反制预留的点数。可[导入两局回放](docs/VALIDATION.md#导入对比回放)核对人机费用。
- **推进和攻击**时将单位拖到前线或攻击目标。拖动时红色、蓝色数字分别预计敌我损失，问号表示反制或技能可能改变结果。将敌方总部防御降至 0 获胜。射程、守护、烟幕和反击规则见[作战手册](docs/RULES.md#队形与射程)。
- 热座换人时会隐藏整张牌桌，接手者点击「我已接手」才会看到自己的手牌。单机和热座不需要连接服务器。

![实战牌桌、双方支援线、共享前线与手牌](docs/images/battle.png)

## 可以做什么

| 入口 | 玩法 |
| --- | --- |
| 好友联机 | 公网跨平台、原生离线局域网、模组对局、重连、再战和独立战绩 |
| 开始对战 | 三档陪练 AI、双人热座、起手换牌、后手预备补给、可撤回的反制、奋战、溢出弃牌与疲劳 |
| 战术训练 | 从开始对战或作战手册进入。用 25 个独立局面练习队形、射程、反制、补给、山地、撤退、压制、钳击、免疫、情报、控制、隐蔽、协力与抑制等，记录最佳步数 |
| 卡组构筑 | 300 张可构筑牌，5 个主国、5 个专属盟国。可筛选阵营、稀有度、牌型和费用，搜索、自动补齐、逐轮征召或导入卡组码 |
| 模组工坊 | 建立独立的本地模组，添加主国和专属盟国，编辑卡牌、插图与效果，沙盒试牌，导入或导出整套内容 |
| 战斗记录 | 本机战绩和最近 10 局。可逐步回放、自动播放、切换视角、接手推演、复制或导入回放码。分享回放会透露双方整局行动及卡组 |

## 配一副卡组

**每副 40 张**，由 39 张可抽牌和 1 个主国总部组成。总部以 20 防御开场。总部和单位都可以叠加防御，突破牌面原值。39 张牌中，主国至少 27 张。可选一个盟国，最多带 12 张盟国牌。**精英牌只能来自主国。** 能独立领队的国家作为盟国时，也不能提供精英牌。专属盟国没有总部和精英牌。

点击卡牌查看详情，按加号加入卡组。征召时按「选择」拿牌。同名牌按卡牌编号限量。普通最多 4 张，限定 3 张，特殊 2 张，精英 1 张。[卡面示例](docs/RULES.md#牌面与结算)只标词条和这张牌的效果，完整规则可查「作战手册」。

![构筑器中的主国、盟国、稀有度与卡组上限](docs/images/deck.png)

## 创建模组

[下载示例模组「海角防线」](https://raw.githubusercontent.com/wd-fz/LSCards/main/docs/examples/cape-defense.kpack) · [配套卡组码「海崖驰援」](https://raw.githubusercontent.com/wd-fz/LSCards/main/docs/examples/cape-defense.txt) · [导入步骤](docs/CONTENT.md#先试玩一副联合卡组)

1. 进入 **模组工坊 → 新建模组**，填写名称。选择「自建主国」可从一支部队开始，默认附带 10 种起始牌，能直接组满 39 张。选择「扩展内置」可从现有 10 个阵营开始。
2. 点 **添加阵营**，选主国或专属盟国，填写名称和阵营色。主国自动创建总部。点阵营名称进入卡表，选择「新建卡牌」或[从模板新建](docs/CONTENT.md#从模板新建)。在「效果」里可以一键添加常用能力，编辑后用 99 点沙盒试牌。
3. **启用**后回到主界面组牌或开局。编辑未启用的模组不切换当前对局。可以把单个模组导出为 `.kpack`，导入时会创建独立副本。[详细操作与模组格式](docs/CONTENT.md)

预览下方的「导出卡面」可以把当前草稿保存为 1000 × 1400 的 PNG。制作美术素材时，打开[卡框与插画模板](docs/CONTENT.md#导出卡框和插画)，可复制当前阵营的绘图提示词，或分别保存 5:7 空白卡框与 4:3 插画。

![模组概览中的自建主国、专属盟国和卡牌入口](docs/images/mod-overview.png)

## 练一手，再试另一种打法

在 **战术训练** 里，每一关都要求在本回合击毁敌方总部。点上方灯泡可以看提示，点「重试」恢复原始局面。训练固定使用内置卡包，即使正在制作自己的卡牌，也能随时返回练习。

想核对山地效果，直接进入第 18 关 **山口驰援**。先打出崖顶空投，再查看山地榴弹炮。它会在 4 名己方山地的支援下从 3/4 升到 7/8。[查看实战截图和新关卡规则](docs/RULES.md#用训练关验证效果)。

![战术训练关卡及可用指挥点](docs/images/training.png)

从结算页或回放打开 **战况图**。曲线表示双方的总部防御，底部色带记录前线归属。点按、拖动图表或点击「上次变化」可以定位总部防御和前线归属发生变化的步骤。统计只累计到所选步骤。

![战况图和回放定位](docs/images/report.png)

想试试最后一回合有没有更好的打法时，选「回合起点」并跳到那一步，然后点击 **接手此步**。你接手当时轮到行动的一方，另一方交给电脑。可以从菜单或结算页反复重试，退出后回到原来的回放位置。推演不计入战绩，也不会覆盖存档。

[跟着示例创建一张牌](docs/CONTENT.md) · [卡包源码](content) · [引擎、同步与握手](ARCHITECTURE.md)

## 从源码运行

使用 Flutter 稳定版，要求 Flutter 3.50 及以上和 Dart 3.14 及以上的 3.x 版本。本次验证使用 Flutter 3.50.4、Dart 3.14.4。项目已包含默认卡包、字体、着色器和应用图标，首次启动无需生成资源。

```sh
flutter pub get
flutter run -d linux
# 或在已安装 Chrome 的设备上运行
flutter run -d chrome
```

Linux 构建需要 Clang、CMake、Ninja、pkg-config、GTK 3 开发包和标准 C++ 开发库。运行时需要图形会话、GTK 3 和 OpenGL ES 2 支持。文件对话框使用 XDG Desktop Portal，需安装桌面环境对应的后端。

### 发布构建

```sh
flutter build linux --release
./build/linux/x64/release/bundle/lscards

flutter build web --wasm --release --no-web-resources-cdn
python3 -m http.server 8080 --bind 127.0.0.1 --directory build/web
```

Linux 分发时请保留整个 `bundle` 目录及可执行权限。Web 分发时将 `build/web` 作为站点根目录，在浏览器访问 [本地站点](http://127.0.0.1:8080/)。支持 WasmGC 的浏览器优先使用 WebAssembly，旧浏览器可回退至 JavaScript。两种渲染器随站点一同分发。手动部署到子目录时，请使用相应的 `--base-href`。本仓库的 Pages 工作流在构建后改用相对路径，同一份文件能从项目目录和自定义域名根目录加载。

主分支的应用、Worker 或工作流变更会触发 [Publish test builds](https://github.com/wd-fz/LSCards/actions/workflows/publish.yml)，也可以手动运行。仅在兼容性验证和公网实测通过后发布客户端。最后一条提交信息中包含 `[skip apk]` 时保留原 Android 包。部署需要配置两项 [Repository Secrets](docs/DEPLOYMENT.md#首次配置)。

### 存档与备份

本地人机和热座每步操作后自动存档。联机只在本机保存独立的重连信息与已完成的战绩。公网房间空闲约两小时过期，局域网房主退出应用时该房间关闭。每个模组有独立的卡组、对局和战报。选「恢复内置」只切换当前内容。再次启用原模组可继续游戏。修改卡牌数值、效果或阵营组成会改变规则，建议先完成对局，或在模组列表用「创建副本」继续设计。

**网页版换了域名。** 当前入口是 [cards.wd-fz.org](https://cards.wd-fz.org/)。浏览器按域名和协议分别保存数据。若旧站的游戏标签页仍然开着，先在旧标签页导出模组、卡组码和回放码，再到新站导入。旧站战绩、训练进度和进行中的对局不会自动迁移。

在同一浏览器、同一站点下，网页版会识别旧版工坊保存的内容。旧版专属盟国的精英调整为特殊。旧卡组若带有盟国精英牌，原选牌会保留。打开「卡组构筑」，找到[标红的违规牌](docs/images/ally-repair.png)，按减号移除，补齐并保存后就能开新局。1.1.x、1.2.0、1.3.x 与 1.4 系列的内置包旧战报可回放。1.4.1 中未完成的对局升级后可[在原站点续玩](docs/VALIDATION.md#网页升级与模组联机)。

**换设备或卸载前**，请把每个模组分别导出为 `.kpack`，在构筑器复制卡组码，在战斗记录中复制需要的回放码，保存到应用外。测试包使用临时签名。若无法覆盖安装，确认备份可用后再卸载旧版。模组文件不含个人卡组、对局存档、战绩和训练进度。

## 开发与验证

[联机验证与部署](docs/DEPLOYMENT.md#本地复现) · [分阶段提交和测试记录](docs/VALIDATION.md#最初七个里程碑) · [网页版与 Android 验证](docs/VALIDATION.md#150-好友联机)

```sh
dart test
flutter test
flutter analyze
flutter test integration_test/workshop_test.dart -d linux
flutter test integration_test/friends_test.dart -d linux
dart run tool/test_audio.dart
flutter test --platform chrome test/widgets/aim_guide_test.dart test/widgets/hand_test.dart test/widgets/image_input_test.dart test/widgets/workshop_files_test.dart
```

`dart test` 通过 [dart_test.yaml](dart_test.yaml) 单独运行纯 Dart 测试。Flutter 测试覆盖内核与界面，Linux 集成测试使用真实渲染和文件存储，仅用测试适配器代替系统文件对话框。音效测试使用独立的 ALSA 虚拟输出，检查切换牌桌时的资源释放、静音与重新播放，以及设备停止后能否通过下一次操作唤醒。测试还会报告虚拟设备收到的 PCM 字节数和峰值，不会改变系统音频设置。需要在无显示器的 Linux 环境下运行时，可在命令前加 `xvfb-run -a -s "-screen 0 1600x960x24"`。

```sh
# 离线模拟 20 场，并逐步校验生成的 JSON 对局
dart run tool/simulate.dart build/duels 20
dart run tool/verify.dart assets/harbor.kpack build/duels/*.json

# 复核连续抑制的演示局和历史回放样本
dart run tool/verify.dart assets/harbor.kpack docs/replays/*.txt

# 用固定种子随机征召，按步检查公开预览、阵地、数值与回放
dart run tool/check_drafts.dart 1000

# 10 副预组按相同种子互换先后手，36 轮共 3,240 局
dart run tool/balance.dart 36 officer --audit

# 将 UI 测试的截图写入 build/review
flutter test --dart-define=CAPTURE=true test/widgets
```

## 许可与素材

代码使用 [GNU AGPL v3](LICENSE)。本项目为独立创作，阵营、卡牌、规则组合和界面均为本项目设计。场景与卡图由生成式工具为项目创作，音效包含为本项目制作、经剪辑混音的 [Sound 原创采样](content/sfx/) 与 [Dart 合成提示音](tool/sound_bank.dart)。字体使用 [Noto CJK 子集](assets/fonts/OFL-Noto.txt) 和 [Barlow Condensed](assets/fonts/OFL-Barlow.txt)，各自遵循 SIL Open Font License。
