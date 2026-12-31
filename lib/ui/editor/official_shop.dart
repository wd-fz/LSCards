import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../pack/kpack.dart';
import '../../pack/official_catalog.dart';
import '../../state/desk.dart';
import '../../state/official_store.dart';
import '../../state/pack_shelf.dart';
import '../style.dart';
import 'controls.dart';

part 'official_details.dart';

final officialStoreProvider = Provider<OfficialStore>(
  (ref) => OfficialStore(ref.watch(resourcesProvider).store),
);

String _size(int bytes) => bytes >= 1048576
    ? '${(bytes / 1048576).toStringAsFixed(2)} MB'
    : '${(bytes / 1024).toStringAsFixed(1)} KB';

String _problem(Object? error) => switch (error) {
  OfficialIssue.network => '暂时无法连接官方仓库，已安装的版本仍可使用。',
  OfficialIssue.invalidCatalog ||
  OfficialIssue.signature => '目录格式或签名无效，已拒绝本次内容。',
  OfficialIssue.rollback => '收到过期或冲突的目录，保留本地版本。',
  OfficialIssue.incompatible => '客户端版本不兼容，请更新 LSCards。',
  OfficialIssue.length || OfficialIssue.checksum => '文件大小或 SHA-256 校验失败，未安装。',
  OfficialIssue.archive || ModIssue.stockConflict => '无法验证模组文件或组合规则，原有内容已保留。',
  ModIssue.modConflict => '与已启用的模组存在重复编号或不兼容的词条。请先停用冲突的模组。',
  ModIssue.full => '组合牌库超过容量上限，请先停用部分模组。',
  OfficialIssue.stock => '本体素材与此版本不匹配，请更新游戏或选择其他版本。',
  OfficialIssue.active => '请先停用这个版本。',
  OfficialIssue.pending => '此模组还有未结束的对局，请先完成或放弃续局。',
  OfficialIssue.stale || ModIssue.stale => '模组库已在其他窗口变更，请重新打开游戏。',
  _ => '未能保存变更，请检查可用空间和存储权限。',
};

bool _hasUpdate(OfficialMod mod, List<OfficialInstall> local) {
  final latest = mod.recommended;
  if (latest == null || !latest.reviewed) return false;
  final installed = local.where((v) => v.release.info.slug == mod.info.slug);
  return installed.isNotEmpty &&
      installed.every(
        (v) => compareVersions(v.release.version, latest.version) < 0,
      );
}

class OfficialShop extends ConsumerStatefulWidget {
  const OfficialShop({super.key});

  @override
  ConsumerState<OfficialShop> createState() => _OfficialShopState();
}

class _OfficialShopState extends ConsumerState<OfficialShop> {
  final _search = TextEditingController();
  final _images = <String, Future<Uint8List>>{};
  OfficialCatalog? _catalog;
  var _filter = '全部';
  bool _loading = false;
  String? _warning;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<Uint8List> _image(OfficialFile shot) {
    // Share one bounded transfer between the list and detail page. A new
    // refresh retries failed previews without caching assets in saved games.
    if (_images.length > 24) _images.remove(_images.keys.first);
    return _images.putIfAbsent(
      shot.sha256,
      () => ref.read(officialStoreProvider).screenshot(shot),
    );
  }

