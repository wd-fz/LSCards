part of 'mod_workshop.dart';

class _Downloads extends ConsumerStatefulWidget {
  const _Downloads(this.start);
  static const official = 'official-shop';
  final ModDownload Function(FactionMod) start;

  @override
  ConsumerState<_Downloads> createState() => _DownloadsState();
}

class _DownloadsState extends ConsumerState<_Downloads> {
  ModDownload? _request;
  FactionMod? _failed;
  String _message = '';
  int _received = 0;

  @override
  void dispose() {
    _request?.cancel();
    super.dispose();
  }

  Future<void> _download(FactionMod mod) async {
    if (_request != null) return;
    final request = widget.start(mod);
    setState(() {
      _request = request;
      _received = 0;
      _failed = null;
    });
    try {
      await ref.read(deskProvider.notifier).downloadMod(request, (bytes) {
        if (mounted && _request == request) setState(() => _received = bytes);
      });
    } on Exception catch (e) {
      if (!mounted || _request != request) return;
      _failed = mod;
      _message = switch (e) {
        ModIssue issue => context.tr('mod.issue.${issue.name}'),
        FormatException() => '文件校验失败，请重试。',
        _ when _received == mod.size => '保存失败，请检查设备空间。',
        _ => '下载失败，请检查网络后重试。',
      };
    } finally {
      if (mounted && _request == request) setState(() => _request = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final desk = ref.watch(deskProvider);
    return Dialog(
      backgroundColor: Tone.ground,
      shape: const RoundedRectangleBorder(borderRadius: corners, side: thin),
      insetPadding: const EdgeInsets.all(12),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 494),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Icon(Icons.cloud_download_outlined, color: Tone.mint),
                  const SizedBox(width: 10),
                  Expanded(child: Text('下载模组', style: heading(20))),
                  IconButton(
                    tooltip: '关闭',
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              const Text(
                '以下是可编辑的单国副本，下载后保存在「我的模组」。',
                style: TextStyle(color: Tone.secondary, fontSize: 13),
              ),
              for (final mod in FactionMod.values) ...[
                const SizedBox(height: 12),
                _row(mod, desk),
              ],
              const SizedBox(height: 14),
              OutlinedButton.icon(
                key: const ValueKey('download-official-shop'),
                onPressed: _request == null
                    ? () => Navigator.pop(context, _Downloads.official)
                    : null,
                icon: const Icon(Icons.storefront_outlined),
                label: const Text('浏览官方仓库'),
              ),
              const Text(
                '精简包、中日合包、玩法模组和历史版本',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, color: Tone.dim),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _row(FactionMod mod, Desk desk) {
    final installed = desk.mods
        .where((m) => m.downloadSha == mod.sha)
        .firstOrNull;
    final active = installed != null && installed.slot == desk.slot;
    final running = _request?.mod == mod;
    final failed = _failed == mod;
    final color = mod == FactionMod.china ? Tone.gold : Tone.mint;
    final size = (mod.size / (1024 * 1024)).toStringAsFixed(1);
    final saving = running && _received == mod.size;
    final progress = _received / mod.size;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 12, 10, 12),
      decoration: BoxDecoration(
        color: Tone.panel,
        border: Border.all(color: failed ? Tone.red : Tone.stroke),
        borderRadius: corners,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 44,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  borderRadius: corners,
                  border: Border.all(color: color.withValues(alpha: .5)),
                  color: color.withValues(alpha: .08),
                ),
                child: Text(mod.code, style: figures(18, color: color)),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(mod.title, style: heading(17)),
                    const SizedBox(height: 3),
                    Text(
                      saving
                          ? '正在校验并保存'
                          : running
                          ? '下载中 ${(progress * 100).floor()}%'
                          : '${mod.collectible} 张${MediaQuery.sizeOf(context).width < 380 ? '' : '可组牌'} · ${installed == null ? '$size MB' : '已下载'}',
                      style: const TextStyle(
                        color: Tone.secondary,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              if (active)
                Text('已启用', style: heading(14, color: Tone.mint))
              else if (running)
                TextButton(
                  onPressed: saving
                      ? null
                      : () {
                          _request?.cancel();
                          setState(() => _request = null);
                        },
                  child: const Text('取消'),
                )
              else
                FilledButton(
                  key: ValueKey('download-${mod.code}'),
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                  ),
                  onPressed: _request != null
                      ? null
                      : installed == null
                      ? () => _download(mod)
                      : () => Navigator.pop(context, installed.slot),
                  child: Text(
                    installed != null
                        ? '启用'
                        : failed
                        ? '重试'
                        : '下载',
                  ),
                ),
            ],
          ),
          if (running) ...[
            const SizedBox(height: 10),
            LinearProgressIndicator(value: saving ? null : progress),
          ],
          if (failed) ...[
            const SizedBox(height: 8),
            Text(
              _message,
              style: const TextStyle(color: Tone.red, fontSize: 13),
            ),
          ],
        ],
      ),
    );
  }
}
