# LSCards 部署与验证 · 1.20.0

生产入口为 [GitHub Pages](https://cards.wd-fz.org/) 和 [房间服务探活](https://lscards-api.wd-fz.org/health)。原生客户端内置局域网服务器，不需要部署本地服务。公网房间连接 Cloudflare Worker。官方模组目录与文件使用单独的静态 Pages 项目，仅在浏览仓库或下载时访问。

## 首次配置

1. 在 Cloudflare **Free** 账户中确认 `wd-fz.org` 是已激活的区域，并已开通 Workers Free。不要升级到付费套餐。确保 `lscards-api.wd-fz.org` 可用，若有冲突，先查明已有记录用途。此仓库的部署不会删除已有 DNS 记录来让路。
2. 创建仅限目标账户和该区域的 API Token。需要 Workers Scripts 的编辑权限、读取目标账户及区域的权限、管理目标区域 Workers 路由和 Custom Domain 所需的权限。可从 Cloudflare 的 Edit Cloudflare Workers 模板起步，收窄到实际账户和域名。不要使用全局 API Key。GitHub 托管运行器的出口 IP 可能变化。
3. 打开 [GitHub 仓库的 Actions Secrets](https://github.com/wd-fz/LSCards/settings/secrets/actions)，配置下表中的 **Repository secrets**。不要将值放入配置文件、应用资源、构建参数、Issue 或工作流日志。
4. 在 GitHub Pages 设置中选择 **GitHub Actions** 作为来源，前端域名保留 `cards.wd-fz.org` 和强制 HTTPS。在 Actions 中允许部署 Pages、签发部署身份令牌和创建正式 Release。工作流使用 GitHub 自动提供的 `github.token` 发布资产。
5. 在 `main` 运行 [Publish LSCards](https://github.com/wd-fz/LSCards/actions/workflows/publish.yml)。后续推送涉及客户端、资源、Worker 或发布流程时也会触发。仅文档更新不触发发布。需要只更新服务端和网页时，在最后一个提交标题中包含 `[skip apk]`。

| Secret 名称 | 值 |
| --- | --- |
| `CLOUDFLARE_ACCOUNT_ID` | 目标 Cloudflare 账户 ID，非区域 ID |
| `CLOUDFLARE_API_TOKEN` | 上述有限权限令牌 |
| `ANDROID_KEYSTORE_BASE64` | 正式 JKS 文件的 Base64 编码 |
| `ANDROID_KEYSTORE_PASSWORD` | 密钥库密码 |
| `ANDROID_KEY_ALIAS` | 签名密钥别名 |
| `ANDROID_KEY_PASSWORD` | 签名密钥密码 |

前两项只用于 Cloudflare。后四项只注入 Android 正式签名步骤。工作流用仅构建用户可读的临时目录还原 JKS，退出时清理。密钥库和密码需要另行安全保管，后续同包名覆盖安装需要同一把密钥。Android 正式构建要保留 Flutter 默认的依赖刷新，确保测试用插件不会留在 Java 注册表中。本地执行 `flutter build apk --release --target-platform=android-arm64` 时设置 `ANDROID_KEYSTORE_PATH` 指向本机密钥库，并通过环境提供表中两个 Android 密码和别名。缺少签名配置时 release 构建会失败。Android 设备需支持 `arm64-v8a`。

### 资源与费用边界

- [Wrangler 配置](../worker/wrangler.jsonc) 将 `lscards-room` 的 `ROOMS` 绑定到 `GameRoom`。迁移 `v1` 使用 `new_sqlite_classes`。每个邀请码摘要通过 `idFromName` 定位唯一对象。新房间按需初始化表。
- `routes[].custom_domain = true` 让 Wrangler 绑定精确主机名、DNS 和证书。不手动指向 `workers.dev`，不需要路径通配符。`workers_dev`、预览 URL 和可观测性日志均关闭。此域名只提供房间 API，不会接管 GitHub Pages。
- 项目不需要独立服务器、中转信令、KV、D1、R2 或 Tunnel。工作流没有开通或升级套餐的步骤。Free 配额由账户内所有应用共享，达到限制可能出现拒绝请求或暂时不能写入。用量及计费选择仍由账户所有者在 Cloudflare 管理台核对。
- 房间通过 WebSocket Hibernation API 接收连接。心跳自动响应，不定时轮询数据库。连接身份、令牌桶、握手进度和待确认提议使用 socket attachment。一次确认只向 `moves` 追加一行，整份操作日志只在重连或主动同步时读取。大厅、首局面和再战票写在 `lobby` 的单行记录里。没有逐帧或逐秒写入。
- 每房间至多 8 条连接，包括尚未认证的连接。12 秒内未登录会被关闭。入口在每个隔离实例中限制同一 IP 的突发升级，连接本身限制突发 32 帧、每秒恢复 8 帧。限速不需要持久化 IP。两小时无有效状态变更后由 alarm 清理，终局主动离开或房主解散时立即关闭房间。

参考 [Custom Domains](https://developers.cloudflare.com/workers/configuration/routing/custom-domains/)、[WebSocket 休眠](https://developers.cloudflare.com/durable-objects/best-practices/websockets/)、[SQLite 存储](https://developers.cloudflare.com/durable-objects/api/sqlite-storage-api/) 和 [Free 配额](https://developers.cloudflare.com/durable-objects/platform/pricing/)。

## 发布顺序

[工作流定义](../.github/workflows/publish.yml) 仅在主分支发布。来自 PR 的验证作业没有 Cloudflare 凭据。次序如下。

1. 安装锁定的 Flutter 和 Node 依赖，执行 Flutter 静态分析、TypeScript 类型检查、Wrangler 本地打包、Miniflare 真实 WebSocket 测试、Dart 核心测试及界面回归。重建并验证示例模组，核对示例单卡、规则文本和预组卡组码。离线验收会添加两个临时网络命名空间和一对虚拟网卡，两个命名空间只有直连路由。
2. 构建 Flutter Web Wasm 和 JavaScript 回退包，检查本地渲染器、卡包和相对路径。用临时证书在回环接口启动测试环境，Chromium 加载发布包并与原生 Dart 进程通过 WSS 对战，分别验证 Wasm 和回退版。两端还要通过[规则导入、试算、撤回、保存与导出检查](../test/browser/rules.py)。另用[积木编程测试](../test/browser/blocks.py)验证编写、切换窄屏、保存及导出，用[连续出牌测试](../test/browser/initiative.py)验证亮牌期间仍可操作，用[战斗测试](../test/browser/battle_audio.py)检查末击画面、音频和浏览器绘图层不可用时的回退。生产构建中没有测试证书、测试地址或关闭证书校验的代码。
3. Android 只构建 `arm64-v8a`。用 [verify_android.py](../tool/verify_android.py) 检查 APK 的原生库目录、Flutter 运行库、应用 AOT 库及所有原生库的 ELF 架构。验签后生成 `SHA256SUMS.txt`，并保留 7 天 Actions 构建产物。使用 `apksigner` 指定正式密钥签发最终安装包并验签，把 APK 内的签名证书转成 DER，逐字节比对密钥库导出的公钥证书，核对包名 `org.wd_fz.lscards`。应用名为 LSCards，旧包可独立保留，无数据迁移。
4. 兼容性和 Web 测试通过后，比较推送前后 `worker/` 的 Git 目录对象。只有目录发生变化、首次部署或手动运行发布工作流时，才从 `worker/` 执行 `wrangler deploy`。Wrangler 负责 Worker、类迁移及 Custom Domain。部署日志只暂存于运行器，错误按权限、域名或部署失败分类。客户端单独更新仍须通过公网 WSS 实测。
5. 等待 HTTPS 证书就绪，检查 `/health` 后，通过真实域名创建临时公网房间，运行内置卡包和自定义模组双端对局。全部成功后才部署 Pages 产物。缺少密钥、域名未就绪或真实 WSS 验证失败都会阻止客户端发布。临时构建产物和公开 Release 的用途不同。
6. Pages 部署后，再由独立运行器确认线上版本，使用系统证书信任链加载正式站点，分别用 Wasm 和 JavaScript 客户端与原生端完成 WSS 对战、刷新重连和再战。该步骤不接触部署凭据。
7. 正式站实测与 Android 签名校验都通过后，发布任务从 `pubspec.yaml` 读取版本号。例如 `1.18.0+32` 生成 GitHub 正式版 `v1.18.0`，设为 Latest，附上 `LSCards-arm64-v8a.apk` 和 `SHA256SUMS.txt`。采用 `docs/releases/v1.18.0.md` 中的说明。历史 Release 及资源保留。新版本需同时更新 `pubspec.yaml` 和 `lib/version.dart`。

### 独立发布模组

[LSCards-Mods](https://github.com/wd-fz/LSCards-Mods) 独立验证并发布 [catalog.json](https://cards-mods.wd-fz.org/catalog.json)、截图及在架模组的历史版本。经审核的 PR 合并到 `main` 后，GitHub Actions 自动签署目录。另一个运行器从同一提交重建目录，通过 OpenSSL 与正式客户端验签后才会部署。普通模组只需在模组仓库提交更新。

签名配置只放在 **LSCards-Mods** 的 `production` 环境。它仅允许 `main` 分支使用，环境 Secrets 为 `MOD_SIGNING_KEY_PEM`（已加密的 PKCS#8 PEM 全文）和 `MOD_SIGNING_KEY_PASSWORD`。维护者分开保管离线备份与密码。请勿将这两个值添加到游戏仓库。模组的部署任务使用模组仓库的 `CLOUDFLARE_API_TOKEN` 和 `CLOUDFLARE_ACCOUNT_ID`，令牌只需对应账户的 Pages 编辑权限。

在 Pages 项目 `lscards-mods` 的自定义域名中关联 `cards-mods.wd-fz.org`。使用 Cloudflare DNS 时，核对 `cards-mods` 的代理 CNAME 指向 `lscards-mods.pages.dev`，等域名和 TLS 验证生效。此域名无需 Worker 路由。GitHub Pages 仅发布基础牌库。CI 会核对 Web、APK 的包清单及旧模组下载路径的下架状态。`lscards-api.wd-fz.org` 仍由 Wrangler 的 Worker Custom Domain 管理。发布流程和诊断方法见[官方模组文档](OFFICIAL_MODS.md)。

可在独立模组仓库运行 `python3 tools/check_site.py dist`，将本机已验签的发布产物与两个域名逐个对照。首次上传时如果有边缘节点暂时找不到新文件，检查会有限重试。若字节数、摘要、缓存或跨域头不一致，应排查发布文件与响应头，禁止跳过检查。

### 房间服务版本兼容

修改 Durable Object 类时保留已部署的迁移标签，新增迁移使用新标签。变更消息结构时保持已发行客户端兼容，破坏性变化要单独提升房间协议版本。不要为更新服务端重写历史回放。

### 用已发布的 APK 复测正式网页

在 Actions 打开 [Android and Pages cross-play](https://github.com/wd-fz/LSCards/actions/workflows/android-crossplay.yml)，选择 `Run workflow`，填写正式版本标签，例如 `v1.19.1`。也可把对应的 Release 标签存入环境变量 `TAG`，从仓库目录运行以下命令。

```sh
gh workflow run android-crossplay.yml --ref main -f release="$TAG"
```

[验收工作流](../.github/workflows/android-crossplay.yml) 只需读取仓库内容，不使用 Cloudflare 密钥或发布权限。它先核对正式发布状态、SHA-256、APK 签名、arm64-v8a 原生库、包名和 Pages 的版本号、构建号。随后在全新的 Android 模拟器上检查 ARM64 支持，通过原生桥运行正式包，并核对安装后选用的 ABI。默认用 Android 15，也可指定 `-f android_api=34` 使用 Android 14。测试会从无障碍树查找控件并模拟触控，与 Chromium 中的正式网页联机。构建号 26 验证计数模板和规则文本。从构建号 27 起，在同一台模拟器打开高级编辑器，向空白脚本输入 `on deploy {trace(4);}`，确认编译通过后，依次试算出牌和结束回合。从构建号 28 起还会在积木画布打开整数插槽、确认数值、往返切换代码和积木。从构建号 32 起，另从官方仓库安装「中国与日本」，在模拟器中断网冷启动，再恢复网络与下载相同版本的网页对战，检查重连和结局。邀请码只在测试进程内传递。使用 Android 15 还会选择历史版、更新、回退、再次切换。测试不会上传界面转储或用户存档。

查看 [1.18.2 发布与存档恢复](VALIDATION.md#1182-模组按需安装) 和 [1.18.0 版本更新与跨端联机](VALIDATION.md#正式-apk-与网页)。早期回归见[1.16.0 验证记录](VALIDATION.md#1160-卡牌编程词条库与最后一击)，其中包括 [Android 14](https://github.com/wd-fz/LSCards/actions/runs/52356254664/job/161936389746) 和 [Android 15](https://github.com/wd-fz/LSCards/actions/runs/52356247179/job/161936359416) 的完整联机与编辑器验收步骤。

### Android 游戏分类与全屏

安装包在清单中声明 `android:appCategory="game"` 和旧系统使用的 `android:isGame="true"`。这两个字段供 Android 识别应用类别，应用商店的分类需要单独设置。启动主题和日夜常规主题都启用全屏。Android 11 及以上由 `WindowInsetsController` 隐藏系统栏，旧系统使用沉浸式粘性模式。边缘滑动可以临时唤出系统栏，回到游戏或收起软键盘后恢复全屏。

跨端验收先用 `aapt2` 检查 APK 清单，再在模拟器中对照应用窗口边界、屏幕尺寸和系统栏可见性。联机测试让后手先确认，验证另一端无需等候就能选牌，并在两条换牌都提交后开始战斗。

### 重新生成图标

[图标脚本](../tool/build_icons.mjs) 用同一组路径生成 Android 矢量资源、网页 SVG 和其他平台需要的图标。改动图形后，在安装了 Node.js、Inkscape 和 ImageMagick 的环境中执行 `node tool/build_icons.mjs`。生成物随源码提交，常规构建无需安装绘图工具。安卓启动窗口直接引用矢量前景。API 26 起系统使用自适应图标，API 33 起还可使用单色主题图层。

## 本地复现

使用 Flutter 3.50.4、Node.js 24、Linux 和 Chromium。仅本地开发和测试时无需 Cloudflare 登录。命令从仓库根目录运行。

```sh
flutter pub get --enforce-lockfile
flutter analyze --no-pub
npm ci --prefix worker --ignore-scripts --no-audit --no-fund
npm test --prefix worker
tool/with_worker.sh dart test -r expanded -j 2
tool/test_lan_offline.sh
flutter test --no-pub test/widgets
flutter test --no-pub -d linux integration_test/friends_test.dart
```

`tool/with_worker.sh` 只在本机启用 Wrangler local，使用临时状态目录。端口默认 `8787`，可通过 `WORKER_PORT` 调整。若需交互调试，单独运行 `npm run dev --prefix worker`。网页发布包只连接固定公网域名，不能通过网页输入开发机或内网地址。

最后一条命令需要 Linux 桌面，持续集成或无显示器的开发机可用 `xvfb-run -a` 运行。测试在内存存档中打开原生房主界面，另一个客户端经 UDP 找房并通过 WebSocket 加入。经过换牌、重连、认输、自动回房、更换卡组、再战和战绩检查后，验证房间已从搜索结果移除。

离线脚本需要 `iproute2` 和 `util-linux`，优先使用无特权用户命名空间，内核禁用它时需要能运行 `sudo -n unshare -n` 的隔离测试机。脚本不会修改宿主机的默认路由或防火墙。两端是独立的原生进程，分别在两个虚拟网络中运行。两端的路由表中都只有直连子网。测试中还设置了无法访问的系统代理，确认局域网不依赖代理。

本地 Worker 测试会在真实连接上分别丢弃确认前的提议和已经提交的回执，注入重复回执、损坏的快照和错误座位。还会让两个客户端只依据各自可见的行动打完一整局，逐步对比状态哈希并核对终局回放。

```sh
flutter build web --no-pub --wasm --release --no-web-resources-cdn
sed -i 's|<base href="/">|<base href="./">|' build/web/index.html
test "$(git ls-files -- '*.kpack')" = assets/harbor.kpack
dart tool/test_archives.dart
python3 tool/offline_web.py
node --check build/web/lscards-offline.js
python3 -m venv /tmp/lscards-qa
/tmp/lscards-qa/bin/pip install playwright==1.62.0
tool/with_worker.sh /tmp/lscards-qa/bin/python tool/test_web_pair.py
tool/with_worker.sh /tmp/lscards-qa/bin/python test/browser/custom_room.py
tool/with_worker.sh /tmp/lscards-qa/bin/python test/browser/custom_room.py --buoy
dart tool/script_reference.dart --check
dart tool/example_script.dart
dart tool/verify.dart build/examples/relay.kpack
/tmp/lscards-qa/bin/python test/browser/scripts.py
/tmp/lscards-qa/bin/python test/browser/blocks.py
/tmp/lscards-qa/bin/python test/browser/initiative.py
/tmp/lscards-qa/bin/python test/browser/battle_audio.py --rounds 3
/tmp/lscards-qa/bin/python test/browser/battle_audio.py --fallback
/tmp/lscards-qa/bin/python test/browser/battle_audio.py --draw-failure
tool/with_worker.sh /tmp/lscards-qa/bin/python test/browser/custom_room.py --relay
/tmp/lscards-qa/bin/python test/browser/official_store.py
tool/with_worker.sh /tmp/lscards-qa/bin/python test/browser/custom_room.py --relay --official
tool/with_worker.sh /tmp/lscards-qa/bin/python test/browser/custom_room.py --buoy --multi
tool/with_worker.sh /tmp/lscards-qa/bin/python test/browser/official_versions.py
/tmp/lscards-qa/bin/python test/browser/rules.py
tool/with_worker.sh /tmp/lscards-qa/bin/python test/browser/opening_resume.py
/tmp/lscards-qa/bin/python test/browser/faction_icon.py
```

本地运行 `official_versions.py` 时，使用历史签名目录、固定提交中的「夜航信标」和本地房间服务。设置 `LSCARDS_PUBLISHED=1` 时会使用正式网页、签名目录和临时公网房间，先验证「中国与日本」1.1.0 与 1.0.0 规则不同时拒绝加入，再切回 1.1.0 打出新版日本单位。另一局使用 1.0.1 和 1.0.0，校验不同文件能共享旧规则与原卡组。两局都要比对动作序号、重连状态和胜负。

若有 1.17.2 或 1.17.3 的完整 Web 构建，可执行 `/tmp/lscards-qa/bin/python test/browser/official_upgrade.py /path/to/1.17.2/build/web`。脚本分别在两种渲染器创建临时配置，录入真实卡组、训练成绩、战绩和续局，替换同源网页文件，验证无预装包的启动和工坊恢复提示，从签名目录安装合包后断网继续原对局。在 1.17.3 上也会下载单国副本并比对它的安装记录。原构建和玩家数据保持原样。

`external_mod.py` 检查 Wasm 和 JavaScript 两端的签名安装、离线追加个人模组、重新加载组合与逐项停用。`custom_room.py --buoy --multi` 在两端反向启用信号群岛和夜航信标，校验重连、对局哈希和战绩。示例包来自固定测试快照，无需把它们加入发布目录。

`custom_room.py` 让两个独立浏览器会话从模组工坊导入示例包和联合卡组，检查规则不一致时的拒绝、恢复房间和独立战绩。加上 `--buoy` 后双方改用「夜航信标」并分别出牌。`--relay` 运行信号群岛，检查跨端出牌、重连、双方状态哈希和总部被击毁到回房间的显示顺序。本地运行 `--relay --official` 时，从测试用的历史签名目录安装「信号群岛」，再按同样的流程验收。`scripts.py` 在两种网页构建中编写、试算、导出再导入脚本，创建共享词条，重载后检查卡包内容。`rules.py` 检查模板、无效参数、规则文本、撤回、重做、试算和导出。`faction_icon.py` 在两个渲染器中上传阵营图标、检查导出的 PNG、重载后直接保存新卡，也可追加 `--published` 对正式站执行。需要验证同站点升级时，传入已构建的 1.4.1 网页目录。脚本在临时目录中切换静态资源，旧构建和开发者个人浏览器数据均保持原样。

```sh
tool/with_worker.sh /tmp/lscards-qa/bin/python test/browser/upgrade.py /path/to/1.4.1/build/web
```

浏览器脚本还需要 Python 3.11 及以上版本、OpenSSL 与系统安装的 Chromium 或 Chrome。可设置 `CHROME_EXECUTABLE`。脚本仅在自己的临时浏览器进程里将测试域名映射到回环接口，使用专用证书公钥指纹。结束后删除临时目录。生产客户端测试使用系统信任链。

### 发布后验收

[桌面验收](../.github/workflows/desktop-mods.yml) 使用 GitHub 标准运行器分别编译原生 Linux、Windows 和 macOS 应用。此工作流只手动运行，只读仓库，不使用发布密钥。可从 Actions 页面运行，或执行 `gh workflow run desktop-mods.yml --ref main`。

本机可执行下面的命令。Windows 和 macOS 分别将设备名换为 `windows` 和 `macos`。无显示器的 Linux 环境可在命令前添加 `xvfb-run -a`。

```sh
flutter test --no-pub -d linux integration_test/official_live_test.dart integration_test/workshop_test.dart
```

第一项测试需要联网访问正式模组站，从工坊下载安装历史包，写入官方版本和个人副本。随后用新的本地仓库实例验证文件。第二项检查已有工坊的制卡、沙盒试牌、导出、导入及恢复。两项测试都使用单独的临时目录，结束后自动清除，保留玩家数据。

```sh
curl -fsS https://lscards-api.wd-fz.org/health
LSCARDS_WORKER=wss://lscards-api.wd-fz.org dart test -r expanded test/core/friends_test.dart --name 'real Worker|^Worker 词条脚本发报'
LSCARDS_PUBLISHED=1 /tmp/lscards-qa/bin/python tool/test_web_pair.py
LSCARDS_PUBLISHED=1 /tmp/lscards-qa/bin/python test/browser/custom_room.py
LSCARDS_PUBLISHED=1 /tmp/lscards-qa/bin/python test/browser/custom_room.py --buoy
/tmp/lscards-qa/bin/python test/browser/scripts.py --published
/tmp/lscards-qa/bin/python test/browser/blocks.py --published
/tmp/lscards-qa/bin/python test/browser/initiative.py --published
/tmp/lscards-qa/bin/python test/browser/battle_audio.py --published --rounds 3
LSCARDS_PUBLISHED=1 /tmp/lscards-qa/bin/python test/browser/custom_room.py --relay
/tmp/lscards-qa/bin/python test/browser/official_store.py --published
LSCARDS_PUBLISHED=1 /tmp/lscards-qa/bin/python test/browser/official_versions.py
/tmp/lscards-qa/bin/python test/browser/rules.py --published
LSCARDS_PUBLISHED=1 /tmp/lscards-qa/bin/python test/browser/opening_resume.py
```

`battle_audio.py --published --rounds 3` 在正式站的两种客户端分别进入「越过哨线」三次，用岬角岸炮攻击赤石要塞。脚本分别记录浏览器帧回调、实际战场绘制、燃烧图层更新、松手到首帧的等待，以及「最后一击」到「训练完成」之间的用时。检查末帧先于结算、结算后清除画布，另从 Web Audio 检查实际输出。计时包含当前设备的渲染开销，比较版本时应使用同一设备和浏览器。

`--fallback` 模拟浏览器无法创建独立画布。`--draw-failure` 在第一局总部烧毁已绘制两帧后注入绘制错误，检查动画回退、声音和结算，再开一局检查画布恢复和遮罩清理。故障只在测试浏览器中注入。

`initiative.py` 在「港口扩建」中趁第一张指令仍在展示，拖出第二张，再到「铁壁缺口」检查反制触发前保密、反制亮牌期间可继续操作。用浏览器的指针事件记录按下时亮牌是否可见，再核对指挥点与下一张牌的展示。

## 故障处理

| 现象 | 检查方式 |
| --- | --- |
| 配置作业失败 | 核对仓库层的两个 Secret 名称、是否为空以及工作流是否在主分支 |
| 权限错误 | 核对令牌未过期、账户 ID 与区域归属一致、Workers Scripts 和域名权限覆盖目标资源 |
| 域名或证书错误 | 核对 `wd-fz.org` 已托管、目标记录无冲突、证书已生效。不要更改前端的 Pages 记录 |
| 探活成功但升级失败 | 核对浏览器 Origin 是否为 `https://cards.wd-fz.org` 或 `https://wd-fz.github.io`，客户端路径、WSS、规则版本和代理是否允许 WebSocket |
| 本地启动失败 | 检查 Node 版本和锁文件，确认回环端口未被占用。新 Wrangler 默认可能从路由推断域名，使用仓库命令已关闭这项设置 |
| 配额耗尽或公网中断 | 等待配额恢复或网络恢复，期间可继续单机、热座、训练、回放、工坊和局域网对局 |

修正配置后在同一次 Actions 运行中重跑失败作业，或从 `main` 重新手动触发。回退时应选择匹配的客户端和 Worker 版本，不能删除已有的 SQLite 迁移来实现回退。