  Future<void> _load() async {
    if (_loading) return;
    final source = ref.read(officialStoreProvider);
    setState(() {
      _loading = true;
      _warning = null;
      _images.clear();
    });
    try {
      final cached = await source.cached();
      if (!mounted) return;
      // Catalogs before revision 4 advertise packages that have been
      // withdrawn. Installed copies remain available without a network.
      if (cached != null && cached.revision >= 4) {
        setState(() => _catalog = cached);
      }
      final data = await source.refresh();
      if (mounted) setState(() => _catalog = data);
    } catch (e) {
      if (mounted) setState(() => _warning = _problem(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(deskProvider);
    final repo = ref.read(resourcesProvider).repository;
    final installed = repo.installed;
    // A withdrawn listing remains accessible from the local library. It
    // must not be advertised to players browsing the current catalog.
    final catalog = _catalog;
    final mods = OfficialMod.library(catalog, installed.map((v) => v.release));
    final listed = catalog?.mods.map((m) => m.info.slug).toSet();
    final filters = <String>{
      '全部',
      '已安装',
      '可更新',
      ...(catalog?.mods ?? mods).map((m) => m.info.category),
    };
    final selectedFilter = filters.contains(_filter) ? _filter : '全部';
    final query = _search.text.trim().toLowerCase();
    final shown = mods.where((m) {
      if (_loading && catalog == null && selectedFilter != '已安装') return false;
      final i = m.info;
      if (selectedFilter != '已安装' &&
          listed != null &&
          !listed.contains(i.slug)) {
        return false;
      }
      final matches = switch (selectedFilter) {
        '全部' => true,
        '已安装' => installed.any((v) => v.release.info.slug == i.slug),
        '可更新' => _hasUpdate(m, installed),
        _ => i.category == selectedFilter,
      };
      return matches &&
          [
            i.title,
            i.summary,
            i.id,
            i.slug,
            i.author,
            i.category,
            if (i.slug == 'deepshawn') '中日合包',
          ].any((s) => s.toLowerCase().contains(query));
    }).toList();
    return FieldPage(
      title: '官方模组仓库',
      actions: [
        if (_catalog != null)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.verified_user_outlined,
                size: 17,
                color: Tone.mint,
              ),
              const SizedBox(width: 5),
              Text(
                _warning == null ? '已验签' : '已验签缓存',
                style: const TextStyle(fontSize: 13, color: Tone.mint),
              ),
            ],
          ),
        const SizedBox(width: 6),
        IconButton(
          key: const ValueKey('official-refresh'),
          tooltip: '刷新目录',
          onPressed: _loading ? null : _load,
          icon: const Icon(Icons.refresh_rounded),
        ),
      ],
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1180),
          child: LayoutBuilder(
            builder: (context, box) {
              final compact = box.maxHeight < 520;
              final wide = box.maxWidth >= 880;
              final gap = compact ? 10.0 : 16.0;
              return Column(
                children: [
                  if (_loading)
                    const LinearProgressIndicator(minHeight: 2)
                  else
                    const SizedBox(height: 2),
                  Expanded(
                    child: ListView.builder(
                      padding: EdgeInsets.fromLTRB(
                        wide ? 28 : 14,
                        gap,
                        wide ? 28 : 14,
                        30,
                      ),
                      keyboardDismissBehavior:
                          ScrollViewKeyboardDismissBehavior.onDrag,
                      itemCount:
                          1 +
                          (shown.isEmpty
                              ? 1
                              : wide
                              ? (shown.length + 1) ~/ 2
                              : shown.length),
                      itemBuilder: (context, i) {
                        if (i == 0) {
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (_warning case final warning?) ...[
                                _Callout(warning, warn: true),
                                SizedBox(height: gap),
                              ],
                              _tools(
                                context,
                                filters,
                                selectedFilter,
                                shown.length,
                                wide,
                              ),
                              SizedBox(height: gap),
                            ],
                          );
                        }
                        if (shown.isEmpty) {
                          return Padding(
                            padding: EdgeInsets.symmetric(
                              vertical: compact ? 16 : 54,
                            ),
                            child: Column(
                              children: [
                                Icon(
                                  _loading
                                      ? Icons.cloud_sync_outlined
                                      : Icons.inventory_2_outlined,
                                  size: 36,
                                  color: Tone.dim,
                                ),
                                const SizedBox(height: 12),
                                Text(
                                  _loading
                                      ? '正在读取目录…'
                                      : mods.isEmpty
                                      ? '本机尚未安装官方模组'
                                      : selectedFilter == '可更新' && query.isEmpty
                                      ? '暂无可用更新'
                                      : '没有符合条件的模组',
                                  style: heading(16, color: Tone.secondary),
                                ),
                                if (!_loading && mods.isNotEmpty)
                                  TextButton(
                                    onPressed: () => setState(() {
                                      _search.clear();
                                      _filter = '全部';
                                    }),
                                    child: const Text('查看全部'),
                                  ),
                                if (!_loading && mods.isEmpty)
                                  TextButton(
                                    onPressed: _load,
                                    child: const Text('重新连接'),
                                  ),
                              ],
                            ),
                          );
                        }
                        Widget tile(OfficialMod m) => _Listing(
                          mod: m,
                          repo: repo,
                          image: _image,
                          open: () => push<void>(
                            context,
                            _OfficialDetails(
                              mod: m,
                              image: _image,
                              withdrawn:
                                  listed != null &&
                                  !listed.contains(m.info.slug),
                            ),
                          ),
                        );
                        final start = (i - 1) * (wide ? 2 : 1);
                        return Padding(
                          padding: EdgeInsets.only(bottom: gap),
                          child: wide && shown.length > 1
                              ? Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(child: tile(shown[start])),
                                    SizedBox(width: gap),
                                    Expanded(
                                      child: start + 1 < shown.length
                                          ? tile(shown[start + 1])
                                          : const SizedBox.shrink(),
                                    ),
                                  ],
                                )
                              : tile(shown[start]),
                        );
                      },
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _tools(
    BuildContext context,
    Set<String> filters,
    String selectedFilter,
    int count,
    bool wide,
  ) {
    final search = Semantics(
      container: true,
      child: TextField(
        key: const ValueKey('official-search'),
        controller: _search,
        textInputAction: TextInputAction.search,
        onChanged: (_) => setState(() {}),
        decoration: InputDecoration(
          hintText: '搜索模组、作者或关键词',
          prefixIcon: const Icon(Icons.search_rounded),
          suffixIcon: _search.text.isEmpty
              ? null
              : IconButton(
                  tooltip: '清空搜索',
                  onPressed: () => setState(_search.clear),
                  icon: const Icon(Icons.clear_rounded),
                ),
        ),
      ),
    );
    final choices = SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final label in filters)
            Padding(
              padding: const EdgeInsets.only(right: 7),
              child: ChoiceChip(
                key: ValueKey('official-filter-$label'),
                label: Text(label),
                selected: selectedFilter == label,
                showCheckmark: false,
                selectedColor: Tone.gold,
                labelStyle: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: selectedFilter == label ? Tone.deep : Tone.secondary,
                ),
                onSelected: (_) => setState(() => _filter = label),
              ),
            ),
        ],
      ),
    );
    return wide
        ? Row(
            children: [
              SizedBox(width: 285, child: search),
              const SizedBox(width: 20),
              Expanded(child: choices),
              Semantics(
                container: true,
                child: Text('$count 项', style: figures(15, color: Tone.dim)),
              ),
            ],
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [search, const SizedBox(height: 5), choices],
          );
  }
}

