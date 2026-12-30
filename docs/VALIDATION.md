# LSCards 验证记录

[作战手册](RULES.md) · [构建与测试命令](../README.md#开发与验证) · [最初七个里程碑](#最初七个里程碑) · [1.4.0 的发布与验证](https://github.com/wd-fz/LSCards/blob/17327c924e7af02f72e02d1f5effba7a5dc64f33b40b1d7994542c6e5c980fb4/docs/VALIDATION.md) · [1.3.1 的发布与验证](https://github.com/wd-fz/LSCards/blob/67e43f2aa727b51786217140c0fa7bee09be54650f62d075bebb7944c619ed61/docs/VALIDATION.md)

## 中国与日本 1.1.0 · 日本篇

[合包 PR #5](https://github.com/wd-fz/LSCards-Mods/pull/5) · [签名与发布](https://github.com/wd-fz/LSCards-Mods/actions/runs/52694695518) · [对局数据与复测命令](https://github.com/wd-fz/LSCards-Mods/blob/main/docs/JAPAN_BALANCE.md) · [存档切换](OFFICIAL_MODS.md)

官方目录修订 5 保留合包 1.0.0、1.0.1，推荐 1.1.0。新包 6,026,106 字节，SHA-256 为 `58dbd4818cb69d0785ce63954beefe30be0ee922b5e88de3eeef498dfe6c26da`。主域名与备用域名上的目录、三个安装包和五张截图均已核对。以下客户端验收使用 [LSCards 1.18.3](https://github.com/wd-fz/LSCards/releases/tag/v1.18.3)，没有随模组重新打包游戏。

| 环境 | 验证结果 |
| --- | --- |
| 真实引擎 | 中日各 130 张可组牌。日本四套预组对中国三套预组交换先后手，在军官、老兵两种难度下胜 10,612 / 19,200 局。使用 1.18.3 复测，逐组结果与 1.18.2 一致。 |
| [Android 14](https://github.com/wd-fz/LSCards/actions/runs/52695056759) 与 [Android 15](https://github.com/wd-fz/LSCards/actions/runs/52695049251) 模拟器 | 用正式签名 arm64-v8a APK 从官方仓库安装，断网重启，再联网与正式网页对战、重连和再来一局。Android 15 还验证了切回 1.0.1 再启用 1.1.0。 |
| [Windows、macOS、Linux](https://github.com/wd-fz/LSCards/actions/runs/52695053048) | 安装三个版本、创建可编辑副本，核对中日牌数和七套预组，回退后从磁盘重新加载各版本及副本。 |
| 网页 Wasm 与 JavaScript | 分别在同一浏览器配置中从 1.0.1 更新至 1.1.0。断网切换、刷新后，旧版仍有「东京巡防」、604 张牌和 31 关，新版仍有「破阵炮群」、696 张牌和 28 关。这里的总牌数包含总部与衍生牌。 |
| 公网跨渲染器 | 1.1.0 与 1.0.0 进入同一房间时提示「卡包规则不同」。切回 1.1.0 后双方从原卡组打出新版日本单位，重连和结算时状态一致。另测 1.0.1 与 1.0.0，两个旧版可直接同局。 |

## 1.18.2 模组按需安装

[本体 PR #16](https://github.com/wd-fz/LSCards/pull/16) · [签名目录修订 4](https://github.com/wd-fz/LSCards-Mods/pull/3) · [下架检查](https://github.com/wd-fz/LSCards-Mods/actions/runs/52566343908) · [安装和存档说明](OFFICIAL_MODS.md)

当时官方仓库只提供 DeepShawn 的「中国与日本」。推荐版 1.0.1 为 3,940,970 字节，原版 1.0.0 为 5,967,857 字节。两个版本与本体组合后均有 604 张牌和 31 关训练，使用相同的 `web-deepshawn` 存档和 `networkRulesHash`。停用后恢复 407 张牌和 28 关训练。

[合并前检查](https://github.com/wd-fz/LSCards/actions/runs/52566423423) 通过 423 项核心测试、289 项界面与存储测试以及离线局域网、房间服务和浏览器回归。历史包只在测试中按固定提交和 SHA-256 校验后提取。本体当前版本唯一的 `.kpack` 为 `assets/harbor.kpack`。新用户启动时只加载基础包，下载并启用合包后才使用扩展牌库。

[桌面验收](https://github.com/wd-fz/LSCards/actions/runs/52568087471) 在 Windows、macOS 和 Linux 从正式站下载安装 1.0.0，更新到 1.0.1，创建个人副本，回退至旧版，重新打开本地安装。三个系统均通过工坊编辑、沙盒、导出和导入测试。

[独立模组站](https://cards-mods.wd-fz.org/) 及 Pages 备用域名的签名目录、两份合包和三张截图均通过核对。两站的新部署均不含已下架的 10 个版本文件。此前部分文件采用一年期不可变缓存，已缓存的旧直链仍可能暂时有效。新目录和客户端不再列出这些下载，已有安装可以在「已安装」中继续使用。

### 从旧网页恢复

分别用 1.17.2 和 1.17.3 创建卡组、训练成绩、一份已结算的对局和一份未完成的对局。保持浏览器和站点地址不变，将页面替换成 1.18.2。启动时没有自动请求目录或模组文件。从工坊进入官方仓库，安装并启用 1.0.0，断网重开。Wasm 和 JavaScript 的四组测试都读回相同的本地数据并成功续局。1.17.3 下载的单国副本也保留了原安装记录。复现命令见[部署与验证](DEPLOYMENT.md)。

用 1.18.1 正式网页和隔离浏览器配置，先从历史签名目录安装「夜航信标」，再启用原网页合包，导入「东京巡防」并存下一场对局。正式站更新至 1.18.2 后，使用同一配置重新进入。两份安装记录和六条存档值逐项相同，没有自动下载合包。默认目录只有「中国与日本」。在「已安装」仍能找到「夜航信标」及下架提示。安装 1.0.1 后仍使用 1.0.0，手动启用新版后存档未变。浏览器离线缓存只有当前构建与基础包，断网刷新后可直接续局。

### 线上构建

[正式网页回归](https://github.com/wd-fz/LSCards/actions/runs/52569770759/job/162672021203) 中，Wasm 和 JavaScript 客户端分别与独立原生客户端完成公网对战、重连、更换卡组、再战和战绩隔离检查。另用全新浏览器配置从正式目录安装并启用推荐合包，两个渲染器均通过断网冷启动。

[发布流水线](https://github.com/wd-fz/LSCards/actions/runs/52569770759) 通过房间服务验证，跳过未改动的 Worker 部署。逐一校验 [GitHub Pages](https://cards.wd-fz.org/) 离线清单中的 54 个资源，全部与构建产物一致。游戏站原有的 `mods/china.kpack`、`mods/japan.kpack` 和 `assets/mods/deepshawn.kpack` 均返回 404。较 1.18.1 少部署 11,934,203 字节的可选模组文件。

[正式版 v1.18.2](https://github.com/wd-fz/LSCards/releases/tag/v1.18.2) 对应构建 34。重新下载的 APK 为 41,117,637 字节，与签名构建产物逐字节相同，SHA-256 为 `f0fdcd967f2650a9323b275d2450066dd94732487ebf39fcca2d391a17ca6357`。包名为 `org.wd_fz.lscards`，签名证书与 1.17.0 正式版一致。5 个原生库均为 arm64-v8a。网页和 APK 中的基础包均与源码文件相同。

[Android 14](https://github.com/wd-fz/LSCards/actions/runs/52574233654) 和 [Android 15](https://github.com/wd-fz/LSCards/actions/runs/52574221315) 模拟器从正式发布页安装 APK，确认原生桥使用 arm64-v8a。两端均从官方仓库安装合包，在飞行模式下关闭 Wi-Fi 和移动数据，确认无默认网络。强制停止后冷启动仍能进入 31 关训练。恢复网络后与下载了相同合包的正式 JavaScript 网页对战并重连。Android 15 还验证了从历史版本安装、手动更新、回退和重新启用最新版。

### 合包跨版本联机

用 [official_versions.py](../test/browser/official_versions.py) 连接正式网页、模组站和公网房间。两端都从工坊安装 1.0.1 并导入「东京巡防」，再将 JavaScript 端回退到 1.0.0。它仍能选择原卡组。Wasm 端打出「竹林斥候」，JavaScript 端打出「海岸步兵」。两端文件摘要不同，7 次操作的状态哈希逐一一致。JavaScript 端重载页面后重连，双方正常结算。

## 1.18.0 官方模组仓库

[游戏内使用说明](OFFICIAL_MODS.md) · [独立仓库](https://github.com/wd-fz/LSCards-Mods) · [生产目录](https://cards-mods.wd-fz.org/catalog.json) · [复测命令](DEPLOYMENT.md#本地复现)

[正式版 v1.18.0](https://github.com/wd-fz/LSCards/releases/tag/v1.18.0) 对应构建 32。[发布工作流](https://github.com/wd-fz/LSCards/actions/runs/52507031970) 通过 417 项核心测试、6 项 Worker 测试、断网局域网、完整界面测试及双渲染器联机验证。对正式站 54 份离线资源分别核对 SHA-256。下载的正式 APK 只含 arm64-v8a，签名证书与 1.17.0 相同，内置包与仓库文件逐字节相同。

[正式版 v1.18.1](https://github.com/wd-fz/LSCards/releases/tag/v1.18.1) 对应[构建 33](https://github.com/wd-fz/LSCards/actions/runs/52511024721)。APK 的 SHA-256 为 `357fb6d9bca55d0eb3a803f164e31fa14288be1b57d1057a46c62953d6f1b314`，与发布的校验文件一致。发布工作流通过 422 项核心测试、6 项 Worker 测试和完整界面测试。复核了包名、版本、签名、5 份 arm64-v8a 原生库和内置卡包。正式网页核对了 54 份离线清单资源的 SHA-256 和 3 份旧版模组文件。两次发布都没有更改或重新部署联机 Worker。

### 独立更新实测

[模组仓库 PR #1](https://github.com/wd-fz/LSCards-Mods/pull/1) 在本体发布后单独增加两份 1.0.2 玩法包和一张实机截图。[发布验证](https://github.com/wd-fz/LSCards-Mods/actions/runs/52512889414) 覆盖 5 个模组、12 份包和 6 张截图，在两个 Pages 域名分别复核 19 个文件。从提交 [087c41c](https://github.com/wd-fz/LSCards-Mods/commit/087c41c03cf233704a8bb15fe809b0c69e3178c6002036be61b5dd33fc5e6a8b) 重新检出模组仓库，使用 1.18.1 客户端复验目录和包。15 项仓库测试通过，生成的静态站点与使用 1.18.0 验证器的站点逐字节一致。

[模组仓库 PR #2](https://github.com/wd-fz/LSCards-Mods/pull/2) 将正式签名移到 GitHub 的 `production` 环境。[PR 校验](https://github.com/wd-fz/LSCards-Mods/actions/runs/52556963735) 未运行签名或部署任务。[修订 3 发布](https://github.com/wd-fz/LSCards-Mods/actions/runs/52557261914) 通过 21 项测试、合并来源检查、Ed25519 签名、独立客户端复核和 Pages 部署。两个域名各验证 19 个文件，模组元数据与修订 2 一致。使用 1.18.0 和 1.18.1 的目录读取代码实测，两版均接受修订 2 升级到 3，拒绝未签名目录、冒用修订 2 的签名及目录回滚。12 个模组版本的存档位置均未变化。

目录修订 1 的 10 份历史版本和 5 张截图均保留原字节。在 Chromium 中检查 1280×800、390×844 和 320×568 的页面布局与截图，并分别下载「信号群岛」三个版本，核对大小和 SHA-256。

正式网页 1.18.0 从目录修订 1 安装「信号群岛」1.0.1，导入「灯塔接力」并保存未结束的对局。关闭浏览器，等到修订 2 发布后，用原浏览器配置访问同一版本网页。安装 1.0.2 后仍选中 1.0.1。手动启用新版、断网重开、回退、再启用新版，卡组和对局的 5 条本地数据始终相同，最终成功返回战场。

用原浏览器配置升级到正式网页 1.18.1，确认离线缓存只保留新构建、目录修订为 2、两个模组版本仍在、5 条存档逐项相同。打开「官方仓库」确认已验签和缓存就绪，切断网络、重新加载并从主页继续对战，恢复到原战场。

### 安装与离线

- [目录与包校验](../test/core/official_catalog_test.dart)以已签发的目录修订 1 为样本，验证签名、来源、版本、体积、SHA-256、本体素材引用及组合规则。修改签名或内容、替换地址、截断包、引入不兼容引擎都应被拒绝。缓存目录也需重新验签。
- [本机存储](../test/widgets/official_storage_test.dart)使用临时应用目录模拟关闭重开，验证两个写入者对同一索引的竞争、写满后恢复、损坏文件、独立编辑副本和进行中对局。切换版本前后检查原卡组码、当前回合与联机规则哈希。卸载不删除存档。
- [商店界面](../test/widgets/official_shop_test.dart)覆盖 1280×800、800×600、390×844、320×568 和 844×390，验证搜索、分类、详情、下载、更新、启用、切换、复制与卸载。另检查无目录缓存时的已安装列表和校验出错提示。
- [真实浏览器](../test/browser/official_store.py)在 Wasm 和 JavaScript 中使用独立 Chromium 会话。分别篡改目录和更新包，检查当前版本、文件和索引均保持原样。随后安装有效更新，切断网络，重新加载页面，回退到 1.0.0，复制并卸载 1.0.1。加 `--published` 时连接正式域名获取最新可用版本。

在 1.18.1 客户端上复测商店、旧版下载和存储的 26 个用例，全部通过。补入 800×600 窗口并合并原工坊编辑回归后，以下 30 个用例全部通过，包括手动导入精简包、拒绝损坏的本体素材引用和创建个人副本。

```sh
flutter test --no-pub test/widgets/workshop_test.dart test/widgets/official_shop_test.dart \
  test/widgets/official_storage_test.dart test/widgets/mod_download_test.dart \
  test/widgets/external_mod_test.dart
```

### 桌面原生应用

[桌面验收工作流](https://github.com/wd-fz/LSCards/actions/runs/52525718791)分别构建并启动三个原生应用。每个平台都运行了商店和编辑器两项集成测试。以下链接可查看对应系统的构建与测试日志。

| 系统 | 官方仓库 | 原工坊编辑和导入导出 |
| --- | --- | --- |
| [Linux](https://github.com/wd-fz/LSCards/actions/runs/52525718791/job/162506215870) | 通过 | 通过 |
| [Windows](https://github.com/wd-fz/LSCards/actions/runs/52525718791/job/162506215739) | 通过 | 通过 |
| [macOS](https://github.com/wd-fz/LSCards/actions/runs/52525718791/job/162506216038) | 通过 | 通过 |

[原生商店集成测试](../integration_test/official_live_test.dart)使用正式模组站。先检查验签状态，再使用分类和搜索定位「信号群岛」。安装并启用 1.0.1，安装 1.0.2 并确认仍使用旧版，再手动启用新版。创建个人副本后切回 1.0.1。用空的配置存储和全新的 `PackRepository` 重新打开临时应用目录，不传入下载器或目录缓存。验证恢复的活动版本、两份历史文件、个人副本和组合规则摘要。

[原有工坊测试](../integration_test/workshop_test.dart)制卡并切换费用，核对诊断信息，拖动排序，进入沙盒试牌，然后导出、导入并重新打开个人副本。两项测试首次运行时先创建系统缓存目录，再创建独立临时目录。在 macOS 默认的 800×600 窗口中，商店只会按需加载部分列表行，编辑器的诊断信息位于单独的预览页。测试先筛选目标模组，再点击相应条目。编辑卡牌时分别切到预览页核对零费用警告的出现和消失。

### 从 1.17.2 和 1.17.3 原位升级

[同源迁移测试](../test/browser/official_upgrade.py)在旧网页开启「中国与日本」，复制中国预组，完成一局人机对战，再留下一局续局，并用 4 步通过「港口扩建」。在 1.17.3 还会下载独立中国模组，核对个人副本的原始摘要。只替换该 HTTPS 站点的文件，保留同一浏览器的 IndexedDB 和 localStorage。

以下 8 种组合均已跑通。测试使用独立浏览器数据，每次升级前后保持同一 HTTPS 来源。1.18.1 使用从正式站取得并核对过发布清单的静态文件。

| 原版本 | 升级至 1.18.0 | 升级至 1.18.1 |
| --- | --- | --- |
| 1.17.2 | Wasm、JavaScript | Wasm、JavaScript |
| 1.17.3 | Wasm、JavaScript | Wasm、JavaScript |

确认旧开关登记为 `deepshawn@1.0.0`。逐项核对升级前后的卡组、对局和训练存档。断网重开后检查 31 关中已有 1 关完成、战斗记录仍有中国对海岬卫队的一局，并实际回到比赛。另在独立的浏览器会话中下载安装压缩后的中日合包，检查 604 张牌、31 个训练场景，并进入「刀锋开路」。

### 正式 APK 与网页

在全新 Google APIs 模拟器上安装正式 ARM64 APK，使用模拟触控和公开 HTTPS/WSS 域名。下表链接均指向实际运行记录。

| 正式版 | Android 14 | Android 15 |
| --- | --- | --- |
| 1.18.0（32） | [通过](https://github.com/wd-fz/LSCards/actions/runs/52512312507) | [通过](https://github.com/wd-fz/LSCards/actions/runs/52512304160) |
| 1.18.1（33） | [通过](https://github.com/wd-fz/LSCards/actions/runs/52516840972) | [通过](https://github.com/wd-fz/LSCards/actions/runs/52516828596) |

- 从已验签的目录启用「信号群岛」，关闭移动数据和 Wi-Fi，开启飞行模式，确认系统没有默认网络，再结束进程并重新启动游戏。从主页进入战术训练，确认模组和 28 个训练场景仍然可用。
- 恢复网络，与从正式站下载同包的 JavaScript 客户端进入同一房间，换牌、结束两个回合、重连、对比状态摘要并结算。原有的换卡组再战、战绩隔离、脚本与积木编辑测试也同时执行。
- Android 15 额外安装历史版，手动更新至 1.0.2、切回旧版，再启用 1.0.2，随后执行断网与联机检查。

### 体积与跨端联机

首批五份 1.0.0 的总大小为 15,038,355 字节，1.0.1 共 7,890,464 字节，减小 47.53%。将两个玩法包更新至 1.0.2 后，五份推荐版本共 7,887,667 字节，比原包减小 47.55%。分别组合十二份包，每个模组的各版本具有相同的 `networkRulesHash`。两份玩法包升级前后，组合后的全部音效路径及内容相同。10 份历史回放共 874 步操作均能复现。验证时从各自的实际组合牌库取得摘要。联机回归见[双网页端](../test/browser/custom_room.py)和[正式 Android 包](../test/browser/android_release.py)。

在正式网页 1.18.1 以 Wasm 安装「夜航信标」1.0.2，以 JavaScript 安装 1.0.1。两份文件的 SHA-256 不同，两端分别导入「夜航编队」后可进入同一公网房间。双方都打出「布标员」，刷新、重连并结算，7 次操作的状态摘要逐一相同。

[回退后联机测试](../test/browser/official_versions.py)用本地 workerd 和签名样本运行。两个玩家都安装「夜航信标」1.0.1 并导入预组，随后客机回退至 1.0.0。无需重新导入卡组，两人都能打出「夜间接应」。核对了 6 次操作的状态摘要、客机刷新重连和双方结算结果。

在正式站复跑同一项测试。双方都安装 1.0.2 并导入预组，客机切回 1.0.1 后再次从主页进入联机。双方仍可使用原卡组，都打出了「布标员」。6 次操作的状态摘要相同，客机重连后成功结算。

## 1.17.0 积木编程与网页战斗

[正式版](https://github.com/wd-fz/LSCards/releases/tag/v1.17.0)对应[构建 28](https://github.com/wd-fz/LSCards/commit/5ac1ccccca11b5a968c7fb651522517a534afd3d1f8caa7e3995a49569bb26e8)。[发布工作流](https://github.com/wd-fz/LSCards/actions/runs/52437040704)使用 Flutter 3.50.4。可从[积木教程](BLOCKS.md)和[验证命令](DEPLOYMENT.md#发布后验收)开始复测。

### 搭建、保存与兼容

- [核心与界面](https://github.com/wd-fz/LSCards/actions/runs/52437040704/job/162210589057)通过静态分析、403 项 Dart 测试、254 项 Flutter 界面测试和 6 项 Worker 测试。9 份历史回放的 861 步均可复现。两台无公网路由的客户端通过自动发现或手动地址连入局域网对局，完成断线重连与认输，结束哈希一致。
- [语法往返](../test/core/blocks_test.dart)和[积木库](../test/core/block_catalog_test.dart)覆盖 32 种事件、49 个内建函数、可选参数、手选目标、作用域、信号、共享词条和查询限制。13 种二元运算的 169 种组合都检查了左右嵌套。另用固定种子生成 750 个程序，共 43,093 个节点，程序转成积木再生成源码后，表达式结构保持不变，全部通过编译，重复生成的文本与第一次一致。
- [积木操作](../test/widgets/blocks_test.dart)覆盖触屏、鼠标和键盘，包括移动分支、交换参数、函数改名和参数重排、错误与轨迹定位、撤销重做、长程序和小屏键盘。语法未完成时切换不会覆盖已有代码。
- [浏览器构建](https://github.com/wd-fz/LSCards/actions/runs/52437040704/job/162210588976)通过 14 项 Chrome 测试。[桌面和手机宽度](../test/browser/blocks.py)均操作了真实界面。先将加法拖到伤害 4 上，撤销至 4 后试算，再切到 390 像素宽度添加抽牌。保存、重开和导出后，模组中的部署脚本依次包含 `damage(enemyHQ, 4)` 和 `draw(me, 1)`。原有[代码编辑](../test/browser/scripts.py)和[分步规则](../test/browser/rules.py)也能试算和导出。

### 操作与特效

[连续出牌测试](../test/browser/initiative.py)在两种网页客户端上记录指针按下时亮牌是否仍可见。「港口扩建」指令展示时直接打出下一张，指挥点从 3/3 到 5/3 再到 3/4。「铁壁缺口」确认反制激活期间没有公开提示，触发亮牌时直接拖出下一张指令。另测了[手牌与战场转换、进入前线后立即攻击](../test/browser/conversion.py)、[补给和反制到期](../test/browser/supply.py)、[指挥点槽损毁](../test/browser/interdiction.py)与[群体效果](../test/browser/rally.py)。补测时发现旧脚本按原手牌编号点选转换目标，现按界面列出的可选项核对两张牌，再取消、重选并继续打完训练。

[战斗测试](../test/widgets/combat_fx_test.dart)让绘制准备一直处于未完成状态，验证下一次拖动和人机交还操作权不受阻塞。连续攻击击毁总部时，最后一击替换旧的演出，完成后才显示结果或回房。手动跳过、快速、即时与减少动态设置均保留。[烧毁像素测试](../test/core/dissolve_pixels_test.dart)核对原着色器公式、半透明插画、跳帧和倒放。禁用独立画布时，两种网页客户端仍会播放原有 Flutter 动画和音效。在首次烧毁过程中注入绘制错误后，两端都能继续到结算。第二局独立画布分别绘制 69、64 次，未遗留遮罩。

### 正式站末击实测

同一台云端主机，Chromium 156 无头模式、SwiftShader 软件渲染、1280 × 800、像素比 1。发布前后分别在[正式站](https://cards.wd-fz.org/)为每种客户端创建新会话。每个会话进入「越过哨线」，用岬角岸炮击毁赤石要塞，返回列表后重打两次。各列的三个数均按实测顺序排列。[测量脚本](../test/browser/battle_audio.py)从无障碍标签「最后一击」计到「训练完成」，逐帧统计浏览器回调，另记录独立战场画布提交和真实松手时间。所有对局都由 Web Audio 工作线程测到非零声音输出。

| 版本 | 客户端 | 到结算（毫秒） | 帧回调数 | 最长回调间隔（毫秒） | 战场绘制次数 | 松手到首次绘制（毫秒） |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| 1.16.0 | Wasm | 2354、1969、1690 | 4、5、5 | 1027、649、415 | 无独立画布 | 无独立画布 |
| 1.16.0 | JavaScript | 2597、2437、1936 | 4、6、6 | 1482、612、424 | 无独立画布 | 无独立画布 |
| 1.17.0 | Wasm | 1808、1461、1356 | 71、72、62 | 533、167、112 | 71、72、62 | 151、127、57 |
| 1.17.0 | JavaScript | 1660、1533、1640 | 71、63、71 | 190、149、176 | 71、63、71 | 191、197、154 |

三局最长回调间隔的中位数，Wasm 从 649 毫秒降至 167 毫秒，JavaScript 从 612 毫秒降至 176 毫秒。回调数与画布提交数都按整段统计，不能直接当作屏幕 FPS。首次加载仍可能卡顿。新版两端第一局画布提交间隔最长分别为 562 和 699 毫秒，包含「最后一击」标签出现前的时间。

同机以像素比 2 运行本地发布构建，Wasm 两局绘制 37、45 次，JavaScript 两局绘制 43、30 次，最长一次提交间隔为 1184 毫秒。GitHub 构建机上像素比 1 的一次独立测试分别绘制 75、74 次，松手到首帧为 56、82 毫秒。不同负载和像素密度下结果差异明显。

### 公网与 Android

[公网 Worker](https://github.com/wd-fz/LSCards/actions/runs/52437040704/job/162216635763)通过 7 项测试。[上线检查](https://github.com/wd-fz/LSCards/actions/runs/52437040704/job/162218131057)中，Wasm 和 JavaScript 客户端各自与独立的原生客户端完成 WSS 对战、断线恢复、换卡组、再战与战绩隔离。正式站从 HTTP 重定向到 HTTPS，卡包、编辑器字体和瞄准线脚本与仓库一致。两种渲染器从 407 张内置牌导入扩展到 604 张，再切回内置的 407 张，训练关数也从 31 恢复到 28。

[脚本对战](../test/browser/custom_room.py)中，Wasm 创建房间，JavaScript 加入。不同模组无法入座。两端使用「信号群岛」后完成起手换牌、刷新重连和脚本击毁总部，状态哈希一致，回房后检查独立战绩。正式站从「最后一击」到胜负提示分别用时 3099 和 3755 毫秒。GitHub 构建机的同项结果为 1668 和 1509 毫秒。

[正式签名包](https://github.com/wd-fz/LSCards/releases/download/v1.17.0/LSCards-arm64-v8a.apk)为 `org.wd_fz.lscards`，仅含 `arm64-v8a`，大小 40,789,957 字节。[Android 构建](https://github.com/wd-fz/LSCards/actions/runs/52437040704/job/162210589155)通过 23 项测试。另下载正式附件核实 v2 和 v3 签名，证书与 1.16.0 一致。游戏分类、矢量图标、内置卡包、字体和独立示例附件均已核对。APK 的 [SHA-256](https://github.com/wd-fz/LSCards/releases/download/v1.17.0/SHA256SUMS.txt) 为 `037dd3b7f4dc8980ddc22da8d2a16556185e0322b64d9bf519fb4ef6e1ecf4ff`。

[Android 14](https://github.com/wd-fz/LSCards/actions/runs/52439707493/job/162219450053) 和 [Android 15](https://github.com/wd-fz/LSCards/actions/runs/52439703689/job/162219435663) 模拟器安装了同一份公开 APK，分别与正式站完成公网对战、重连、再来一局和战绩核对。两个系统均在工坊打开数值积木，切换代码与积木并跨回合试算。未在实体安卓设备上测量帧率。

## 1.16.0 卡牌编程、词条库与最后一击

[正式版](https://github.com/wd-fz/LSCards/releases/tag/v1.16.0)对应[构建 27](https://github.com/wd-fz/LSCards/commit/788ce5ca5a784c0c6e63e9dbb864813f7d6d9f5ee493ae9d0d8b1468656c22e5)。[发布工作流](https://github.com/wd-fz/LSCards/actions/runs/52353467525)覆盖核心、网页、Worker、正式签名、部署与线上联机。

### 编辑器与历史兼容

- [核心与界面](https://github.com/wd-fz/LSCards/actions/runs/52353467525/job/161926793317)通过 390 项 Dart 测试、235 项 Flutter 界面测试和 6 项 Worker 测试。内置包保留 407 张牌，规则摘要 `9f27a0344e91026957e9c212710e6b6d698f4220c718e7584a94289dd9d776d3`。重建中日模组、夜航信标和信号群岛，所有附件逐字节一致。复核 9 份历史回放的 861 次操作。
- [脚本测试](../test/core/script_test.dart)覆盖函数、循环、信号、费用、入场防御、指定总部的反制、击毁目标、层数归零和动态计数。编译器能拦截类型不匹配、递归函数和修改战局的只读查询。运行时遇到除零、递归广播或超出循环预算，整个操作都会回滚。测试核对了错误位置和回滚后的状态。[教程](../test/core/script_guide_test.dart)直接读取文档示例编译并试算。
- [词条库](../test/core/keyword_library_test.dart)与[工坊](../test/widgets/script_editor_test.dart)验证了旧抵抗、批量绑定、跨卡更新、卡面及详情、撤销重做、分享依赖和编号冲突。旧包保持兼容，脚本变更会改变联机规则摘要。
- [终局场景](../test/widgets/combat_fx_test.dart)覆盖标准、快速、关闭和手动跳过动画。连发两次攻击时，第二次击毁总部会中断旧动画，受击方保留战场直至爆破结束。[进攻视角](images/final-impact.png)的侧栏不会提前宣布胜负，[受击视角](images/final-impact-phone.png)不会误报对方行动。结算后能从战报中读到胜者。
- [浏览器构建](https://github.com/wd-fz/LSCards/actions/runs/52353467525/job/161926793321)通过 14 项 Chrome 测试。两种网页客户端都完成了[输入脚本、定位错误、试算、导出后重新导入源码、绑定词条、保存和重载](../test/browser/scripts.py)。解压导出包核对卡牌源码、层数和词条定义。旧版规则文本与模板也完成导出回读。在正式站导入中日模组后，卡池从 407 张变为 604 张，恢复内置后回到 407 张。另以空模组新建卡组，两种客户端仍能选取内置主国。

### 公网、局域网与正式包

- [联机](../test/core/friends_recovery.dart)在局域网与 Worker 两种传输上验证发报、重复消息、重连、最终战绩和回放。另在无公网路由的独立网络命名空间中分别通过自动发现、手动地址完成原生对局、断线重连和认输，核对两端状态摘要。
- [公网 Worker](https://github.com/wd-fz/LSCards/actions/runs/52353467525/job/161932408980)通过 7 项兼容性测试。部署后，两个原生客户端还在正式域名上验证了新词条的信号联动、去重、重连、总部被击毁与回放。[正式网页](https://github.com/wd-fz/LSCards/actions/runs/52353467525/job/161934369328)的两种客户端分别与原生端通过 WSS 完成对局、重连、换卡组、再来一局和战绩检查。
- [信号群岛房间](../test/browser/custom_room.py)使用 Wasm 房主和 JavaScript 客户端。卡包不一致时房间拒绝加入。换用相同规则后，两端成功开局，房主重载后继续对局。脚本联动击毁总部，两端均先出现「最后一击」再出现胜负，回到联机大厅可读取战绩。
- [正式 APK](https://github.com/wd-fz/LSCards/actions/runs/52353467525/job/161926792854)仅含 `arm64-v8a`，包名 `org.wd_fz.lscards`，大小 40,462,277 字节，SHA-256 `5bc24551e9aafaf5c751184c326f55fc71d8e133937fb2b7f260881a24e7971b`。[发布任务](https://github.com/wd-fz/LSCards/actions/runs/52353467525/job/161935819970)结束后从正式发布页重新下载，复核 v2、v3 签名，确认签名证书与 1.15.0 一致。APK 和 Pages 中的内置包与仓库一致，正式发布的示例与模组文件均与仓库逐字节相同。
- [Android 14](https://github.com/wd-fz/LSCards/actions/runs/52356254664/job/161936389746) 与 [Android 15](https://github.com/wd-fz/LSCards/actions/runs/52356247179/job/161936359416) 模拟器通过原生桥安装正式 ARM64 包，与正式网页完成公网对局、重连和再来一局。随后在同一设备从高级编辑器输入脚本，编译并试算出牌和结束回合。这两项检查使用模拟器，未覆盖实体手机。

### 最后一击与声音

[训练关复测](../test/browser/battle_audio.py)在每个网页客户端各开一个全新会话，进入「越过哨线」，把岬角岸炮拖到赤石要塞。回到训练列表再重打两次。用浏览器无障碍标签标记「最后一击」和「训练完成」，记录中间的帧回调，同时用 Web Audio 工作线程确认实际发声。[复测命令](DEPLOYMENT.md#发布后验收)

在 1280 × 800 的无头 Chromium 中，SwiftShader 使用软件渲染。下表单位为毫秒，包含设备绘制开销。

| 客户端 | 第一局 | 第二局 | 第三局 | Web Audio |
| --- | ---: | ---: | ---: | --- |
| Wasm | 2755 | 2240 | 1858 | 3 次均有输出 |
| JavaScript 回退 | 3224 | 2155 | 2033 | 3 次均有输出 |

公网房间另测两端从「最后一击」到胜负提示的间隔。发布工作流中分别为 1493 和 1740 毫秒。这台软件渲染主机同时运行多个浏览器测试时曾达到约 11 秒。单独运行双窗口对战时为 4958 和 5869 毫秒，每端只收到 5 次帧回调，主线程最长停顿约 2.5 秒。播放时长受设备负载影响。引擎先提交胜负与战绩，界面等动画结束后展示结果。终局动画期间仍可点「跳过」。

## 1.15.0 自定义规则与逐步试算

[正式版](https://github.com/wd-fz/LSCards/releases/tag/v1.15.0)对应[构建 26](https://github.com/wd-fz/LSCards/commit/60679aecade43386e5c476ef343473e6fdee1daa9965fff130b93617d942cc0f)。[工坊教程](ADVANCED_EDITOR.md)可直接配合独立示例操作。内置包仍是 10 个阵营、407 张牌，规则哈希与 1.14.0 一致。

- [核心、界面与离线联机](https://github.com/wd-fz/LSCards/actions/runs/52327551834/job/161837870175)通过 360 项 Dart 测试、220 项 Flutter 界面测试、6 项 Worker 测试以及 9 份历史回放的 861 步复核。隔离公网路由的两台原生客户端分别通过广播发现和手填地址入房。两种方式均完成 6 步操作、重连与认输，两端最终状态哈希相同。
- [中日模组](../test/core/workshop_expansion_test.dart)的 121 种专属规则均可拆解、校验、转为文本并读回。在 120 张可主动打出的牌上，另用不同场面比对了 9,766 次行动，未发现拆解前后的结算差异。这个抽样不覆盖所有连锁组合。未主动拆解的原版卡牌仍沿用原规则。
- [规则编辑](../test/widgets/rule_text_test.dart)覆盖未完成的 JSON、关闭确认、切换预览、横竖屏切换与撤销重做。[试算](../test/core/rule_lab_test.dart)覆盖随机分支、失败回滚和历史上限。实测用 7 个航标执行「定向射击」，伤害上限从 4 改为 3 后重新试算，起始航标仍为 7，结算后均剩 5 个。敌方总部从 20 分别降至 16 和 17。
- [网页构建](https://github.com/wd-fz/LSCards/actions/runs/52327551834/job/161837870666)通过 14 项 Chrome 测试。Wasm 与 JavaScript 回退客户端均完成[模板搜索、错误定位、试算、撤回、重做、保存和导出](../test/browser/rules.py)。解压导出的卡包后，计数名、上限和条件分支与输入一致。两个版本都与原生端完成对局、重连、换卡组和再战。启用中日合包再恢复内置时，卡牌总数从 407 变为 604 再回到 407，训练关卡恢复为 28 关。
- [公网 Worker](https://github.com/wd-fz/LSCards/actions/runs/52327551834/job/161843312219)通过 7 项测试，覆盖自定义阵营、手选转换和指挥点变化，另测了原版专属、工坊分支、带公式及筛选的自定义规则在选择部署和重连后的同步。[正式站和原生端](https://github.com/wd-fz/LSCards/actions/runs/52327551834/job/161845098990)在两个网页渲染器上都完成了公网对局、重连、换卡组、再战和战绩隔离。
- [正式站](https://cards.wd-fz.org/)返回版本 1.15.0、构建号 26，HTTP 通过 301 转向 HTTPS。两个渲染器均复测了规则文本的错误定位、保存、重载、试算与导出，以及中日合包的[导入和停用](../test/browser/external_mod.py)。另导入空模组并启用，刷新后新建卡组仍默认选中内置的海岬卫队。页面只加载内置的 `harbor.kpack`，旧的两个附加包地址均返回 404。
- [示例模组联机](../test/browser/custom_room.py)在正式站由 Wasm 创建房间、JavaScript 加入。只在房主启用「夜航信标」时，访客因卡包不同被拒绝。双方都启用后，两人用「夜航编队」在起手阶段分别选择保留全部。双方都确认后才进入战斗，随后各打出一张「夜间接应」。每步状态哈希一致，房主刷新网页并重连后恢复到相同进度。认输后对手的联机战绩为 1 胜 0 负。旧示例「海角防线」在本地 Worker 上也完成了导入、联机和重连。
- [Android 构建](https://github.com/wd-fz/LSCards/actions/runs/52327551834/job/161837870765)通过 23 项测试。已下载[正式 APK](https://github.com/wd-fz/LSCards/releases/download/v1.15.0/LSCards-arm64-v8a.apk)并验证 v2、v3 签名，证书和 1.14.0 相同。包名为 `org.wd_fz.lscards`，5 个原生库均为 arm64-v8a。游戏类别、全屏主题、矢量图标和粗体字库均已检查。安装包只含 `harbor.kpack`，与源码和正式站上的文件逐字节相同。
- [发布附件](https://github.com/wd-fz/LSCards/releases/tag/v1.15.0)共 9 个，下载后的长度和 SHA-256 与 GitHub 记录一致。三份中日模组及四份「夜航信标」示例均与仓库文件相同。APK 共 39,999,328 字节，SHA-256 为 `b6dd2032e6cddfe4638e9a8f6d4c0dd140feb6fa5edd87a239ae3ad5667504c0`。
- [Android 14](https://github.com/wd-fz/LSCards/actions/runs/52330144790/job/161846815505) 和 [Android 15](https://github.com/wd-fz/LSCards/actions/runs/52330137445/job/161846809006) 在 x86_64 模拟器上通过原生桥运行上述正式签名 APK。两台模拟器均验证了游戏全屏和系统栏隐藏。各自与正式网页完成两局对战，检查了重连与结算后的战绩。随后重新启动应用，从工坊点击「跨回合计数」模板，打开「规则文本」并应用，再在「规则试算」中执行一步、结束回合，查看第 2 步。这部分使用模拟器，尚未覆盖实体设备。

## 1.14.0 独立阵营模组与高级编辑器

[正式版](https://github.com/wd-fz/LSCards/releases/tag/v1.14.0)对应[构建 25](https://github.com/wd-fz/LSCards/commit/7f79a002835bbe956d4e3298f8487f72b09805f0a4695072e3e81d0064dc3222)。客户端只带基础牌库。下表的总数含总部与衍生牌。

| 导入并启用的原版模组 | 卡牌总数 | 可组牌 | 训练关卡 |
| --- | ---: | ---: | ---: |
| 无 | 407 | 390 | 28 |
| 中国 | 556 | 520 | 29 |
| 日本 | 455 | 437 | 28 |
| 中国与日本 | 604 | 567 | 31 |

- [核心与界面](https://github.com/wd-fz/LSCards/actions/runs/52286400893/job/161698856332)通过 332 项 Dart 测试、205 项 Flutter 界面测试和 9 份历史回放的 861 步复核。两台原生客户端在无公网路由的环境中分别通过广播发现和手填地址完成 6 步操作、重连与认输。两端的最终哈希一致。
- [网页构建](https://github.com/wd-fz/LSCards/actions/runs/52286400893/job/161698855875)通过 14 项 Chrome 测试。两个渲染器都与独立原生客户端完成重连、换卡组与再战。[导入与恢复测试](../test/browser/external_mod.py)验证了合包只从用户选择的文件导入，启用、刷新页面、恢复内置后牌数及训练数正确。
- [编辑与对局](../test/core/advanced_rules_test.dart)逐项验证「大刀连」和「前线通信兵」的六个选项，转成分支后对局状态与原规则相同。另测了连锁分支、抑制、计数、卡码、模组存取、沙盒、随机召唤、缺失依赖与非法选项。[手机界面](../test/widgets/advanced_workshop_test.dart)验证命名、修改、保存，以及取消不扣费，确认只执行一次。
- [示例](CONTENT.md#高级编辑器)使用独立阵营和可编辑规则。预组含 39 张可抽牌。实测把单卡文件导入另一个空白阵营，在沙盒选「突进」后攻击从 2 变为 5。
- 在[正式站](https://cards.wd-fz.org/)分别用 Wasm 和 JavaScript [新建、保存、重新打开并导出](../test/browser/advanced.py)一张自定义牌。解压验证了三个选择分支、补给计数与阈值。导入示例后重载，共 418 张牌。空模组启用后，新建卡组仍默认选择海岬卫队。原来的两国附加包地址都返回 HTTP 404。
- [正式 Worker](https://github.com/wd-fz/LSCards/actions/runs/52286400893/job/161702326488)通过 6 项公网测试，包括手选转换、原始部署选择、工坊分支和跨回合计数的重连同步。[正式站与原生端](https://github.com/wd-fz/LSCards/actions/runs/52286400893/job/161703732329)在 Wasm 和 JavaScript 客户端上分别完成公网对战、重连、换卡组、再战与战绩隔离。
- [Android 构建](https://github.com/wd-fz/LSCards/actions/runs/52286400893/job/161698856382)通过 23 项界面检查。[正式 APK](https://github.com/wd-fz/LSCards/releases/download/v1.14.0/LSCards-arm64-v8a.apk)共 39,528,288 字节，SHA-256 为 `cdd016a049f522532e4a4c78a894367cce7be78c24f2a5b83ae84d1d51e393ff`。下载后核对了 v2、v3 签名，证书与 1.10.0 相同。5 个原生库均为 arm64-v8a。APK 中只有 `harbor.kpack`，字节与正式网页和源码相同。单独下载的三份模组与仓库中的文件逐字节相同。
- [Android 14](https://github.com/wd-fz/LSCards/actions/runs/52288320076/job/161705308682) 和 [Android 15](https://github.com/wd-fz/LSCards/actions/runs/52288313709/job/161705287884) 分别在 x86_64 模拟器中经原生桥运行已发布的 ARM64 APK。两组都验证了状态栏与导航栏隐藏、正式站公网对局、网页重载恢复相同状态、第二局与结算记录。

## 1.13.0 模组与阵营附加包

[正式版](https://github.com/wd-fz/LSCards/releases/tag/v1.13.0)对应[构建 24](https://github.com/wd-fz/LSCards/commit/eec48c8a8eb3e49e223583f97012a87d5980701b709fd4bdc70d097176fc180e)。中国和日本默认关闭，可在[模组工坊](https://github.com/wd-fz/LSCards/blob/v1.13.0/docs/CONTENT.md#阵营附加包)分别开启。以下总数包含总部和衍生牌。

| 启用的附加包 | 卡牌总数 | 可组牌 | 训练关卡 |
| --- | ---: | ---: | ---: |
| 无 | 407 | 390 | 28 |
| 中国 | 556 | 520 | 29 |
| 日本 | 455 | 437 | 28 |
| 中国和日本 | 604 | 567 | 31 |

- [核心与界面](https://github.com/wd-fz/LSCards/actions/runs/52194644476/job/161402135613)通过 322 项 Dart 测试、201 项 Flutter 界面测试、6 项 Worker 测试和断网局域网检查。使用公开 APK 的三个卡包复核了 9 份旧回放，共 861 步。
- [网页构建](https://github.com/wd-fz/LSCards/actions/runs/52194644476/job/161402135952)通过 14 项 Chrome 测试。正式站的 Wasm 和 JavaScript 客户端初次启动都只请求基础包。开启两国再导入「海角防线」后共有 626 张牌。关掉两个附加包、刷新网页后保留了 429 张，再停用模组后恢复为 407 张。
- [公网房间](https://github.com/wd-fz/LSCards/actions/runs/52194644476/job/161404568079)通过 5 项实测。[正式站](https://github.com/wd-fz/LSCards/actions/runs/52194644476/job/161405672915)两种客户端都能与原生端重连和再战。另用「海角防线」验证了双方附加包不同会在入座前收到提示，按相反顺序启用相同的包后能正常换牌、重连和结算。两种模式均已通关「刀锋开路」与「空中补给」。
- [公开 APK](https://github.com/wd-fz/LSCards/releases/download/v1.13.0/LSCards-arm64-v8a.apk)与[签名构建](https://github.com/wd-fz/LSCards/actions/runs/52194644476/job/161402136032)逐字节一致，共 45,496,346 字节，SHA-256 为 `63e165e37938f52e927d19299c4448967c0a8234a49ddd3cfc1025018f521087`。v2 和 v3 签名验证通过，证书与 1.12.0 相同。5 个原生库均为 arm64-v8a，三个卡包及两套卡面字体与正式网页一致。
- [Android 14](https://github.com/wd-fz/LSCards/actions/runs/52196109984/job/161406847501) 和 [Android 15](https://github.com/wd-fz/LSCards/actions/runs/52196118953/job/161406879322) 模拟器分别安装公开 APK，与正式网页各打两局。首局由后手先确认换牌，网页刷新重连后双方局面一致。Android 端更换卡组再战，战绩为 1 胜 1 负。

## 1.12.0 海空协同与部署选择

[正式版](https://github.com/wd-fz/LSCards/releases/tag/v1.12.0)对应[构建 23](https://github.com/wd-fz/LSCards/commit/7f5cd5940f9706c418e0aa52a8b3591f756c63839c2324afe9502a8f31045940)。内置包共 604 张牌，567 张可构筑。[日本](JAPAN.md)有 26 张单位、15 张指令和 6 张反制。

- [核心与界面](https://github.com/wd-fz/LSCards/actions/runs/52183974727/job/161367795166)通过 319 项 Dart 测试、197 项 Flutter 界面测试、6 项 Worker 测试及断网局域网检查。用正式 APK 内的卡包复核了 9 份旧回放，共 861 步。[网页构建](https://github.com/wd-fz/LSCards/actions/runs/52183974727/job/161367795342)通过 14 项 Chrome 测试。
- 从竖屏训练列表可直接进入第 30、31 关，完成第 29 关后点「继续」会进入「刀锋开路」。在正式站的 Wasm 和 JavaScript 两种模式下，取消部署都保留了手牌和费用。重新部署大刀连选「+3 攻击」，以 5 攻 7 防击破隧道守备队，再由功臣号TK攻下东京。第 31 关使用前线通信兵调取「弹药补充」，由九七式战斗机攻下南京。
- [公网房间](https://github.com/wd-fz/LSCards/actions/runs/52183974727/job/161370169911)通过 5 项实测，包括部署选择同步和重连恢复。[正式站](https://github.com/wd-fz/LSCards/actions/runs/52183974727/job/161371204208)的两种网页客户端分别与原生客户端验证了换牌、刷新重连、换卡组再战及独立战绩。
- [公开 APK](https://github.com/wd-fz/LSCards/releases/download/v1.12.0/LSCards-arm64-v8a.apk)与[签名构建](https://github.com/wd-fz/LSCards/actions/runs/52183974727/job/161367794951)逐字节一致，共 45,430,624 字节，SHA-256 为 `dcdebe441cef4751275960f4ab5db3ed031612d3735d3300fa628f27aee15da0`。v2 和 v3 签名验证通过，证书与 1.11.0 相同。5 个原生库均为 arm64-v8a，卡包及两套卡面字体与正式网页一致。
- [Android 14](https://github.com/wd-fz/LSCards/actions/runs/52185330184/job/161372191662) 和 [Android 15](https://github.com/wd-fz/LSCards/actions/runs/52185332875/job/161372201327) 模拟器均通过原生桥安装了正式 ARM64 包，验证了沉浸全屏，各与正式网页完成两局公网对战。后手先确认换牌，网页刷新重连后对局状态一致。换卡组再战后，Android 端战绩为 1 胜 1 负。此次未测试实体手机。

## 1.11.0 中国与抵抗

[正式版](https://github.com/wd-fz/LSCards/releases/tag/v1.11.0)对应[构建 22](https://github.com/wd-fz/LSCards/commit/529bd902ddf886b9f14a826f298a08a6893fda16aef954928c145b38f477587c)。内置包共有 557 张牌，520 张可构筑。[中国卡表](CHINA.md)列出手稿位置、重复牌、补充规则与 11 张关联牌。

- [核心与界面](https://github.com/wd-fz/LSCards/actions/runs/52123776465/job/161174437945)通过 305 项 Dart 测试、189 项 Flutter 界面测试、6 项 Worker 测试和断网局域网检查。9 份回放共 861 步，均可复现。[网页构建](https://github.com/wd-fz/LSCards/actions/runs/52123776465/job/161174438238)通过 14 项 Chrome 测试。
- 新兵、军官和老兵三档各让 14 副卡组循环对战 36 轮，每组互换先后手。共 19,656 局、1,592,542 步通过费用和战场检查。军官档「星火相传」「烽火山河」「鹰击长空」各打 936 局，胜率依次为 61.2%、68.3%、62.5%。这些数据只反映固定种子下的电脑对战。
- 1,000 局随机征召共 85,544 步，核对 15,042 次无条件交火预估。对「中英七大」赋予的随机亡计，[预估测试](../test/core/exchange_test.dart)覆盖攻击方和防守方。原先漏报的三次交火已能提示不确定性，修正前后的对局状态摘要相同。
- [公网房间服务](https://github.com/wd-fz/LSCards/actions/runs/52123776465/job/161176494025)通过 4 项实测。[正式站](https://github.com/wd-fz/LSCards/actions/runs/52123776465/job/161177664564)的 Wasm 和 JavaScript 客户端分别与原生客户端联机，验证重连、换卡组、再战和独立战绩。两种网页构建均完成第 29 关「第一簇火」。在[回放](replays/v1.11.0.txt)的第 35 步接手乙方，打出陈纳德，改选 B-24J 后扣除 1 点并将所选牌加入手牌。
- 重新下载[公开 APK](https://github.com/wd-fz/LSCards/releases/download/v1.11.0/LSCards-arm64-v8a.apk)后，与[签名构建](https://github.com/wd-fz/LSCards/actions/runs/52123776465/job/161174438288)逐字节比对一致。APK 共 43,616,096 字节，SHA-256 为 `c9a8314397d13afc6c2d40361508e1040eb2b3317936c0bc7bce717d20a8337e`。v2 和 v3 签名验证通过，证书与 1.10.0 相同。5 个原生库均为 arm64-v8a，内置卡包和两套卡面字体与正式网页一致。
- [Android 14](https://github.com/wd-fz/LSCards/actions/runs/52125080438/job/161178652777) 和 [Android 15](https://github.com/wd-fz/LSCards/actions/runs/52125077061/job/161178643331) 分别在干净的 x86_64 模拟器上通过原生桥运行已发布的 ARM64 安装包。两台模拟器均验证了沉浸全屏，并各与正式网页完成两局公网对战。后手先确认换牌，网页刷新后重连，双方状态摘要一致。换卡组再战后，双端战绩各为 1 胜 1 负。此次未测试实体手机。

## 1.10.0 补给线争夺

[构建 21](https://github.com/wd-fz/LSCards/commit/d44938263d4d6157847e349a419b7dd2400b7cd9e9e9cc248f3c9573a62ad67b)包含 407 张牌，其中 390 张可构筑。内置包的规则摘要为 `9f27a0344e91026957e9c212710e6b6d698f4220c718e7584a94289dd9d776d3`。

- 对照已发布 APK 中的卡包和对应版本的 Dart 引擎，在普通、热座和联机模式用「沙漠油车队」测试满槽补给。1.8.1 在 3/3、5/5、12/12 时均按槽数封顶。1.9.0 分别得到 5/3、7/5 和 14/12。1.9.0 接手续玩 1.8.1 的普通和热座存档，结果相同。1.9.0 和 1.10.0 各用同一进程中的两个独立 Dart 客户端通过局域网 WebSocket 交手，3/3 补到 5/3 后，重新同步前后余额与两端状态摘要均一致。
- [补给测试](../test/core/supply_test.dart)验证先扣 2 点再补 4 点、24 点上限和继续付款。[破坏测试](../test/core/interdiction_test.dart)覆盖 0 至 24 的全部起始槽数、部署和亡计、敌方反制、复合效果以及无槽时人机保留纯破坏指令。
- 三档人机各用 10 套卡组循环对战 36 轮。9,720 局共 817,502 步通过独立费用和战场检查。1,000 局随机征召共 93,528 步通过回放及状态检查，包含 1,591 次槽数变化。另用五套联合预组完成 200 局老兵难度对战，共 16,556 步。每局在第 12 步恢复存档并核对状态，结束后再次校验整局回放。20 张新牌均得到使用。
- [实战回放](replays/v1.10.0.txt)共 108 步。第 6 步甲方从 2/2 补到 4/2，第 7 步用 3 点部署「火星摩托营」。第 53 步使用「深井钻探」，从 6/9 变为 3/11。第 66 步乙方使用「炸毁高架桥」，甲方从 7/12 变为 7/10，第 68 步回满 11/11。第 99 步乙方使用同名补给牌，从 2/12 变为 4/12。八份示范回放共 795 步均通过校验。
- [核心与界面](https://github.com/wd-fz/LSCards/actions/runs/52110104348/job/161130878295)通过 281 项 Dart 测试、185 项 Flutter 界面测试、6 项 Worker 测试和断网局域网检查。[网页构建](https://github.com/wd-fz/LSCards/actions/runs/52110104348/job/161130878404)通过 14 项 Chrome 测试。Wasm 与 JavaScript 回退版分别与原生客户端联机，验证重连、换卡组、再战及独立战绩。
- 升级前，正式站 `version.json` 显示 1.9.0 构建 20。使用 [supply.py 的 dock 检查](../test/browser/supply.py)，分别在 Wasm 和 JavaScript 版打开「战术训练 → 港口扩建」。从 3/3 起手拖出油车，[点数变为 5/3，超出两点以绿色标记](images/fuel-1.9.0.webp)。再打「扩建码头」变为 3/4，随后部署战斗机并击毁敌方总部。
- [公网 Worker](https://github.com/wd-fz/LSCards/actions/runs/52110104348/job/161133179835)通过 4 项 WSS 实测，覆盖内置牌组、自定义阵营、手选转换、跳费、摧毁指挥点槽和反制锁定。客户端在收到重复消息及重新连接后仍保持相同的指挥点余额、槽数和状态摘要。
- [Pages](https://github.com/wd-fz/LSCards/actions/runs/52110104348/job/161136473134) 从 HTTP 以 301 跳转到 HTTPS，卡包与仓库文件逐字节一致。用 `python3 -B test/browser/interdiction.py --published` 在[正式站两种网页构建](../test/browser/interdiction.py)分别导入回放，验证油车结算到 [4/2](images/interdiction-extra.webp) 和 [4/12](images/interdiction-under.webp)，以及第 68 步回满 11/11。接手第 65 步的乙方，拖出「炸毁高架桥」，对方变为 7/10，[战报显示指挥点槽 −2](images/interdiction-loss.webp)。
- [正式站与原生客户端](https://github.com/wd-fz/LSCards/actions/runs/52110104348/job/161136669597)通过公网 WSS 验证 Wasm 和 JavaScript 版重连、换牌组、再战和独立战绩。随后 [GitHub Actions](https://github.com/wd-fz/LSCards/actions/runs/52110104348/job/161137470688) 将 [v1.10.0](https://github.com/wd-fz/LSCards/releases/tag/v1.10.0) 作为正式版发布，发布时标为 Latest。
- 重新下载公开 APK，与[签名构建](https://github.com/wd-fz/LSCards/actions/runs/52110104348/job/161130877983)逐字节一致。APK 共 39,262,048 字节，SHA-256 为 `2628676c8d560b923271061c529733a88bb0487a2603f8f9002b41b8963fd478`。包名 `org.wd_fz.lscards`，APK v2、v3 签名有效，证书与 1.9.0 相同。[架构检查](../tool/verify_android.py)确认全部 5 个原生库均为 arm64-v8a。卡包、粗体字库、矢量图标、游戏类型和全屏配置均已核对。
- [Android 14](https://github.com/wd-fz/LSCards/actions/runs/52114189174/job/161143874925) 和 [Android 15](https://github.com/wd-fz/LSCards/actions/runs/52114174802/job/161143829787) 各在干净的 x86_64 模拟器上通过系统原生桥运行公开 APK。安装后核对 `primaryCpuAbi=arm64-v8a`，窗口覆盖 720 × 1440，状态栏与导航栏都处于隐藏状态。两台模拟器各与正式网页通过公网 WSS 对战两局。后手先确认起手牌，网页刷新重连后状态摘要一致。首局网页认输，Android 在房间内换用岩岭军团，接受再战后认输。两次验收都核对到 1 胜 1 负。
- 测试范围限于模拟器。[Android 11 模拟器](https://github.com/wd-fz/LSCards/actions/runs/52112782871/job/161139422643)在启动时发生 `SIGILL`，诊断中出现 `libndk_translation.so`。Android 13 的 Google APIs x86_64 镜像没有 ARM64 支持。两者均未完成本版验收，实体 ARM64 设备尚未测试。

## 1.9.0 补给、跳费与反制

[构建 20](https://github.com/wd-fz/LSCards/commit/4a7b4803d4675f9d3236f8359201db1ec2a30443ae4eee4bf51687c91d8f334b)采用规则修订 5，内置包包含 387 张牌，其中 370 张可构筑。规则摘要为 `42798884271a5100185075e8d5b3fa685d044dccb0354d9d4bdbef53295f4946`。

- [资源测试](../test/core/supply_test.dart)覆盖从 0 到 24 的所有起始槽数，以及扩槽跨过 12 和接近 24 时的取值。11 槽获得 2 个空槽，下一回合回满 13/13。23 槽获得 2 个已填充的槽，只增加 1 槽和 1 点。补给可以超过槽数，临时余额不结转。
- [手牌操作](../test/widgets/battle_test.dart)验证同时激活两张同名反制后，点击高亮费用、按回车和部署其他牌都不能解除反制。[联机测试](../test/core/friends_recovery.dart)在局域网和 Worker 分别核对重复提交、重连及对方回合结束时的状态。旧版手动撤回动作仅用于核验旧记录。
- 1.8.1 和 1.9.0 各用五套预组完成 50 场老兵难度电脑对战，合计 9,043 步。每局从第 12 步恢复存档并比对状态，结束后复核完整回放。新版 50 场覆盖全部十张跳费牌，触发 68 次扩槽。七份示范回放共 687 步均通过校验。
- [实战回放](replays/v1.9.0.txt)的第 83 和 85 步分别通过「高炉投产」与「冰湖运输队」的亡计各加 1 槽。乙方在第 87、98、106 和 115 步都回满 14/14。第 86 步甲方激活「雪夜断轨」，没有触发，第 95 步自动解除。
- 每档人机用 10 套卡组做 36 轮双向循环对战。[费用检查](../tool/credit_audit.dart)与[战场检查](../tool/field_audit.dart)共复核 9,720 局、810,141 步，包含 21,599 次反制激活。另用 `dart run tool/check_drafts.dart 1000` 核验 1,000 局随机征召与回放，涉及 90,878 步、871 次反制触发和 509 次扩槽。对照伤害时只使用没有公开条件效果且实际未触发反制的 20,340 次直接交火。
- [核心与界面](https://github.com/wd-fz/LSCards/actions/runs/52088985940/job/161063357762)通过 272 项 Dart 测试、184 项 Flutter 界面测试、6 项 Worker 测试和断网局域网检查。[网页构建](https://github.com/wd-fz/LSCards/actions/runs/52088985940/job/161063357868)通过 14 项 Chrome 测试。Wasm 与 JavaScript 回退版分别连接原生客户端完成了两局对战，验证了断线重连、换卡组、再战和独立战绩。
- [公网 Worker](https://github.com/wd-fz/LSCards/actions/runs/52088985940/job/161065356295)通过四项 WSS 实测，包括跳费与反制锁定、手选转换、内置卡包和自定义阵营。正式站的卡包与仓库文件逐字节一致。用 `python3 -B test/browser/supply.py --published` 在[两种网页构建](../test/browser/supply.py)中分别拖牌打通「港口扩建」，检查了 3/3、5/3、3/4 和终局。接手第 85 步后拖出反制，[单击详情与回车](images/counter-locked.webp)均保留 8/12 的余额，[对手仅看到 11/12](images/counter-opponent.webp)，[下回合自动解除](images/counter-expired.webp)。
- [正式站公网测试](https://github.com/wd-fz/LSCards/actions/runs/52088985940/job/161066381830)中，Wasm 和 JavaScript 各与原生客户端完成两局，验证刷新后重连、换卡组再战和联机战绩。[正式签名测试包](https://github.com/wd-fz/LSCards/releases/tag/test-52088985940-1)经下载并核验 SHA-256、APK v2 和 v3 签名，证书与 1.8.1 相同，包名为 `org.wd_fz.lscards`。APK 的 SHA-256 为 `d2cdbc4765d7d133a42ef1668a630f2d9e939b5671645135bfb2d02a7bf13551`。
- [Android 11 模拟器与正式站](https://github.com/wd-fz/LSCards/actions/runs/52090383457/job/161067545270)安装发布的 APK 并通过公网 WSS 连续打了两局。后手先确认起手牌，刷新网页后双方状态与刷新前一致。Android 在房间里换用岩岭军团，接受再战，结束后联机战绩为 1 胜 1 负。测试还核对了沉浸式全屏显示。

## 1.8.1 单击查看详情

[构建 19](https://github.com/wd-fz/LSCards/commit/957e41b26e4709e175b37bbad99f4e54795d0f64dea6a723786a8ea561a145a9)恢复了对局中单击查看详情和回放中单击暂停。内置包只改了中文提示和清单，规则摘要与 1.8.0 相同。六份示范回放共 571 步复核通过。

- 用[同一份回放](replays/v1.8.0.txt)在 1.8.0 复现了竖屏单击只高亮、回放单击打不开详情的问题。1.8.1 正式网页的 Wasm 和 JavaScript 构建均在第 85 步点开「战场拆解」，关闭后仍停在原处。在 390 × 844 的竖屏下接手乙方，单击能读到[手牌效果](images/tap-detail.webp)和敌军「独行猎手」的 4 攻 2 防。拖出「战场拆解」后只结算一次，收缴两张牌。
- [发布测试](https://github.com/wd-fz/LSCards/actions/runs/52083597683)通过 262 项 Dart 测试、183 项 Flutter 界面测试、5 项 Worker 测试、14 项 Chrome 测试和断网局域网检查。两种网页构建均在[正式站](https://github.com/wd-fz/LSCards/actions/runs/52083597683/job/161049355663)与原生客户端完成公网联机、重连、换卡组再战及战绩核验。
- [Android 安装包](https://github.com/wd-fz/LSCards/releases/tag/test-52083597683-1)的签名证书与 1.8.0 一致，APK v2 和 v3 签名均通过校验。APK 的 SHA-256 为 `2246db3f571d0b1cbb207fd7f9e44508c9d12b30f67b98e2628c3651e89d4ada`。
- [Android 11 模拟器与正式网页联机](https://github.com/wd-fz/LSCards/actions/runs/52084692870/job/161049375631)通过。后手先确认起手牌，双方各结束一回合后刷新网页并重连，局面与刷新前一致。Android 在房间内更换卡组并接受再战，最终联机战绩为 1 胜 1 负。

## 1.8.0 群解与老兵

[构建 18](https://github.com/wd-fz/LSCards/commit/0fccd859a01ef8e9a706055dfe69c45440d3fc4f83e03b06ddd5c3464f6133f9)新增 10 张群解指令和 10 个单位。内置包有 377 张牌，其中 360 张可构筑。规则摘要为 `595d1d2da93f9682787e14af3d561546543144f0d5622872bf6711e039128684`。

- [核心与界面](https://github.com/wd-fz/LSCards/actions/runs/52078165871/job/161028338631)通过 260 项 Dart 测试、182 项 Flutter 界面测试、5 项 Worker 测试和断网局域网检查。[浏览器](https://github.com/wd-fz/LSCards/actions/runs/52078165871/job/161028338934)通过 14 项 Chrome 测试。[正式站联机](https://github.com/wd-fz/LSCards/actions/runs/52078165871/job/161031506676)使用 Wasm 和 JavaScript 分别与独立原生客户端对战，验证刷新重连、换卡组再战及独立战绩。
- 从 1.7.2 和 1.8.0 各用五套预组打了 50 场老兵难度电脑对战，合计 9,015 步。每局在第 12 步恢复存档并比对状态，结束后完整校验回放。新版对战用到了全部 20 张新牌。六份示范回放共 571 步全部复核通过。
- 在[模组联机回归](../test/core/friends_recovery.dart)中，流亡指令同时收缴两个敌军，重复回送一次提交后手牌仍只增加两张。重连后可部署收缴牌，进入前线再次晋升老兵。加入这两项局域网和 Worker 用例后，本地 `tool/with_worker.sh dart test -r expanded -j 2` 通过 262 项测试。该场景另在正式 Worker 的 WSS 连接上通过。
- 从 [GitHub Release](https://github.com/wd-fz/LSCards/releases/tag/test-52078165871-1) 下载原包，核对版本、包名、游戏分类、矢量图标、全屏主题、APK v2 和 v3 签名。证书与正式签名的 1.6.x、1.7.x 一致。卡包、地图和粗体字库在 APK、正式网页和仓库中逐字节相同。两种网页构建的实战音频输出均非静音。APK 的 SHA-256 为 `27dac952bde633200423537b08a913d0b79ed8b5165df79bb0afb92c5cd1c117`。
- [正式站实战测试](../test/browser/rally.py)可用 `python3 -B test/browser/rally.py --published` 复测。Wasm 和 JavaScript 各复制一次「钢铁壁垒」，组合筛选得到「战场拆解」和「远征工兵」。分别导入[实战回放](replays/v1.8.0.txt)，从第 77、85 步接手乙方。拖出「断层爆破」后移除三个低攻单位，4/5 老兵留在场上。拖出「战场拆解」后获得 3 费「独行猎手」与 2 费「雪线滑雪队」，幸存的雪野纵队从 5/5 变为 5/3。两次群解都不伤及总部。
- [Android 11 模拟器与正式网页联机](https://github.com/wd-fz/LSCards/actions/runs/52079184674/job/161031616371)通过。模拟器安装已发布 APK，确认全屏并在公网建房。网页加入后，后手先确认起手牌。双方各结束一个回合，网页刷新后重连并验证状态摘要。首局结束后在房间内更换卡组并再战，最后核对 Android 联机战绩为 1 胜 1 负。

## 1.7.2 同时换牌与十国支援

[构建 17](https://github.com/wd-fz/LSCards/commit/84330364a15be51aef1074d25e148716c8cd4658afb99ed1106c367607d02c57) 新增 10 个单位、5 张指令和 5 张反制。内置包共有 357 张牌，其中 340 张可构筑。规则摘要为 `c10c88b6abc22982b9812d2a82da08f146e8365db52c7c03d11aa17b6f34d06a`。

- [核心与界面](https://github.com/wd-fz/LSCards/actions/runs/52075839770/job/161020918358)通过 249 项 Dart 测试、174 项 Flutter 界面测试、5 项 Worker 测试及断网局域网检查。[浏览器](https://github.com/wd-fz/LSCards/actions/runs/52075839770/job/161020918126)通过 14 项 Chrome 测试。[正式站联机测试](https://github.com/wd-fz/LSCards/actions/runs/52075839770/job/161023343936)中，Wasm 和 JavaScript 两种网页构建均与独立原生客户端完成对战、刷新重连和换卡组再战。
- 用 `dart run tool/balance.dart 5 officer --audit` 完成 450 局电脑对战。[战场检查](../tool/field_audit.dart)逐步核对 43,651 个动作和 87,302 份玩家视图，覆盖 1,414 次反制激活，检查己方手牌位置、费用与对手可见信息。
- 在[正式网页](https://cards.wd-fz.org/)用 Wasm 和 JavaScript 两个客户端运行[换牌重连测试](../test/browser/opening_resume.py)。双方都能立即选牌。后手先选一张换掉，确认后刷新重连，选牌结果仍保留。先手保留全部后，两端收到的提交顺序与内容一致，先手正常开局。可用 `LSCARDS_PUBLISHED=1 python3 -B test/browser/opening_resume.py` 复测。
- 在 390 × 844 竖屏下检查两种网页构建。点选己方坦克后仅高亮，手牌仍可见。长按只浮出放大的卡面，再点卡面回到原来的选择。空位没有常驻边框。两个版本均通过[转换与增援实测](../test/browser/conversion.py)，新坦克出现后能立即拖动攻击。
- 重新下载[构建 17 的测试包](https://github.com/wd-fz/LSCards/releases/tag/test-52075839770-1)，校验 SHA-256 和 APK v2、v3 签名，签名证书与 1.7.1 构建 16 相同。正式网页与安装包的卡包、战场地图和粗体字库均与合并提交逐字节一致。APK 的 SHA-256 为 `c47d3a38f1e106efab99866098ad08fdb2284e055e0e8cfc8a99fd76f2af2641`。
- [Android 与正式网页联机验证](https://github.com/wd-fz/LSCards/actions/runs/52076879733/job/161024226159)在 Android 11 模拟器安装发布的原包，检查全屏显示。Android 建房，网页加入，后手先确认起手。双方各结束一回合后网页刷新重连，状态摘要一致。换卡组再战后核对战绩为 1 胜 1 负。

## 1.7.1 转换与增援

[转换与前线规则](https://github.com/wd-fz/LSCards/commit/ca1d5d92c7f2d687e6ebc93941e81981554a04f64f7697cfb50e4c4f2d459304)和[网页音效修复](https://github.com/wd-fz/LSCards/commit/8edf68702f36fff0222fad5ae9cc0ffef68096717a5dda91908cbbea6fc4f989)包含在构建 16。内置包有 337 张牌，其中 320 张可构筑。规则摘要为 `ed2c3cb9303ad3c5d698bdc9a08aabe57acf16a56018672c33d132f0b69d24d0`。

- [核心与界面](https://github.com/wd-fz/LSCards/actions/runs/52071363056/job/161006957261)通过 244 项 Dart 测试、170 项 Flutter 界面测试及断网局域网检查。[浏览器](https://github.com/wd-fz/LSCards/actions/runs/52071363056/job/161006957706)通过 14 项 Chrome 测试。两个发布渲染器均和独立原生客户端完成对战、重连、换卡组和再战。
- [卡牌用例](../test/core/reinforcements_test.dart)对 15 张牌分别验证首次推进和增援已占领前线，确认只有进入前线的单位触发一次。另验抑制、反制揭示、非致命伤、相邻转换、隐藏手牌和牌库顺序。1.7.0 回放保留原来的占领条件。
- [操作用例](../test/widgets/reinforcements_test.dart)在 390 × 844 和 1080 × 720 下，转换扫光刚开始 184 毫秒便拖动轰炸机攻击总部。横屏下「装甲流水线」转换两张牌后可以立即部署，竖屏下刚转换的手牌可直接点开。
- 用 1.7.0 和 1.7.1 的五套联合预组分别完成 50 局最高难度电脑对战，每局第 12 步恢复存档，完局后逐步复核回放。共验证 9,290 步，新版 50 局覆盖全部 20 张可构筑转换牌。[示范回放](RULES.md#转换与增援实战回放)另在第 30、65、72、89、94 步前接手并重演，逐步核对状态摘要。
- [原生音效测试](../integration_test/audio_test.dart)检查三种转换区域的播放和静音，Linux 虚拟 ALSA 输出非零音频。网页用 Web Audio 独立调度短音效。[测量脚本](../test/browser/battle_audio.py)从音频线程并联取样，避免软件渲染阻塞页面主线程时漏掉短音效。
- [正式网页](https://cards.wd-fz.org/)的 Wasm 和 JavaScript 回退构建均通过[转换与增援实测](../test/browser/conversion.py)。第 26、27 关都能完成，战场和手牌转换均测得非静音信号。导入回放，在第 93 步接手甲方，把随军铆工拖到灯火暗哨左侧。新坦克刚出现就拖向潮汐港，总部防御从 15 降至 11，原先在前线的单位仍在第 2 位。可运行 `python3 -B test/browser/conversion.py --published` 复测。
- 重新下载[构建 16 的测试包](https://github.com/wd-fz/LSCards/releases/tag/test-52071363056-2)，核对 SHA-256、包名、正式签名、矢量图标和游戏分类。APK v2、v3 签名通过，证书与 1.6.0、1.7.0 和 1.7.1 构建 15 相同。正式网页和 APK 中的卡包、战场地图、粗体字库均与源码仓库逐字节一致。APK 的 SHA-256 为 `302c726108b5529075d274331a9d7cdfabbef896e2955b1886f402831cff39f1`。
- [Android 与正式网页联机验证](https://github.com/wd-fz/LSCards/actions/runs/52073568364/job/161013676614)在 Android 11 模拟器安装构建 16，确认全屏显示。Android 建房，正式网页加入，后手先确认起手牌。双方各结束一回合后刷新网页重连，状态摘要一致。首局结束后在房间内换卡组再战，最后核对联机战绩为 1 胜 1 负。

## 1.7.0 卡面与战场更新

[发布流程](https://github.com/wd-fz/LSCards/actions/runs/52068715028)对应合并提交 [f772ac4](https://github.com/wd-fz/LSCards/commit/f772ac490a1f5f081ed14c167bb490be94a7ef5563f7499518109fd71c574f17)。版本沿用 `1.7.0+14`，本次 Android 下载标签为 [`test-52068715028-1`](https://github.com/wd-fz/LSCards/releases/tag/test-52068715028-1)。

- [核心和界面测试](https://github.com/wd-fz/LSCards/actions/runs/52068715028/job/160998314973)通过 232 项 Dart 测试、164 项 Flutter 界面测试和 5 项 Worker 测试。覆盖[四档军衔和效果词条加粗](../test/widgets/print_test.dart)、[兵种剪影与长按查看详情](../test/widgets/combat_fx_test.dart)、隐蔽单位揭示和工坊导出。
- [Chrome](https://github.com/wd-fz/LSCards/actions/runs/52068715028/job/160998314929)通过 14 项测试。WebAssembly 和 JavaScript 两个版本均通过[正式站联机验证](https://github.com/wd-fz/LSCards/actions/runs/52068715028/job/161001263691)，包括重连、换卡组再战和独立战绩。
- 在正式站的「破浪出击」中部署鳗式轻型坦克，以 1280 × 800、390 × 844 和 844 × 390 三种浏览器视口核对阵线、费用和兵种剪影。两种网页构建均通过[第 26、27 关的转换操作](../test/browser/conversion.py)。
- 重新下载 APK 并核对 SHA-256、APK v2 和 v3 签名。证书与上一个 1.7.0 包一致。网页与 APK 中的战场地图和卡包均与合并提交逐字节相同。APK 的 SHA-256 为 `a26b701c4b9f7509f4bf9899ad320c9d31e2aa2576a451c9c2dded7c24211cc7`。
- [Android 与正式网页联机验证](https://github.com/wd-fz/LSCards/actions/runs/52069879357/job/161002026119)在 Android 11 模拟器中安装公开下载的 APK，检查全屏显示、后手先确认换牌、网页刷新重连、再战和双方战绩。

## 1.7.0 转换与两关训练

[版本 1.7.0+14 的发布工作流](https://github.com/wd-fz/LSCards/actions/runs/52031989052)使用 [938bcdf](https://github.com/wd-fz/LSCards/commit/938bcdf8492f1133b2de0a0ee9d7d8ca1c668c2bfd33073de37d5f746b268641)。内置卡包有 305 张可构筑牌、11 张衍生牌、5 个总部。[卡面预览](images/conversion-cards.webp)与[手牌选择](images/conversion-hand.webp)由游戏组件生成。

- [核心和界面](https://github.com/wd-fz/LSCards/actions/runs/52031989052/job/160880417011)通过 232 项 Dart 测试、162 项 Flutter 界面测试和 5 项 Worker 测试。另用没有互联网路由的两个原生客户端验证局域网发现与手动加入。
- [转换用例](../test/core/conversion_test.dart)检查相邻单位的结算顺序、行动与归属继承、同名手牌的选取、明牌位置、隐蔽、反制取消、随机目标无放回、指令和单位的手选、AI 选牌、旧规则恢复。[横竖屏测试](../test/widgets/conversion_test.dart)核对详情预览、取消选牌的费用、战报和工坊搜索。[训练](../test/widgets/training_test.dart)逐步操作全部 27 关。
- 本地另用 1.6.2 和 1.7.0 的五套联合预组各模拟 50 局，双方均为最高难度 AI。第 12 步恢复存档，并在 1.7.0 中逐步复核 100 份完赛回放，累计 9,302 步。新版 50 局覆盖全部五张新牌，共产生 50 条战场转换、11 条手牌转换和 10 条牌库转换事件。
- [公网 Worker](https://github.com/wd-fz/LSCards/actions/runs/52031989052/job/160882700741)通过三项真实 WSS 验证。[联机用例](../test/core/friends_recovery.dart)以自定义模组保证起手可转换，拒绝未指定手牌的操作，将同一条确认消息交付两次，随后两端都从操作记录重新同步，核对替换位置、数量与局面摘要。
- [Chrome 构建与互通](https://github.com/wd-fz/LSCards/actions/runs/52031989052/job/160880416376)通过 14 项测试。[线上复核](https://github.com/wd-fz/LSCards/actions/runs/52031989052/job/160883707013)用 WebAssembly 和 JavaScript 回退版分别连接原生客户端，验证重连、胜负、换卡组再战和独立战绩。
- [浏览器训练实测](../test/browser/conversion.py)在正式站点以两种渲染方式分别过关。第 26 关核对支援线上的两架战斗机都变为散兵，再由轰炸机攻击总部。第 27 关先取消选牌，再选船闸机枪队，打出应急物资后完成两次部署和两次攻击。安装 Playwright 和 Chromium 后，可从仓库根目录运行 `python3 test/browser/conversion.py --published`。
- [正式签名的 Android 测试包](https://github.com/wd-fz/LSCards/releases/tag/test-52031989052-1)包名为 `org.wd_fz.lscards`，版本号 14。下载后通过 SHA-256、APK v2 和 v3 签名校验，签名证书与 1.6.0、1.6.2 一致。Pages 和 APK 中的卡包均与已提交文件逐字节相同。APK 的 SHA-256 为 `a75e93ccc0d8e3a46ee02b69b4005c47cc18a56780da9ea4a0f5002a68e04d49`。
- [Android 与正式网页跨端验收](https://github.com/wd-fz/LSCards/actions/runs/52033402532/job/160885007132)在 Android 11 模拟器上安装公开发布的 APK，与 Chromium 通过公网 WSS 完成两局。核对全屏和系统栏、后手先确认换牌、网页刷新重连后的局面摘要、再来一局和独立战绩。指定手牌转换另由上述公网 Worker 测试与两种网页构建的训练实测覆盖。

## 1.6.2 同时换牌、反制保密和 Android 全屏

[发布工作流](https://github.com/wd-fz/LSCards/actions/runs/51970446329)使用 [8de1979](https://github.com/wd-fz/LSCards/commit/8de19795647a10b68f256af41603d0cb0175f9681ef913ec81731c3e2e278403)，版本为 `1.6.2+13`。

- [引擎与界面回归](https://github.com/wd-fz/LSCards/actions/runs/51970446329/job/160684546752)通过 215 项 Dart 测试和 157 项 Flutter 界面测试。两台原生客户端在没有互联网路由的环境下分别通过自动发现、手动地址加入，完成六次操作、重连和认输，最终哈希相同。
- [房间测试](../test/core/friends_test.dart)覆盖后手先确认、对手离线再接入、先手先确认、双方交换先后手和携带自定义模组。[故障注入](../test/core/friends_recovery.dart)在验算前丢失消息，又在恢复时丢弃本机提交回送并向另一端重复发送。重连后已提交的起手不会重发。
- [反制与指挥点](../test/core/formation_test.dart)核对双方手牌总数、费用和事件。[情报](../test/core/signals_test.dart)覆盖五张已知牌里依次激活两张的全部 20 种顺序，包括抽牌、撤销一张和公开另一张。[战报](../test/widgets/crest_and_journal_test.dart)过滤旧激活事件，指令和触发的反制仍分别展示。
- [词条排版](../test/widgets/print_test.dart)核对重甲数值、战斗词条和触发时机的粗体范围与效果正文。[战场](../test/widgets/battle_test.dart)核对横竖屏与桌面的总部防御、指挥点和行动提示。[训练](../test/widgets/training_test.dart)在四种尺寸下验证无可用行动时只出现一处提示。
- [网页构建](https://github.com/wd-fz/LSCards/actions/runs/51970446329/job/160684546737)通过 14 项 Chrome 测试，Wasm 和 JavaScript 回退都与独立原生客户端完成 WSS 对战。另在部署后验证 HTTP 跳转 HTTPS、`version.json`、内置卡包及两个版本在训练中的音效。
- [签名安装包](https://github.com/wd-fz/LSCards/releases/tag/test-51970446329-1)共 81,000,978 字节。下载后复验 SHA-256 和 v2、v3 签名，证书与 1.6.0、1.6.1 相同。包名 `org.wd_fz.lscards`，游戏类别为 `appCategory=0`，兼容字段为 `isGame=true`。昼夜启动及普通主题都含全屏标志，卡包和中文粗体字形与仓库内容一致。
- APK 的 SHA-256 为 `a93e570fa431d43a030ce2bfd6e4bd2b408a58f258ca13fcd6ab694a060b7069`。
- [正式站跨端验收](https://github.com/wd-fz/LSCards/actions/runs/51970446329/job/160688002242)使用实际 Pages 与公网 WSS 测试 Wasm、JavaScript 和独立原生客户端的重连、胜负、换卡组、再战及独立战绩。
- [换牌时刷新网页](../test/browser/opening_resume.py)分别在本地 Worker 和正式域名验证。后手先换掉第一张，确认后整页刷新，重连时仍锁定且双方的对局版本均为 0。先手保留全部后，双方只收到两条换牌提交，第二条保留原选牌下标，状态哈希相同。
- [正式站模组对战](../test/browser/custom_room.py)将 Wasm 与 JavaScript 分别用作房主和访客。不同卡包会被拒绝，导入相同的「海角防线」和主盟联合卡组后可后手先确认，完成对局、重连并读取战绩。
- [正式 APK 与 Pages 跨端验收](https://github.com/wd-fz/LSCards/actions/runs/51972178321/job/160689359002)在 Android 11 模拟器安装原包，用系统窗口管理器核实游戏窗口为 `[0,0][720,1440]`，与显示区域一致。状态栏、导航栏都报告 `visible=false`。先前以无障碍节点边界代替窗口尺寸的测试无法准确判断全屏。测试改用实际窗口和系统栏状态，安装包未变。
- 模拟器与线上网页建立公网 WSS 房间，后手先确认，双方确认后进入首回合。网页整页刷新后恢复相同对局哈希。第一局结束后 Android 留在房间换卡组，再战后联机记录为 1 胜 1 负。

## 1.6.1 操作优先、回房换卡和矢量图标

[发布流水线](https://github.com/wd-fz/LSCards/actions/runs/51948962437)对应 [354f095](https://github.com/wd-fz/LSCards/commit/354f095e95a12b24e84c2badfce287c6883c56ba7f5750a0908c7d23195cd0ba)，客户端版本为 `1.6.1+12`。

- [兼容性验证](https://github.com/wd-fz/LSCards/actions/runs/51948962437/job/160616309298)通过 214 项 Dart 测试和 153 项 Flutter 界面测试。无互联网路由的两个原生客户端均通过自动发现和手动加入验证。
- [亮牌与输入](../test/widgets/crest_and_journal_test.dart)在指令和反制仍然可见时，分别用第一次拖动出牌、一次点击结束回合。[连续拖动](../test/widgets/playthrough_test.dart)覆盖部署后立即推进再攻击。[联机回合](../test/widgets/friends_test.dart)覆盖接到对方结束回合的首帧就能操作。
- 桌面 Chromium 的两种发布构建均在「断桥突围」用三次拖动通关。记录前一次松开和下一次按下的浏览器时间戳，Wasm 两段间隔为 809、1279 毫秒，JavaScript 为 792、551 毫秒。测试使用 1280 × 800 视口，未开启快速结算。这些数据记录的是输入间隔，无法推算网络延迟或帧率。
- [原生房间测试](../integration_test/friends_test.dart)从菜单创建局域网房间，重连后在菜单打开时由对手认输。自动回房后确认邀请码相同、战报和战况图都能打开。发出邀请再点换卡组，验证邀请自动撤销。改用另一个阵营再战后，两场胜负分别入账。
- [房间协议测试](../test/core/friends_test.dart)在局域网和 Worker 对局中用新卡组确认再战、重新同步、撤回和再次确认。终局哈希与首局回放均保持不变。[Worker 测试](../worker/test/room.test.mjs)还覆盖非法卡组、重复确认、投票期间暂存卡组的可见范围及休眠唤醒。
- [正式站验收](https://github.com/wd-fz/LSCards/actions/runs/51948962437/job/160619606755)用 Chromium 的 Wasm 和 JavaScript 两种构建分别与独立原生客户端公网对战，刷新重连后认输，自动回房，换用岩岭军团。第二局检查房间下发的主国与选择一致。正式域名从 HTTP 301 跳转到 HTTPS，卡包和网页 SVG 与发布提交逐字节一致，两种构建在「越过哨线」中都有音效输出。
- [正式站自定义模组](../test/browser/custom_room.py)使用 Wasm 房主和 JavaScript 访客。不同规则的卡包被拒绝入座，双方导入「海角防线」和联合卡组后可开局、刷新重连并结算。
- 从 [GitHub Releases](https://github.com/wd-fz/LSCards/releases/tag/test-51948962437-1) 下载 80,853,423 字节的 `LSCards-test.apk`，校验 SHA-256、包名、版本号和内置卡包。v2、v3 签名均通过，签名证书 SHA-256 与 1.6.0 完全相同。用 `aapt2 dump resources` 和 `dump xmltree` 验证了普通矢量图标、自适应图标和单色主题图层。
- [Android 与正式网页跨端验收](https://github.com/wd-fz/LSCards/actions/runs/51950051538/job/160619728439)用 Android 11 模拟器安装发布页 APK，在公网创建房间。网页加入、换牌并刷新重连后，双方状态一致。网页认输后，Android 回到原房间换成「岩岭军团 · 初始」，接受再战。第二局由 Android 认输，终局核对一胜一负。

## 1.6.0 正式签名与战斗展示

[发布流水线](https://github.com/wd-fz/LSCards/actions/runs/51944880557)对应 [7f2eacf](https://github.com/wd-fz/LSCards/commit/7f2eacf68c6a872a9b69fb1dc4b04b99b6ceb9ef1d465d9941e994b8bdc534b3)，8 项作业全部通过。

- [兼容性验证](https://github.com/wd-fz/LSCards/actions/runs/51944880557/job/160603481576)通过 214 项 Dart 测试和 152 项 Flutter 界面测试，并通过断网局域网验收。额外重放 1.1.1、1.2.0、1.3.1、1.4.0 四份旧记录，360 步全部通过终局哈希校验。
- [正式站互通](https://github.com/wd-fz/LSCards/actions/runs/51944880557/job/160606422166)验证 Wasm、JavaScript 回退和原生端之间的公网联机。实测 HTTP 301 到 HTTPS，线上版本为 `1.6.0+11`，Web 和 APK 内的卡包逐字节匹配仓库内容。两种渲染器在训练关均输出了有效的战斗音频。
- 从 [GitHub Releases](https://github.com/wd-fz/LSCards/releases/tag/test-51944880557-1) 重新下载 `LSCards-test.apk`，大小 80,864,872 字节。[SHA256SUMS.txt](https://github.com/wd-fz/LSCards/releases/download/test-51944880557-1/SHA256SUMS.txt) 与下载文件相符。`aapt2` 确认应用名为 LSCards，包名为 `org.wd_fz.lscards`，版本名 `1.6.0`，版本号 `11`。
- [签名作业](https://github.com/wd-fz/LSCards/actions/runs/51944880557/job/160603481328)比对了正式密钥库公钥证书与 APK 签名证书。下载成品后使用 `apksigner` 验证 v2 和 v3 签名均有效，证书已区别于旧测试包。正式证书 SHA-256 为 `397bd15d47305a9a99fdb63b6ada16d335a455064940ceb2a413a8bf3a2bd45c`。
- [Android 与正式网页跨端验收](https://github.com/wd-fz/LSCards/actions/runs/51946291031/job/160607910452)在干净的 Android 11 模拟器中安装发布页 APK，与 Chromium 中的正式网页通过公网 WSS 完成两局，核对刷新重连后的已提交状态、认输、再来一局和独立战绩。
- [反制与旧战报](../test/core/counter_update_test.dart)逐一对照 23 张反制，验证指令被拦截、反制造成致命伤害、历史规则还原和两种战绩的隔离。
- [工坊与战报](../test/widgets/crest_and_journal_test.dart)覆盖手机直接制卡、自建阵营、上传图标、换色、同色阵营、导出再读入、重置和删除。实战中从手牌拖出「近海齐射」，依次核对指令展示、反制「频段干扰」和可点击的缩略牌，并单独检查暗置与隐蔽信息。
- [自定义模组对战](../test/browser/custom_room.py)在两个独立浏览器环境中使用 Wasm 房主与 JavaScript 客户端。不同规则的卡包在入座前被拒绝，双方均导入「海角防线」并选择主国与盟国联合卡组后，对战、刷新重连和战绩检查均通过。
- [真实浏览器工坊测试](../test/browser/faction_icon.py)分别在 Wasm 和 JavaScript 回退构建中检查应用标题，上传 512 像素图标并下载模组，核对图标条目为 256 × 256 PNG。重载页面后再次进入工坊，新卡保存在先前创建的阵营中。

## 战场兵种标签

[本次发布](https://github.com/wd-fz/LSCards/actions/runs/51928738328)对应提交 [f23b72f](https://github.com/wd-fz/LSCards/commit/f23b72ffef066327cd83b59c3dadaa3214cc0884dc35c49e50f16ebd419e08fd)，版本沿用 `1.5.1+10`。8 个发布任务全部通过，包括 210 个核心测试、147 个界面测试和 13 个 Chrome 测试。

- [卡面测试](../test/widgets/combat_fx_test.dart)覆盖 320×568、390×844、844×390、1280×800 及双倍字号的 360×640。双方单位保留兵种标签，单位和总部隐藏卡名。点开详情后可见卡名。另验证了[隐蔽单位揭示前后的变化](../test/widgets/signals_test.dart)和[瞄准时兵种与伤害预估的位置](../test/widgets/battle_test.dart)。
- 在正式网页的「破浪出击」中部署鳗式轻型坦克，对照手机横竖屏和桌面画面。确认敌军显示步兵、我方显示坦克，场上没有单位名和总部名。WebAssembly 和 JavaScript 客户端均通过公网重连与再战验证。
- [Android 测试包 test-51928738328-1](https://github.com/wd-fz/LSCards/releases/tag/test-51928738328-1) 的 SHA-256 为 `c11e0ef5e8ba077355f243b4bf15a25a67980eb9cfce79241a39ad66a321a919`。已从公开地址重新下载并校验。APK 内的 `assets/harbor.kpack` 与正式网页及该提交中的文件逐字节一致。
- [跨端验收](https://github.com/wd-fz/LSCards/actions/runs/51929894997/job/160556292910)使用上述 APK 与正式网页完成两局对战。网页刷新重连后，对局状态与刷新前一致。再战结束后，Android 端记录为 1 胜 1 负。

## 界面与交互回归

本次界面更新沿用 `1.5.1+10`，对应提交 [35737b0](https://github.com/wd-fz/LSCards/commit/35737b0e744582c7d581ac98837cf804a557341bed690dad059e2f51e699a49f)。[发布流程](https://github.com/wd-fz/LSCards/actions/runs/51920926966) 的 8 个任务全部通过。正式站点的 WebAssembly 和 JavaScript 客户端均通过公网重连、再战和独立战绩检查。

[Android 测试包 test-51920926966-1](https://github.com/wd-fz/LSCards/releases/tag/test-51920926966-1) 的 SHA-256 为 `be7502dfdcf521ec1d1ad3ac4fb58efa4555a4c83f1d028dd4c07104700dcc0c`。已从公开下载地址重新校验，APK 中的卡包与正式网页及该提交中的 `assets/harbor.kpack` 逐字节一致。

[Android 与正式网页跨端验收](https://github.com/wd-fz/LSCards/actions/runs/51921966629/job/160531153047)使用公开下载的 APK 完成两局。网页刷新重连后双方已确认的对局状态一致，再战后 Android 端记录为 1 胜 1 负。

- [局面与存档](../test/core/interface_test.dart)在五个随机种子下分别检查双方可见的手牌和单位，核对不可用原因与合法行动，单独验证隐蔽目标、撤回训练步骤、存档摘要和草稿恢复。24 张草稿不会走旧卡组补牌流程。
- [战场与构筑器](../test/widgets/interface_test.dart)检查 360×640、390×844、844×390、1024×768 和 1280×800 的正常与双倍字号。点按查看时对局步数和战场几何位置保持不变，拖动部署后可在训练中撤回。另测键盘换牌、目标切换、整局人机、断线查看、菜单继续按钮、24 张草稿清空与撤销重做。按 100 毫秒的间隔连续点击跳过，检查回到己方回合后 500 毫秒内的指针和键盘保护。
- [训练](../test/widgets/training_test.dart)在桌面完成 25 关，并在 390×844、844×390 上用拖动完成前四关。保留点按查看和单击结束回合。部署后需要指定目标时，仍可点已有的高亮目标。
- 与 1.5.1 内置卡包逐文件比对，仅 `locale/zh_CN.json` 和 `manifest.json` 改变。29 个音效和所有规则文件均相同。新版用原有的 `sound`、`fxVolume`、`fast` 读取旧设置。中文文案通过 HarborSans 字形检查。

## 1.5.1 战斗特效和音效

- [核心测试](../test/core/battle_cue_test.dart)检查音效目录、PCM 格式和峰值，覆盖隐蔽单位、反击方兵种、声像、总部受击、抵挡和胜负。内置卡包共 312 张卡、29 个音效。规则哈希仍为 `78dbcf182f990ad7f2e49247b704690613b5d08df7d012c6af77550b602a6a60`。
- [界面测试](../test/widgets/combat_fx_test.dart)使用 1280×800 和 390×844 两种视口，在沙盒中依次拖动步兵、坦克、火炮、战斗机和轰炸机攻击，检查对应音效和弹道起终点。另测群体修复只响一次、跳过时解除锁定、快速结算和音量持久化。
- [有声演示](images/battle-1.5.1.mp4)用 Flutter 测试驱动实际对局，记录 451 帧，按事件时点、响度及声像混入卡包音效。设备输出由[独立的原生混音测试](../integration_test/audio_test.dart)验证。Linux 虚拟声卡测试得到 737,280 字节，峰值 0.2139，覆盖静音、零音量、切换牌桌及设备休眠后重新播放。
- [浏览器音频测试](../test/browser/battle_audio.py)通过 Chromium 中的 Web Audio 分析器读取游戏的实际输出。使用 `python3 -B test/browser/battle_audio.py` 检查已构建的本地网页，添加 `--published` 复测线上网页。测试分别启动 Wasm 和 JavaScript 回退版，拖动「岬角岸炮」击毁敌方总部，并同时检查通关结果、非静音信号和页面异常。
- 合入制卡工坊后，205 项核心测试和 124 项 Flutter 界面测试全部通过。重新校验 4 份旧版回放、共 360 个动作，最终状态均与原记录一致。

### 线上发布核验

- [发布流水线](https://github.com/wd-fz/LSCards/actions/runs/51914619622) 的 8 个作业全部通过，对应提交 [99e4463](https://github.com/wd-fz/LSCards/commit/99e44632011e03181dc9886eb0a5f9c84ecada15750caa4aff3df01539fa5019)。正式域名 HTTP 请求返回 301 到 HTTPS，网页版本为 `1.5.1+10`。线上 Wasm 和 JavaScript 回退版都在「越过哨线」中完成了炮击和通关，并测得非静音输出。
- 从 [Android 预发布页](https://github.com/wd-fz/LSCards/releases/tag/test-51914619622-1) 下载的 APK 经 `apksigner` 验证 v2 签名有效，包名 `org.wdfz.lscards`、版本 `1.5.1`、构建号 `10`。SHA-256 为 `68c88c7fc1dbe39917df44f2336a392092aafe0a93dd493a0b5cb20f5621bfce`，与预发布校验文件一致。解包后的 `harbor.kpack`、网页实际提供的卡包及源码构建的卡包逐字节一致。
- [跨平台验收](https://github.com/wd-fz/LSCards/actions/runs/51916029115/job/160512018829) 在 Android 模拟器安装已发布的测试包，与正式网页通过公网 WSS 联机，验证网页刷新重连、状态一致、再战和两局战绩。此项验证联机流程，音频输出另由 Chromium 和 Linux 混音测试覆盖。

## 1.5.0 好友联机

[使用与协议](MULTIPLAYER.md) · [部署与本地复现](DEPLOYMENT.md) · [1.4.1 原始验证记录](https://github.com/wd-fz/LSCards/blob/b7f3314131b3fec08ac03024d4f46ba9f53d794b53be3989e343db6040d21fbf/docs/VALIDATION.md)

[发布流水线](https://github.com/wd-fz/LSCards/actions/runs/51899852277) 的 8 个作业全部通过。构建提交为 [3b11bc3](https://github.com/wd-fz/LSCards/commit/3b11bc3763876b13cd860306efa05395362d03459c4343ea8989326166ff2749)，[追加测试](https://github.com/wd-fz/LSCards/commit/acfe2ecbe3cfcb47f54e61a611fd844a4965fe9507309c8fe456ec816f0c987d) 未更改客户端或后端。

本次验收使用 Flutter 3.50.4、Dart 3.14.4、Node.js 24 和内置卡包。所有端继续通过已有的 `MatchController` 和 `GameEngine` 验证行动。浏览器和原生进程分别加载卡包，通过真实 WebSocket 通信。

| 场景 | 可复现的检查 | 结果 |
| --- | --- | --- |
| [核心测试](../test/core/friends_test.dart) | 通过本地 Worker 运行全套 Dart 测试，涵盖存档兼容、训练、沙盒、回放和自定义阵营 | 196 项通过 |
| [界面测试](../test/widgets/friends_test.dart) | 运行全部组件测试，检查窄屏、横屏、访客视角和禁用操作 | 117 项通过 |
| [Durable Object](../worker/test/room.test.mjs) | 在 workerd 验证升级来源、身份、帧长、限速、握手、休眠、重复确认、过期删除与重新建房 | 5 组通过 |
| [离线原生进程](../tool/test_lan_offline.sh) | 两个 Linux 网络命名空间通过虚拟网线直连，地址为 `192.168.72.1` 和 `192.168.72.2`。没有默认路由，系统代理不可达 | 广播自动发现和手动加入各跑一局。每局 6 次行动后断线、重连、认输，最终状态哈希一致 |
| [Linux 原生界面](../integration_test/friends_test.dart) | 从主菜单创建局域网房间，由第二个客户端找房并加入。另在仅有回环接口的环境中重复一次 | 开房、准备、换牌、断线重连、双方先后认输、再战、查看战绩和房间关闭均通过 |
| [真实连接故障](../test/core/friends_recovery.dart) | 局域网和本地 Worker 分别断开确认前的接收端、丢弃确认后的发送端回执、重复投递、篡改重连快照、替换会话、冒用座位和提交非法出牌 | 未确认操作不推进，已确认操作恢复一次，损坏快照被拒绝，重新同步后可继续 |
| [Web 与原生](../tool/test_web_pair.py) | 正式构建保留 Wasm 和 JavaScript 回退，在本地临时证书环境分别用两种渲染器连接独立的原生进程 | 浏览器仅提供公网入口。两端状态哈希一致，刷新恢复原座位，再战后浏览器单独记录 1 胜 1 负 |
| 公网 | 使用 `wss://lscards-api.wd-fz.org` 实测内置卡包与自建阵营。另开一局由两个客户端按各自可见行动打到正常胜负 | 两种卡包均能重连与再战。完整对战逐步哈希一致，终局回放码相同，双方胜负相反 |
| 数据隔离和故障 | 两份规则相同的模组分别写入重连信息和战绩，移除其中一份。另模拟公网升级请求返回 503 | 另一份不受影响。重连密钥未进入回放。原有单机存档仍可读取，局域网仍可开房 |

### 网页升级与模组联机

- [同站点升级](../test/browser/upgrade.py)在 1.4.1 的网页中打开人机演习，换牌后保存并离开。在相同站点切换到 1.5.0 构建，重新请求缓存的资源，保留站点数据。完成一场好友对局并打开联机战绩后，原单机存档与升级前逐字节一致。再次加载首页，点击「继续对战」可回到原牌桌。
- [模组对战](../test/browser/custom_room.py)用 Wasm 作为房主，在模组工坊导入海角防线和[海崖驰援](examples/cape-defense.txt)。先让仍用内置卡包的 JavaScript 客户端尝试加入，收到 `pack` 拒绝。再导入相同模组和带 12 张盟国牌的卡组，使用原邀请码入座。双方准备、换牌并结束回合，房主刷新后恢复到第 3 步，随后认输。两端第 4 步终局哈希一致，访客记录 1 胜 0 负。整段流程已通过正式站点和公网 WSS 实测。
- 使用 `flutter build web --release --no-web-resources-cdn` 单独构建 JavaScript 版，完成与原生客户端的 WSS 联机、重连与再战。另用 `dart run tool/verify.dart assets/harbor.kpack docs/replays/*.txt` 复验 4 份历史回放的 360 次操作。

### 公网发布核验

- [GitHub Pages](https://cards.wd-fz.org/) 强制 HTTPS，HTTP 返回 301。线上 `version.json` 为 `1.5.0+9`。核对了发布流水线的 Pages 压缩包摘要，逐个通过 HTTPS 下载了对应的 59 个文件。解压 HTTP 内容编码后，全部文件与发布产物的 SHA-256 一致，包括 Wasm、JavaScript 回退、启动脚本和卡包。单独在开发机重编译的 JavaScript 声明和注册顺序有差异，两份均在浏览器执行通过。
- [房间服务](https://lscards-api.wd-fz.org/health) 通过 TLS 检查，返回房间层 1、操作协议 2 和规则版本 4。首次绑定域名期间有两次 DNS 查询未成功，部署任务自动重试，随后完成正式 WSS 验收。
- [线上浏览器测试](https://github.com/wd-fz/LSCards/actions/runs/51899852277/job/160464924048) 使用系统信任链和正式域名。Chrome 的 Wasm 和 JavaScript 回退分别联机，均完成换牌、结束回合、重载页面、重连、认输、再战和独立战绩检查。开发环境另行复测了两条线上路径。
- 从 [Android 预发布页](https://github.com/wd-fz/LSCards/releases/tag/test-51899852277-1) 下载 `LSCards-test.apk` 及校验文件。APK 大小 79,048,723 字节，SHA-256 为 `d40befda43cc75628164f96f306005d57590b56633d7768e126aee5c5d9cfbf7`。包名 `org.wdfz.lscards`，版本 `1.5.0`，版本代码 9，最低 API 24，目标 API 36。v2 签名、ZIP 完整性、三套原生库和内置卡包均通过核对。

### 正式网页与 Android 客户端互通

[独立运行的 Android 互通验收](https://github.com/wd-fz/LSCards/actions/runs/51905011246/job/160476996238)直接从预发布页下载 1.5.0+9 测试包，与线上版本、校验文件、包名和签名核对后安装到 Android 11 模拟器。原生端通过真实域名创建公网房间，Chromium 加载正式 GitHub Pages 的 Wasm 客户端并加入。两端完成准备、换牌并各自结束一次回合。

网页在第 4 步重新加载并用原身份重连。恢复后局面哈希和行动方均一致。网页认输，Android 显示胜利。随后 Android 接受再战并在新局认输。双方都收到了相反的胜负，Android 从大厅进入联机战绩后显示 1 胜 1 负。详见[复测方法](DEPLOYMENT.md#用已发布的-apk-复测正式网页)和[验收脚本](../test/browser/android_release.py)。

### Android 发行包与原生局域网

在临时 Android 7.0（API 24）和 Android 11（API 30）模拟器安装从预发布页下载的 APK。两台设备均运行 `org.wdfz.lscards` 的 1.5.0 版本，分别读回安装后的 `base.apk` 并计算 SHA-256，与发布文件一致。两套模拟器均为 x86_64。测试包使用不同的临时签名，这里做了全新安装，不代表可以覆盖安装旧测试版。

1. 用 Android 7.0 的「局域网」创建房间。Linux 原生客户端经 ADB 端口转发连接 APK 内置的 WebSocket 服务，选择不同阵营并准备。第 4 步访客断开，房主界面显示等待重连。访客以原座位重连并再次同步，序号仍为 4，三次核对的状态哈希前缀都是 `a1b13ad2e8`。
2. 访客推进前线，房主拖动「近海齐射」消灭该单位。重新同步到第 8 步后访客认输，房主第 4 回合获胜，共 9 步。双方同意再战，从访客先手改为房主先手。房主在新局换牌阶段认输。两端各记录 1 胜 1 负。
3. 房主返回大厅后房间关闭。从「联机战绩」打开第一局并自动播放至 9 / 9，第 4 步还原了重连时的盘面，终局前线及费用也与实战一致。ADB 转发只用于跨出模拟器网络。无互联网时的 UDP 自动发现与手动加入由上表中的双网络命名空间测试独立覆盖。

<p>
  <a href="images/friends-wait.png"><img src="images/friends-wait.png" alt="访客断线后房主暂停操作" width="31%"></a>
  <a href="images/friends-resume.png"><img src="images/friends-resume.png" alt="访客恢复后房主继续原对局" width="31%"></a>
  <a href="images/friends-score.png"><img src="images/friends-score.png" alt="两局各一胜一负的独立局域网战绩" width="31%"></a>
</p>

### 公网不可用时的 Android 11 回退

本地的 Android 11 模拟器可解析公网域名，但无法直接访问公网。在应用中创建公网房间后提示连接中断。保持进程运行，返回大厅切到局域网，Linux 客户端通过 ADB 转发连入。双方完成换牌，Android 拖动部署 1 费单位并结束回合，Linux 也成功出牌。第 5 步同步前后状态哈希一致，第 6 步 Linux 认输。同一进程返回首页后还能开启人机演习并打到第 3 回合。

<p>
  <a href="images/friends-outage.png"><img src="images/friends-outage.png" alt="外网不可用时能返回大厅" width="31%"></a>
  <a href="images/friends-offline.png"><img src="images/friends-offline.png" alt="两个原生客户端在局域网各部署一个单位" width="31%"></a>
  <a href="images/friends-local-win.png"><img src="images/friends-local-win.png" alt="Android 在第 2 回合获胜" width="31%"></a>
</p>

这些检查验证了协议和正常客户端的一致性。好友联机仍把完整牌组和随机种子发到双方设备，不能阻止修改客户端读取隐藏信息。本地隔离网络覆盖 IPv4 广播与手动连接，未覆盖所有热点、无线隔离策略或 Apple 设备的网络权限。

---

以下为 1.4.1 及更早版本的历史验证，旧版发布链接、构建编号和环境说明按当时记录保留。

## 受伤单位与抑制

打开「战术训练 → 断桥追击」，将两张断桥行动依次拖到前线的灯塔守卫上。第一张打完后点单位，卡面盾牌、详情、战场三处都应显示 1 防。第二张先抑制再造成 3 点伤害。逐帧断言检查抑制时仍为 1 防，受到伤害时为 0，随后阵亡、腾出前线。

<p>
  <img src="images/wounded-board.png" alt="战场上剩下 1 防的灯塔守卫" width="230">
  <img src="images/wounded-detail.png" alt="详情中显示已抑制，基础攻防与当前值分开" width="230">
  <img src="images/wounded-cleared.png" alt="第二张断桥行动消灭守卫" width="230">
</p>

[1.4.0 实战回放码](replays/v1.4.0.txt)包含一局 26 回合、104 步的双人对战。种子 1142。双方先演示关键效果，后半局由电脑完成。第 3 步揭示两张手牌，第 8 步出现协力的士气伤害，第 12 到 15 步守军一直是 1 防，第 16 步再次抑制后受伤阵亡。第 14 步推进的暗牌在第 18 步攻击时翻开，第 22 步被对方接管。[回放测试](../test/core/upgrade_test.dart)在 9 处接手并重做下一步，核对前后局面。

[1.3.1 实战回放码](replays/v1.3.1.txt)由上一版引擎生成。打开「战斗记录 → 导入回放」粘贴整行即可查看。第 5 步是 4 防，第 9 至 11 步是 1 防，第 12 步该单位离场。[跨版本测试](../test/core/upgrade_test.dart)还从第 9 步恢复存档，逐步检查剩下 4 次操作的局面摘要与旧记录一致。旧版存档保持原样。

- [结算测试](../test/core/field_effects_test.dart)遍历包含衍生单位在内的 200 种单位。每种先增加 3 防，再从增益后的防御逐点降至 1，得到 1,276 种状态。低于基础防御的 476 种状态全部保留当前防御，超出基础值的部分被清除。每种状态重复抑制一次，前后结果一致。单位之后仍可行动、再次增加防御。
- [交互与动画测试](../test/widgets/signals_test.dart)使用实际出牌、攻击和详情控件。在 320 × 568、390 × 844、844 × 390 和 1280 × 800 上核对情报记录和隐蔽单位翻面。
- [工坊测试](../test/widgets/workshop_test.dart)新建带有隐蔽、协力的单位，设置两个部署能力。第一段侦察 2 张手牌，第二段在有 2 张明牌时接管前线。用沙盒实测后保存，重载模组再检查条件和效果。
- [单卡示例测试](../test/core/example_mod_test.dart)将[侦听中队](examples/signal-team.lscard)导入海角防线。测试检查原有的海崖救援队保留同一编号，新牌补入插画后在试牌桌完成侦察和接管。

## 对战与可见信息

比对 [1.4.0 与 1.4.1 的改动](https://github.com/wd-fz/LSCards/compare/17327c9...ca941e0)，引擎、人机、卡组和费用检查的源码没有变动。解压后，两个版本的 `rules/cards.json` 和 `rules/factions.json` 逐字节一致。内置卡包的规则哈希均为 `78dbcf182f990ad7f2e49247b704690613b5d08df7d012c6af77550b602a6a60`。以下批量对局在 1.4.0 运行。1.4.1 重新逐步校验了[334 份回放](#回放兼容性)。

每档各用 10 套内置卡组，两两配对得到 45 组。每组以相同种子交换座位，重复 36 轮。每步对照[独立的费用检查](../tool/credit_audit.dart)和[战场检查](../tool/field_audit.dart)，核对合法选项、实际扣费、反制预留、补给、位置、控制方、钳击、明牌和暗牌。

| 档位 | 局数 | 操作 | 出牌 | 推进与攻击 | 先手胜率 |
| --- | ---: | ---: | ---: | ---: | ---: |
| 新兵 | 3,240 | 182,580 | 50,162 | 75,104 | 64.7% |
| 军官 | 3,240 | 308,245 | 107,978 | 116,650 | 58.8% |
| 老兵 | 3,240 | 318,009 | 112,155 | 120,245 | 59.0% |
| 合计 | 9,720 | 808,834 | 270,295 | 311,999 | 60.8% |

- 共检查 8,720,499 个行动选项、138,675 个调用补给后的候选项。未发现超费出牌、余额低于 0 或余额与反制占用之和超过上限。先手在这些人机对局中胜率较高，实际玩家胜率仍需单独测量。
- 共检查 1,617,668 次玩家视角，包含 65,297 次隐蔽单位投影和 310,352 次明牌索引核对。两方视角都只能从明牌表中读到已公开的敌方手牌。交接、已知副本移位、反制区和条件效果见[情报与隐蔽用例](../test/core/signals_test.dart)。
- 结算情报 6,339 次、翻面 3,922 次、控制 913 次、士气伤害 1,979 次、抑制 4,022 次。每次结算后都检查队形连续且前线只有一个控制方。
- 另跑 1,000 局随机征召，共 93,182 步，校验 18,884 次无条件交火预览，逐局复核回放。按事件重算 2,978 次山地入场，其中 1,114 次产生加成。观察到 2,080 次增防后高于基础值的单位和 36 次免疫挡伤。

```sh
for level in cadet officer veteran
do
  dart run tool/balance.dart 36 "$level" --audit
done
dart run tool/check_drafts.dart 1000
```

## 发布版实测

[GitHub Pages](https://cards.wd-fz.org/) 的版本文件为 1.4.1，构建号 8。下载的内置卡包、WebAssembly 程序、启动页和模组存储脚本都与本地发行构建一致。[构建日志](https://github.com/wd-fz/LSCards/actions/runs/51889523085)对应提交 [ca941e0](https://github.com/wd-fz/LSCards/commit/ca941e0d9192c3a8b927bf09de7f00d110011cc131a18990da915ba07d1fef15)。

3 次 GitHub 构建生成的 `main.dart.js` 完全一致。与本地文件比较，两个构造函数、相应的原型定义和注册项的排列顺序不同。两份文件均为 4,447,465 字节。正式站点的 JavaScript 版本单独验证对局、构筑和回放。

- 代码格式检查通过，静态分析无问题。单独运行纯 Dart 测试 183 项，完整 Flutter 测试 296 项，后者包含前者。Chrome 浏览器测试 16 项，覆盖瞄准线、点按、拖牌、图片解码与文件选择。
- Linux 发行版编译成功，内置卡包一致。桌面端通过模组编辑、沙盒试牌、导出和恢复的集成测试。

### 工坊排序

第一次 Linux 集成测试中，保存后的两段效果顺序没有互换。复查 1280 × 720 窗口时，两个手柄都可点击。[工坊流程测试](../test/support/workshop_flow.dart)现在先让手势越过拖动阈值，再逐步经过第二行，等交换动画完成后检查第二行是否真的上移。复测通过，导出再导入的卡牌仍然先抽 1 张，再造成 3 点伤害，规则哈希保持一致。

### Linux 音效

最初两次[音效测试](../integration_test/audio_test.dart)在解除静音后超时。混音设备默认空闲约 500 毫秒便会自动停止，原测试没有单独控制这段时间。现在先订阅混音输出，静音检查期间保持测试设备运行，连续读满 4 块无声样本。重新启用声音后，攻击必须有输出。切换牌桌时恢复默认的空闲设置，显式停止设备，确认随后一次推进就能唤醒它。

3 次独立复测均通过。[虚拟声卡](../tool/test_audio.dart)前两次分别收到 385,024 和 491,520 字节，1.4.1 复测收到 458,752 字节。3 次最高振幅都是 0.2789。仅测试进程使用虚拟声卡。正式构建的音频实现和音效文件保持原样。

### 网页地址

当前入口为 [https://cards.wd-fz.org/](https://cards.wd-fz.org/)。从项目子目录切换到自定义域名后，旧的绝对路径使启动脚本请求返回 404。[发布流程](../.github/workflows/publish.yml)改为在打包后使用相对路径。用同一份发行文件从根目录、`/LSCards/` 和带查询参数的 `index.html` 分别启动，三次均能加载游戏和内置卡包。

GitHub 已为域名签发证书。当前集成无权切换 Pages 的强制 HTTPS 设置，修改请求返回 403。[页面](../web/index.html)在这个域名的 HTTP 地址下会跳到 HTTPS。实测经旧项目地址和带参数的 HTTP 地址进入，最终页面是 HTTPS，保留查询参数，浏览器允许使用剪贴板。建议直接使用 HTTPS 入口。旧域名的本机记录不会随重定向迁移，参见[备份说明](../README.md#存档与备份)。

### 浏览器实测

- Chromium 156 在正式站点使用 WebAssembly 版本，以点按和拖动完成 25 关的全部 79 步。第一关还用一次行动费不足的局面检查了重试。每关都在浏览器音频输出中采集到非静音样本。刷新后进度为 25 / 25。
- 在训练前保存了一场正式对战。通关后导入一局旧回放，从第 115 步接手乙方，攻击一次取胜。重试、退出后，回放仍停在原来的第 115 步，训练前的对战也能继续。
- 在正式站点用 390 × 844 和 844 × 390 的触屏模拟分别完成一关。竖屏第 1 关先点开详情，再拖到合法位置并取消，两次检查均为 5/5。再次拖动并松手才部署，剩 2/5，随后推进、攻击。横屏第 2 关用火炮射击。两种方向都检查了准星跟随手指、取消和松开后消失。
- Firefox 153 在无 WebGL 的环境中使用本地发行构建的 JavaScript 版本和 CPU 渲染。验证主国精英限 1 张，改为盟国时取消或确认移除，盟国筛选中精英不可用，切换到专属盟国后，特殊牌「深海鱼雷机」从 0/2 加到 1/2、2/2，随后加号不可用。核对了这张牌和「双龙突击坦克」的 WebP 图像解码。自动补齐后为 39 张可抽牌加 1 个总部。
- Chromium 使用 JavaScript 后备版本访问正式站点，导入并保存[听潮纵队](examples/listening-column.txt)和[雪岭截击](examples/bridge-intercept.txt)，核对每副的 12 张盟军牌以及四张同名普通牌。刷新后两副卡组都在。
- 同一浏览器导入[示范回放](replays/v1.4.0.txt)。从第 15 步接手乙方，点按断桥行动只打开详情。拖到守卫上后，指挥点从 4 变为 1。最近行动从下往上依次记载支付、打出指令、抑制、承受 1 点实际伤害和阵亡。返回原回放，仍为第 15 步，守卫仍有 1 防。

[![接手第 15 步，受伤守卫还有 1 防](images/replay-before.png)](images/replay-before.png)

[![第二次抑制后，守卫受到剩余的 1 点实际伤害并阵亡](images/replay-after.png)](images/replay-after.png)

### 网页拖动

[![准星停在己方支援线的插入位置](images/web-deployment.png)](images/web-deployment.png)

在同一台 Linux 主机上使用 Chromium 156.0.8078.79 和 SwiftShader 软件渲染，通过本地 HTTP 服务交替加载同一份 1.4.1 WebAssembly 发行构建。两组只有 [aim.js](../web/aim.js) 不同。对照组将脚本替换为空注释，模拟脚本不可用时的 Flutter 绘制路径。另一组使用随包的 SVG 瞄准线。窗口均为 1280 × 800，每组 3 轮，每轮新建浏览器上下文。下表列出各项的中位数。

| 第 1 关「破浪出击」 | Flutter 后备绘制 | 独立瞄准线 |
| --- | ---: | ---: |
| 首帧出现 600 毫秒后，资源传输量合计 | 20,714,889 字节 | 20,717,369 字节 |
| 快速扫过手牌 84 次移动的帧间隔 P95 | 17 ms | 17 ms |
| 从手牌拖到支援线，14 次移动耗时 | 5,354 ms | 3,687 ms |
| 从开始拖动到部署完成的帧间隔 P95 | 333 ms | 383 ms |
| 同一期间帧间隔超过 50 ms 的占比 | 35.5% | 29.1% |

用 Playwright 1.62 从手牌上的 (580, 709) 拖至左侧空位 (108, 477)，停留 250 毫秒后松开，再观察约 1 秒。以上 6 轮坦克均部署成功，指挥点从 5 降到 2。用 `requestAnimationFrame` 记录相邻帧的间隔，每轮取由小到大排列后第 95 百分位的值。

这台软件渲染主机上，14 次鼠标移动的耗时中位数缩短约 31%。超过 50 毫秒的间隔占比下降 6.4 个百分点。包含起手与落地动画时，整段 P95 反而增加了 50 毫秒。慢帧仍然存在，实际设备上需要单独测量。

随后另开 6 轮，单独测持续瞄准。先用 3 次移动把手牌拖至总部左边，等 1.25 秒。在同一个合法空隙内往返于 (320, 475) 和 (85, 475)，重复 3 遍，共 48 次移动。只记录移动阶段，最后松开并检查余额。这 6 轮也都正常部署。

| 持续瞄准 | Flutter 后备绘制 | 独立瞄准线 |
| --- | ---: | ---: |
| 48 次移动耗时中位数 | 11,645 ms | 879 ms |
| 帧间隔 P95，逐轮 | 233、267、267 ms | 17、17、17 ms |
| 帧间隔超过 50 ms 的占比中位数 | 41.0% | 0.0% |

新卡框使用 5:7 的宽高比。首次回归时，两次坐标变换得出的起点相差约 5.68 × 10⁻¹⁴ 个逻辑像素，终点相同。改用 Flutter 的 `offsetMoreOrLessEquals` 检查两端坐标，容差为 10⁻¹⁰ 个逻辑像素。仍要求只提交一次行动，且落点、目标和扣费完全匹配。

在 Firefox 153 中启用瞄准线，在 Chromium 156 中模拟脚本不可用，分别完成第 1 关。两组都先点按查看，再拖出战场松手，余额仍有 5 点。再次按下后只发送一次鼠标移动事件就松手，两组都成功部署。接着推进并攻击，均以 3 步通关。

[拖动测试](../test/widgets/aim_guide_test.dart)检查点按查看、快速松手、双指操作、非法落点、取消、调整窗口和二次选取部署目标。新图层只接收坐标。准星离开战场时仍跟随指针，松开即消失，非法落点不扣费。

### 模组与存档

- 在正式站点的[卡框与插画模板](CONTENT.md#导出卡框和插画)中，分别导出单位和指令的 1100 × 1540 空白卡框。两张 PNG 的中间画幅宽 1000、高 1400，从上边缘向下 65% 和 55% 为插画区。检查了绿幕上下边缘、角落灰底和单位行动费标记。独立插画为 1200 × 900。修改卡框提示词，切换到插画再切回，复制结果仍与修改后相同。模组原有的 22 张牌不变。
- 在正式站点导入海角防线和配套的[海崖驰援](examples/cape-defense.txt)。确认盟国有 12 张牌，海崖救援队有 2 张。点开详情核对「山地」和总部增防，保存后刷新页面，使用该卡组开局并完成换牌。
- 在正式站点新建模组，添加专属盟国「岛屿巡逻队」和特殊牌「雾海突击队」。稀有度菜单仅有普通、限定、特殊。核对导出的 22 张牌及阵营定义，专属盟国没有总部或精英牌。导入同一文件成为副本后，两份模组可分别开局存档。删除副本，启用原模组后仍能继续原来的对局。
- 在正式站点，将[侦听中队](examples/signal-team.lscard)导入海角防线。检查编号冲突不会覆盖原牌，点按只看详情。拖入沙盒选定目标后，指挥点从 99 降至 97，显示 2 张对方手牌，接管目标。保存并导出共 23 张牌的模组。

### Android 测试包

[发布页](https://github.com/wd-fz/LSCards/releases/tag/test-51889523085-1) · [LSCards-test.apk](https://github.com/wd-fz/LSCards/releases/download/test-51889523085-1/LSCards-test.apk) · [SHA256SUMS.txt](https://github.com/wd-fz/LSCards/releases/download/test-51889523085-1/SHA256SUMS.txt)

| 项目 | 下载后的验证结果 |
| --- | --- |
| 包名与版本 | `org.wdfz.lscards`，1.4.1，版本号 8 |
| 文件大小 | 77,341,883 字节 |
| SHA-256 | `8d0105829bfc27da4c910ecf68437972e1bd00debdad2a0a711e2e6febc58231` |
| 最低与目标 Android API | 24 和 36 |
| 架构 | armeabi-v7a、arm64-v8a、x86_64 均包含 Flutter、游戏逻辑和 SoLoud 动态库 |
| 内置卡库 | APK 内卡库、Pages 公开卡库与仓库文件一致，均为 7,284,475 字节 |

已核对 GitHub 发布资产的文件摘要、本地下载文件和随包校验清单。完整性检查与 `apksigner verify` 均通过。1.4.1 的测试证书与 1.4.0、1.3.1 都不同，无法直接覆盖安装。卸载前请先[备份可导出的内容](../README.md#存档与备份)。

1.4.1 首次推送时，APK 编译和验签通过，创建预发布遇到 HTTP 403。重新发布前加入了已验签文件的独立备份。上面的发布页对应[成功的工作流](https://github.com/wd-fz/LSCards/actions/runs/51889523085)。

#### Android 11 实测

在 360 × 640、API 30 的 x86_64 模拟器上安装 1.4.1，读回的 APK 与发布页文件的 SHA-256 相同。第 25 关点手牌查看详情，关闭后与起手截图逐字节相同。第一张指令结算后，灯塔守卫只剩 1 防。[行动记录](images/android11-log.png)显示两次实际伤害依次为 3 点和 1 点。随后用剩余的 2 点推进并攻击，4 步完成训练。下图是第二次出牌的三个时刻。

<p>
  <a href="images/android11-suppress.png"><img src="images/android11-suppress.png" alt="第二次抑制字样出现，灯塔守卫的盾牌仍显示 1" width="216"></a>
  <a href="images/android11-final-hit.png"><img src="images/android11-final-hit.png" alt="结算余下的 1 点实际伤害" width="216"></a>
  <a href="images/android11-cleared.png"><img src="images/android11-cleared.png" alt="盾牌显示 0，开始阵亡动画" width="216"></a>
</p>

#### Android 7.0 实测

在 540 × 960、API 24 的 x86_64 模拟器中新装发布页下载的 APK。软件模拟时 Android 的系统界面一度无响应。日志中 `com.android.systemui` 的超时从启动游戏前就有记录。等待系统恢复后继续测试。

从设备读回已安装的 `base.apk`，SHA-256 与上表相同。进入第 25 关「断桥追击」后，点手牌打开详情，再拖动出牌。

| 操作 | 剩余指挥点 | 灯塔守卫 |
| --- | ---: | --- |
| 点「断桥行动」后关闭详情 | 8 / 8 | 4 防，有守护 |
| 拖出第一张指令 | 5 / 8 | 1 防，守护消失，详情显示已抑制、当前 2/1、基础 2/4 |
| 拖出第二张指令 | 2 / 8 | 再次被抑制，随后承受最后 1 点实际伤害，阵亡。前线变为待占领 |

行动记录将最新事件放在上方。下图从下往上读，第二次抑制后只扣了 1 防。再拖动岩猫侦察车推进和攻击，各消耗 1 点指挥点，共 4 步完成本关。返回列表时本关显示「最佳 4 步」。用 `am start -S -W` 重新启动应用，等待命令超时后新进程进入主菜单。再次打开训练列表，进度仍为 1 / 25，第 25 关仍标为「最佳 4 步」。两台设备均为软件模拟，未测试实体手机。

<p>
  <a href="images/android7-wounded.png"><img src="images/android7-wounded.png" alt="Android 7 上已抑制的灯塔守卫仍是 1 防" width="230"></a>
  <a href="images/android7-log.png"><img src="images/android7-log.png" alt="连续两次抑制的行动记录，分别结算 3 和 1 点实际伤害" width="230"></a>
  <a href="images/android7-training.png"><img src="images/android7-training.png" alt="Android 7 上断桥追击训练完成，共 4 步" width="230"></a>
</p>

## 回放兼容性

[命令行验证器](../tool/verify.dart)逐步重放 233 份旧版本记录，涵盖 3 个对战规则修订，合计 22,611 步。另用 1.4.0 的[模拟工具](../tool/simulate.dart)生成 100 份完整对局，共 10,168 步。加上 1.4.0 的 104 步示范回放，合计 334 份文件，32,883 步，均通过校验。不同存档可能采用相同种子和开局。

还在正式站点分别使用 WebAssembly 和 JavaScript 验证了同一组 16 份回放，共 1,617 步，14 种结局摘要。每组包含页面提供的示范回放，再从同版模拟结果中按步数取最短、中位和最长各一份。两种网页版本均可导入原始 JSON 和压缩回放码，跳至结局后显示胜负，步数与原文件一致。另将示范回放的结局摘要替换为另一局的摘要，两种版本都拒绝打开，未写入本机战绩。

### 网页跨版本续局

在本地将 1.3.1、1.4.0、1.4.1 的发行构建依次挂到同一个地址。浏览器、协议、主机和端口都保持不变，跨域名的本地数据需[另行导出](../README.md#存档与备份)。

1. 在 1.3.1 完成「破浪出击」并保存一副含总部的 40 张卡组。在正式对局完成双方换牌，记下起手后保存离开。
2. 切换到 1.4.0。已通关数由 1 / 20 显示为 1 / 25，构筑器保留 39 张可抽牌。战场恢复后的手牌依次为灯船医疗队、岬角传令兵、封锁浅滩、加固海堤，与旧局相同。第二次轮到甲方时抽到海上烟幕，保存离开。
3. 切换到 1.4.1。打开战场后为 2/2 指挥点，5 张手牌的名称和顺序一致。再次保存、刷新、恢复后仍一致，战术训练为 1 / 25。

旧的检查脚本在新卡面上找不到牌名。更新后，脚本从己方支援线下方读取手牌数量，按两种版式分别核对己方手牌。检查浏览器本地数据，1.3.1 的卡组和原始对局记录均未被覆盖。1.4.0 存档的起始卡组、前两次操作与旧版相同。第 3 步开始前的局面摘要与旧存档最终摘要一致。1.4.1 可以直接读取 1.4.0 的完整存档。

## 旧版费用记录

### 导入对比回放

可在浏览器打开 [1.1.1 旧局](replays/v1.1.1.txt) 或 [1.2.0 新局](replays/v1.2.0.txt)，复制文件中的整行回放码。游戏内选「战斗记录 → 导入回放 → 粘贴 → 确认」，切到乙方视角，点六次「下一步」。回放均为内置人机对局，使用种子 12345。

| 步骤 | 旧局，96 步 | 新局，147 步 |
| --- | --- | --- |
| 第 5 步 | 乙方 1/1，手中有铁丝网和山口卫队 | 乙方 1/1，同样有这两张牌 |
| 第 6 步 | 满额调用补给后为 2/1 | 激活铁丝网，余额 0/1，山口卫队留在手中 |
| 第 7 步 | 部署 2 费山口卫队 | 结束回合 |

在旧局第 6 步点「接手此步」并接手乙方，可复核 1/1 的新上限。点山口卫队只能查看详情，手牌数量仍为 5。

在源码根目录也可以校验两份回放。验证器会依次检查卡包和每一步结算，最后显示两局合计 243 步。

```sh
dart run tool/verify.dart assets/harbor.kpack docs/replays/v1.1.1.txt docs/replays/v1.2.0.txt
```

## 最初七个里程碑

每个提交链接都可查看该阶段的文件清单和改动。表中保留当时两条命令的末行输出，后续版本的测试见[发布版实测](#发布版实测)。

| 阶段与文件清单 | 新增 | 修改 | `dart test` | `flutter analyze` |
| --- | ---: | ---: | --- | --- |
| [M1 工程、模型与传输接口](https://github.com/wd-fz/LSCards/commit/7d3ef10bb1753eadd38fd4aa08faa36e90ab0e022d2435564847e414c00f3380) | 145 | 0 | `00:00 +7: All tests passed!` | `No issues found! (ran in 4.2s)` |
| [M2 确定性引擎与效果树](https://github.com/wd-fz/LSCards/commit/3f62ed47fe9a9b90d4a7e2afb0f36456f8db048a4a096d0c0b9d5072401b3cef) | 9 | 1 | `00:00 +26: All tests passed!` | `No issues found! (ran in 0.4s)` |
| [M3 资源包与体检器](https://github.com/wd-fz/LSCards/commit/ebcd98893452beafb148ba7e9825e218a312b4f693c4f91ea09148ade4cb7691) | 11 | 1 | `00:01 +33: All tests passed!` | `No issues found! (ran in 0.5s)` |
| [M4 构筑、热座与陪练](https://github.com/wd-fz/LSCards/commit/f91e68aefc92d47944c2e30e4bbd9bb2892ba65f1ecbac7a86e3334247816fea) | 13 | 10 | `00:01 +44: All tests passed!` | `No issues found! (ran in 1.0s)` |
| [M5 战场与动画](https://github.com/wd-fz/LSCards/commit/9a1ca48179ba41ed973838aed9e1dfbac908f08a3b8abc930ffc3c3609205213) | 38 | 57 | `00:01 +47: All tests passed!` | `No issues found! (ran in 1.1s)` |
| [M6 工坊与沙盒](https://github.com/wd-fz/LSCards/commit/ff6bd0b9e594ac90af60a7b22c1cd671aa643b8b55084ed6f17124255af6bbb1) | 25 | 16 | `00:03 +50: All tests passed!` | `No issues found! (ran in 2.0s)` |
| [M7 回归与架构文档](https://github.com/wd-fz/LSCards/commit/5a0678b81a877e9a43f35fef5788e2a8463001a86006f6ca65ada342b08f2410) | 12 | 12 | `00:03 +57: All tests passed!` | `No issues found! (ran in 1.8s)` |
