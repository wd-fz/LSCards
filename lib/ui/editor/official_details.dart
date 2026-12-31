part of 'official_shop.dart';

class _OfficialDetails extends ConsumerStatefulWidget {
  const _OfficialDetails({
    required this.mod,
    required this.image,
    required this.withdrawn,
  });
  final bool withdrawn;
  final OfficialMod mod;
  final _LoadImage image;

  @override
  ConsumerState<_OfficialDetails> createState() => _OfficialDetailsState();
}

class _OfficialDetailsState extends ConsumerState<_OfficialDetails> {
  late OfficialVersion _version;
  bool _busy = false, _failed = false;
  double? _progress;
  DownloadCancellation? _transfer;
  String? _message, _stage;
  int _shot = 0;

  PackRepository get _repo => ref.read(resourcesProvider).repository;
  DeskController get _desk => ref.read(deskProvider.notifier);

  @override
  void initState() {
    super.initState();
    _version = widget.mod.recommended ?? widget.mod.versions.first;
  }

  @override
  void dispose() {
    _transfer?.cancel();
    super.dispose();
  }

  Future<void> _run(String stage, Future<String> Function() task) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _stage = stage;
      _failed = false;
      _message = null;
    });
    try {
      _message = await task();
    } catch (e) {
      _failed = _transfer?.cancelled != true;
      _message = _failed ? _problem(e) : '已取消下载';
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _transfer = null;
          _progress = null;
          _stage = null;
        });
      }
    }
  }

  Future<void> _install() => _run('正在下载', () async {
    final transfer = _transfer = DownloadCancellation();
    final download = await ref
        .read(officialStoreProvider)
        .download(
          _version,
          cancellation: transfer,
          progress: (value) {
            if (mounted) setState(() => _progress = value);
          },
        );
    if (!mounted || transfer.cancelled) return '已取消下载';
    setState(() {
      _transfer = null;
      _stage = '正在校验规则与安装';
      _progress = null;
    });
    await _desk.installOfficial(download);
    return '已安装 v${_version.version}，启用后生效。当前牌库保持不变。';
  });

  Future<void> _select(
    OfficialInstall item,
    bool active,
  ) => _run('正在切换牌库', () async {
    if (active) {
      await _desk.disableMod(item.slot);
      return _repo.enabled.length == 0
          ? '已停用，当前使用内置牌库。'
          : '已停用 ${item.release.info.title}，其余 ${_repo.enabled.length} 个模组继续生效。';
    }
    await _desk.selectOfficial(item);
    return '已启用 ${item.release.info.title} v${item.release.version}。';
  });

  Future<void> _uninstall(OfficialInstall item) async {
    if (!await ask(
          context,
          '卸载此版本？',
          widget.withdrawn
              ? '此模组已下架，卸载后无法从官方仓库重新下载。建议先创建副本。确定移除「${item.release.info.title}」v${item.release.version} 的安装文件吗？卡组、训练和战绩会保留。'
              : '将移除「${item.release.info.title}」v${item.release.version} 的安装文件。其他版本、卡组、训练进度和战绩都会保留。',
          confirm: '确认卸载',
        ) ||
        !mounted) {
      return;
    }
    await _run('正在卸载', () async {
      await _desk.uninstallOfficial(item);
      return '已卸载 v${item.release.version}，存档已保留。';
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(deskProvider);
    final info = widget.mod.info;
    final item = _repo.installedVersion(_version.key);
    final active = _repo.enabled.selected(_version.key);
    final unavailable = active && state.slot != _repo.activeSlot;
    final compact = MediaQuery.sizeOf(context).height < 520;
    final latest = widget.mod.recommended;
    final update =
        _hasUpdate(widget.mod, _repo.installed) && _version == latest;
    return PopScope(
      // Navigation remains available while browsing. Never leave a version
      // switch half-finished while a new game is being created.
      canPop: !_busy,
      child: FieldPage(
        title: info.title,
        actions: [
          const Icon(Icons.lock_outline_rounded, color: Tone.dim, size: 17),
          const SizedBox(width: 6),
          Text('官方只读', style: heading(13, color: Tone.secondary)),
          const SizedBox(width: 12),
        ],
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1060),
            child: Column(
              children: [
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, box) {
                      final wide = box.maxWidth > 720;
                      final description = Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            '${info.category}    /    ${info.author}',
                            style: heading(15, color: Tone.gold),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            info.summary,
                            style: const TextStyle(fontSize: 15, height: 1.52),
                          ),
                          const SizedBox(height: 16),
                          _versions(),
                          const SizedBox(height: 12),
                          Text(
                            _version.notes,
                            style: const TextStyle(
                              color: Tone.secondary,
                              height: 1.5,
                            ),
                          ),
                          const SizedBox(height: 14),
                          if (widget.withdrawn) ...[
                            const _Callout(
                              '此模组已下架。卸载或换设备前，请先创建副本并导出。',
                              warn: true,
                            ),
                            const SizedBox(height: 8),
                          ],
                          if (unavailable)
                            _Callout(
                              widget.withdrawn
                                  ? '未能读取此安装文件。请保留存档和备份。'
                                  : '未能读取此安装文件。可先停用，再卸载并重新安装，存档会保留。',
                              warn: true,
                            )
                          else if (!_version.compatible)
                            _Callout(
                              '需 LSCards ${_version.minClient} 及以上和规则引擎 ${_version.engine}。当前客户端无法安装此版本。',
                              warn: true,
                            )
                          else if (item != null)
                            _Callout(
                              active
                                  ? '使用中 · 已保存在本机，支持离线对战。'
                                  : '已安装 · 可离线启用，也可创建独立的编辑副本。',
                            )
                          else if (update)
                            const _Callout('更新会保留旧版本和存档。安装后可自行选择启用时间。'),
                          if (item != null &&
                              !unavailable &&
                              _version.compatible)
                            if (_repo.shelf case final OfflinePackShelf shelf)
                              _WebAvailability(shelf),
                          if (!wide && info.screenshots.isNotEmpty) ...[
                            const SizedBox(height: 16),
                            _gallery(info),
                          ],
                          const SizedBox(height: 16),
                          _facts(),
                        ],
                      );
                      return SingleChildScrollView(
                        key: const ValueKey('official-detail-scroll'),
                        padding: EdgeInsets.symmetric(
                          horizontal: wide ? 24 : 16,
                          vertical: compact ? 12 : 22,
                        ),
                        child: wide && info.screenshots.isNotEmpty
                            ? Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(flex: 10, child: _gallery(info)),
                                  const SizedBox(width: 28),
                                  Expanded(flex: 11, child: description),
                                ],
                              )
                            : description,
                      );
                    },
                  ),
                ),
                _actions(item, active, compact, update),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _versions() {
    String name(OfficialVersion v) {
      final installed = _repo.installedVersion(v.key);
      final flag = installed != null && _repo.enabled.selected(v.key)
          ? '使用中'
          : installed != null
          ? '已安装'
          : !v.compatible
          ? '需升级'
          : v == widget.mod.versions.first
          ? '最新'
          : '历史';
      return 'v${v.version}    ·    $flag    ·    ${_size(v.file.size)}';
    }

    return IgnorePointer(
      ignoring: _busy,
      child: PickField<OfficialVersion>(
        id: 'official-version',
        label: '选择版本',
        value: _version,
        options: widget.mod.versions,
        name: name,
        onChanged: (v) => setState(() {
          _version = v;
          _message = null;
        }),
      ),
    );
  }

  Widget _facts() {
    Widget row(String label, String text) => Padding(
      padding: const EdgeInsets.only(bottom: 9),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 98,
            child: Text(label, style: const TextStyle(color: Tone.dim)),
          ),
          Expanded(child: Text(text)),
        ],
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        row('卡牌', '${_version.collectible} 张可组牌   /   共 ${_version.cards} 张'),
        row('阵营', '${_version.factions} 个'),
        row('最低客户端', _version.minClient),
        row('标识', _version.info.id),
        row('许可证', _version.info.license),
        const Divider(),
        const SizedBox(height: 4),
        Text('SHA-256', style: figures(14, color: Tone.dim)),
        const SizedBox(height: 6),
        SelectableText(
          _version.file.sha256,
          style: const TextStyle(
            fontFamily: 'NotoMono',
            color: Tone.secondary,
            fontSize: 12,
          ),
        ),
      ],
    );
  }

  Widget _gallery(OfficialInfo info) {
    final file = info.screenshots[_shot];
    return Column(
      children: [
        Semantics(
          button: true,
          label: '放大截图',
          child: InkWell(
            key: const ValueKey('official-screenshot'),
            onTap: () => showDialog<void>(
              context: context,
              builder: (context) => Dialog.fullscreen(
                backgroundColor: Tone.deep,
                child: SafeArea(
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      InteractiveViewer(
                        maxScale: 6,
                        child: _Preview(shot: file, image: widget.image),
                      ),
                      Positioned(
                        right: 10,
                        top: 10,
                        child: IconButton.filled(
                          tooltip: '关闭截图',
                          onPressed: () => Navigator.pop(context),
                          icon: const Icon(Icons.close_rounded),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            child: AspectRatio(
              aspectRatio: 1.55,
              child: _Preview(shot: file, image: widget.image),
            ),
          ),
        ),
        if (info.screenshots.length > 1)
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconButton(
                tooltip: '上一张',
                onPressed: _shot > 0 ? () => setState(() => _shot--) : null,
                icon: const Icon(Icons.chevron_left_rounded),
              ),
              Text(
                '${_shot + 1}  /  ${info.screenshots.length}',
                style: figures(15),
              ),
              IconButton(
                tooltip: '下一张',
                onPressed: _shot + 1 < info.screenshots.length
                    ? () => setState(() => _shot++)
                    : null,
                icon: const Icon(Icons.chevron_right_rounded),
              ),
            ],
          ),
      ],
    );
  }

  Widget _actions(
    OfficialInstall? item,
    bool active,
    bool compact,
    bool update,
  ) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 10 : 16,
        vertical: compact ? 6 : 12,
      ),
      decoration: const BoxDecoration(
        color: Tone.ground,
        border: Border(top: thin),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_message case final message?) ...[
            _Callout(message, warn: _failed),
            const SizedBox(height: 5),
          ],
          if (_busy) ...[
            Row(
              children: [
                Expanded(
                  child: Text(
                    '$_stage${_progress == null ? '…' : '   ${(_progress! * 100).round()}%'}',
                    style: const TextStyle(color: Tone.secondary),
                  ),
                ),
                if (_transfer case final transfer?)
                  TextButton(
                    key: const ValueKey('official-cancel'),
                    onPressed: transfer.cancel,
                    child: const Text('取消下载'),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            LinearProgressIndicator(value: _progress),
          ] else if (item == null && widget.withdrawn)
            const Text('此版本已下架', style: TextStyle(color: Tone.secondary))
          else if (item == null)
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton.icon(
                key: const ValueKey('official-install'),
                icon: Icon(
                  update
                      ? Icons.system_update_alt_rounded
                      : Icons.download_rounded,
                ),
                onPressed: !_version.compatible || !_version.reviewed
                    ? null
                    : _install,
                label: Text(
                  !_version.compatible
                      ? '版本不兼容'
                      : !_version.reviewed
                      ? '请刷新目录'
                      : update
                      ? '更新至 ${_version.version}'
                      : '下载安装',
                ),
              ),
            )
          else
            Wrap(
              alignment: WrapAlignment.end,
              runSpacing: 4,
              spacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (!active)
                  TextButton(
                    key: const ValueKey('official-uninstall'),
                    onPressed: () => _uninstall(item),
                    child: const Text('卸载', style: TextStyle(color: Tone.red)),
                  ),
                OutlinedButton(
                  key: const ValueKey('official-copy'),
                  onPressed: !_version.compatible
                      ? null
                      : () => _run('正在创建副本', () async {
                          await _desk.copyOfficial(item);
                          return '已创建可编辑副本，请在工坊的「我的模组」中打开。';
                        }),
                  child: const Text('创建副本'),
                ),
                FilledButton(
                  key: const ValueKey('official-activate'),
                  onPressed: _version.compatible || active
                      ? () => _select(item, active)
                      : null,
                  child: Text(active ? '停用' : '启用此版本'),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

class _WebAvailability extends StatefulWidget {
  const _WebAvailability(this.shelf);
  final OfflinePackShelf shelf;

  @override
  State<_WebAvailability> createState() => _WebAvailabilityState();
}

class _WebAvailabilityState extends State<_WebAvailability> {
  late final _ready = widget.shelf.offlineReady;

  @override
  Widget build(BuildContext context) => FutureBuilder<bool>(
    future: _ready,
    builder: (context, value) {
      final loading = value.connectionState != ConnectionState.done;
      final ready = value.data == true;
      return Padding(
        padding: const EdgeInsets.only(top: 9),
        child: Text(
          loading
              ? '正在缓存网页版，请保持联网。'
              : ready
              ? '网页版已缓存，可在此浏览器离线重开。'
              : '模组已保存。此浏览器未完成网页缓存，重新打开时可能需要联网。',
          style: TextStyle(
            fontSize: 13,
            height: 1.4,
            color: ready ? Tone.mint : Tone.secondary,
          ),
        ),
      );
    },
  );
}