typedef _LoadImage = Future<Uint8List> Function(OfficialFile image);

class _Listing extends StatelessWidget {
  const _Listing({
    required this.mod,
    required this.repo,
    required this.image,
    required this.open,
  });
  final OfficialMod mod;
  final PackRepository repo;
  final _LoadImage image;
  final VoidCallback open;

  @override
  Widget build(BuildContext context) {
    final info = mod.info;
    final installed = repo.installed.where(
      (v) => v.release.info.slug == info.slug,
    );
    final active = repo.enabled.official.any(
      (v) => v.release.info.slug == info.slug,
    );
    final update = _hasUpdate(mod, repo.installed);
    final latest = mod.recommended ?? mod.versions.first;
    final status = update
        ? '可更新'
        : active
        ? '使用中'
        : installed.isNotEmpty
        ? '已安装'
        : !latest.compatible
        ? '需升级'
        : info.category;
    final color = update
        ? Tone.gold
        : active
        ? Tone.mint
        : installed.isNotEmpty
        ? Tone.cyan
        : Tone.secondary;
    return Semantics(
      button: true,
      label: '查看${info.title}详情',
      hint: '${info.author}，$status，${latest.collectible} 张可组牌',
      excludeSemantics: true,
      onTap: open,
      child: Material(
        color: Tone.panel,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: corners,
          side: active ? const BorderSide(color: Tone.mint) : thin,
        ),
        child: InkWell(
          key: ValueKey('official-${info.slug}'),
          onTap: open,
          child: LayoutBuilder(
            builder: (context, box) {
              final narrow = box.maxWidth < 385;
              final thumbnail = _Preview(
                shot: info.screenshots.firstOrNull,
                image: image,
                fit: BoxFit.cover,
              );
              return Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    if (!narrow) ...[
                      SizedBox(
                        width: (box.maxWidth * .32).clamp(110, 200),
                        height: 135,
                        child: thumbnail,
                      ),
                      const SizedBox(width: 14),
                    ],
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  info.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: heading(18),
                                ),
                              ),
                              const SizedBox(width: 4),
                              Text(
                                status,
                                style: TextStyle(
                                  color: color,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 12,
                                ),
                              ),
                              const Icon(
                                Icons.chevron_right_rounded,
                                size: 17,
                                color: Tone.dim,
                              ),
                            ],
                          ),
                          const SizedBox(height: 5),
                          Text(
                            '${info.author}   /   v${latest.version}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: figures(14, color: Tone.gold),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            info.summary,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Tone.secondary,
                              height: 1.45,
                              fontSize: 14,
                            ),
                          ),
                          const SizedBox(height: 11),
                          Row(
                            children: [
                              const Icon(
                                Icons.style_outlined,
                                size: 15,
                                color: Tone.dim,
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  '${latest.collectible} 张可组牌',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: Tone.secondary,
                                  ),
                                ),
                              ),
                              Text(
                                _size(latest.file.size),
                                style: figures(14, color: Tone.secondary),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _Preview extends StatelessWidget {
  const _Preview({
    required this.shot,
    required this.image,
    this.fit = BoxFit.contain,
  });
  final OfficialFile? shot;
  final _LoadImage image;
  final BoxFit fit;

  @override
  Widget build(BuildContext context) {
    const fallback = Center(
      child: Icon(Icons.collections_outlined, size: 32, color: Tone.dim),
    );
    return ClipRRect(
      borderRadius: corners,
      child: ColoredBox(
        color: Tone.deep,
        child: shot == null
            ? fallback
            : FutureBuilder<Uint8List>(
                future: image(shot!),
                builder: (context, s) {
                  if (s.hasError) return fallback;
                  if (!s.hasData) {
                    return const Center(
                      child: SizedBox.square(
                        dimension: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    );
                  }
                  return Image.memory(
                    s.requireData,
                    fit: fit,
                    excludeFromSemantics: true,
                    errorBuilder: (_, _, _) => fallback,
                  );
                },
              ),
      ),
    );
  }
}

class _Callout extends StatelessWidget {
  const _Callout(this.message, {this.warn = false});
  final String message;
  final bool warn;

  @override
  Widget build(BuildContext context) {
    final color = warn ? Tone.gold : Tone.mint;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .08),
        borderRadius: corners,
      ),
      child: Row(
        children: [
          Icon(
            warn ? Icons.info_outline : Icons.check_circle_outline,
            color: color,
            size: 17,
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              message,
              style: TextStyle(color: color, fontSize: 13, height: 1.4),
            ),
          ),
        ],
      ),
    );
  }
}
