# 岬湾战线 · LSCards

一款可在本地游玩的原创战术卡牌游戏。指挥海岬卫队或岩岭军团，在三排战场上争夺前线。可以与电脑交手、和朋友共用一台设备，也可以自己设计卡牌，直接带进沙盒试打。

![岬湾战线的指挥部与黄昏海岸](docs/images/home.png)

## 第一局

选择 **开始对战 → 人机演习 → 进入战场**，两套初始卡组已配好。选中想更换的起手牌后确认，或直接保留。初次游玩可以先选「新兵」，也可以从右上角的「战术训练」开始。

- 从手牌拖一张步兵或坦克到己方支援线，或者依次点选牌和空位。卡面左上方是部署费用，右上方是每次行动的费用。每回合补满指挥点，上限逐步升至 12。
- 将地面单位推入共享前线。对方占领时，先清除前线敌军。坦克可在推进后继续攻击。火炮和轰炸机可以跨排打击。拖向目标或依次点选双方即可攻击，将敌方总部防御降至 0 获胜。
- 选中可攻击的单位，目标中间会标出本次直接交火预计损失的防御值。红色是敌方，蓝色是己方。问号表示反制或技能可能改变结果。
- 长按或右键查看详情，打开「作战手册」了解各兵种、守护、烟幕、重甲和伏击。战场菜单可跳过动画、切换音效、保存并离开。
- 热座换人时会隐藏整张牌桌，接手者点击「我已接手」才会看到自己的手牌。没有外部对战服务器。

![实战牌桌、双方支援线、共享前线与手牌](docs/images/battle.png)

## 可以做什么

| 入口 | 玩法 |
| --- | --- |
| 开始对战 | 三档陪练 AI、双人热座、起手换牌、后手预备补给、反制、连击、溢出弃牌与疲劳 |
| 战术训练 | 从开始对战或作战手册进入。在 8 个独立局面中练习闪击、射程、压制、反制和连击，记录最佳步数 |
| 卡组构筑 | 30 张基础卡牌中有 26 张可编入卡组。构筑 24 张，每种最多 3 张，最多带一个盟友阵营的 6 张。可以搜索、自动补齐、逐轮征召或导入卡组码 |
| 制卡工坊 | 编辑属性与条件树、拖动效果排序、自动生成说明、导入图片、调整构图与滤镜、实时体检。沙盒以 99 指挥点开场，退出保留草稿 |
| 战斗记录 | 本机战绩和最近 10 局。可逐步回放、自动播放、切换视角、接手推演、复制或导入回放码。分享回放会透露双方整局行动及卡组 |

## 练一手，再试另一种打法

在 **战术训练** 里，每一关都要求在本回合击毁敌方总部。点上方灯泡可以看提示，点「重试」恢复原始局面。训练固定使用内置卡包，即使正在制作自己的卡牌，也能随时返回练习。

![八个战术训练关卡及可用指挥点](docs/images/training.png)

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

flutter build web --release --no-web-resources-cdn
python3 -m http.server 8080 --bind 127.0.0.1 --directory build/web
```

Linux 分发时请保留整个 `bundle` 目录及可执行权限。Web 分发时将 `build/web` 作为站点根目录，在浏览器访问 [本地站点](http://127.0.0.1:8080/)。上面的构建方式将 CanvasKit 一起打包，可在没有外网的本地 HTTP 服务上运行。部署在子目录时请为构建命令指定对应的 `--base-href`。

### 存档与备份

正式对局每步操作后自动存档。活动卡包在桌面端写入应用支持目录的 `active.kpack`，Web 端写入当前站点的 IndexedDB。卡组、设置和对局使用本地偏好存储。切换浏览器、站点、端口或设备不会自动同步。清除站点数据或替换卡包前，先导出需要保留的卡包、卡组码和回放码。

## 开发与验证

```sh
dart test
flutter test
flutter analyze
flutter test integration_test/workshop_test.dart -d linux
ALSA_CONFIG_PATH="$PWD/test/support/alsa-null.conf" flutter test integration_test/audio_test.dart -d linux
flutter test --platform chrome test/widgets/image_input_test.dart
```

`dart test` 通过 [dart_test.yaml](dart_test.yaml) 单独运行纯 Dart 测试。Flutter 测试覆盖内核与界面，Linux 集成测试使用真实渲染和文件存储，仅用测试适配器代替系统文件对话框。音效测试通过进程内指定的 ALSA 虚拟输出，检查重试切换牌桌时的资源释放和播放句柄，不会改变系统音频设置。需要在无显示器的 Linux 环境下运行时，可在命令前加 `xvfb-run -a -s "-screen 0 1600x960x24"`。

```sh
# 离线模拟 20 场，并逐步校验生成的 JSON 对局
dart run tool/simulate.dart build/duels 20
dart run tool/verify.dart assets/harbor.kpack build/duels/*.json

# 用固定种子随机征召，按步检查公开预览、阵地、数值与回放
dart run tool/check_drafts.dart 1000

# 将 UI 测试的截图写入 build/review
flutter test --dart-define=CAPTURE=true test/widgets
```

## 许可与素材

代码使用 [GNU AGPL v3](LICENSE)。本项目为独立创作，阵营、卡牌、规则组合和界面均为本项目设计。场景与卡图由生成式工具为项目创作，音效由 [Dart 脚本](tool/sound_bank.dart) 合成。字体使用 [Noto CJK 子集](assets/fonts/OFL-Noto.txt) 和 [Barlow Condensed](assets/fonts/OFL-Barlow.txt)，各自遵循 SIL Open Font License。
