import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../state/desk.dart';
import '../state/store.dart';
import 'share.dart';
import 'style.dart';
import 'words.dart';

const appVersion = '1.5.1';
const _repository = 'https://github.com/wd-fz/LSCards';

class GameSettings extends ConsumerWidget {
  const GameSettings({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(resourcesProvider);
    final pack = ref.watch(deskProvider).pack;
    return Dialog(
      insetPadding: const EdgeInsets.all(18),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 445),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(context.tr('settings'), style: heading(21)),
                  ),
                  IconButton(
                    tooltip: context.tr('close'),
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              const PlayOptions(),
              const Divider(height: 24),
              Text(
                '${pack.name(pack.id)}    /    ${pack.id}',
                style: heading(15, color: Tone.gold),
              ),
              const SizedBox(height: 8),
              for (final (id, hash) in [
                ('rules', pack.rulesHash),
                ('cosmetics', pack.cosmeticHash),
              ])
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(
                    children: [
                      Text(
                        context.tr('settings.$id'),
                        style: const TextStyle(
                          color: Tone.secondary,
                          fontSize: 13,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: SelectableText(
                          hash,
                          style: const TextStyle(
                            fontFamily: 'Barlow',
                            letterSpacing: 1,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 8),
              Text(
                context.tr(
                  data.store is MemoryStore
                      ? 'settings.ephemeral'
                      : 'settings.storage',
                ),
                style: const TextStyle(color: Tone.secondary, fontSize: 12),
              ),
              const Divider(height: 24),
              Row(
                children: [
                  Expanded(
                    child: SelectableText(
                      _repository,
                      style: const TextStyle(fontSize: 13),
                    ),
                  ),
                  IconButton(
                    tooltip: context.tr('source.copy'),
                    onPressed: () => copyText(context, _repository),
                    icon: const Icon(Icons.copy, size: 18),
                  ),
                ],
              ),
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'LSCards   $appVersion   ·   AGPL-3.0',
                      style: TextStyle(fontSize: 12, color: Tone.secondary),
                    ),
                  ),
                  TextButton(
                    onPressed: () => showLicensePage(
                      context: context,
                      applicationName: 'LSCards',
                      applicationVersion: appVersion,
                      applicationIcon: const CommandMark(),
                    ),
                    child: Text(context.tr('license')),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class PlayOptions extends ConsumerStatefulWidget {
  const PlayOptions({super.key, this.onSound, this.onVolume});
  final ValueChanged<double>? onVolume;
  final ValueChanged<bool>? onSound;
  @override
  ConsumerState<PlayOptions> createState() => _PlayOptionsState();
}

class _PlayOptionsState extends ConsumerState<PlayOptions> {
  double? _drag;
  @override
  Widget build(BuildContext context) {
    final desk = ref.watch(deskProvider);
    final volume = _drag ?? desk.volume;
    Future<void> apply({bool? sound, bool? fast, double? level}) async {
      try {
        await ref
            .read(deskProvider.notifier)
            .settings(sound: sound, fast: fast, volume: level);
        if (sound != null && mounted) widget.onSound?.call(sound);
        if (level != null && mounted) widget.onVolume?.call(level);
      } catch (_) {
        if (context.mounted) notice(context, context.tr('settings.fail'));
      }
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SwitchListTile(
          key: const ValueKey('switch-sound'),
          contentPadding: EdgeInsets.zero,
          title: Text(context.tr('sound')),
          value: desk.sound,
          onChanged: (v) => apply(sound: v),
        ),
        if (desk.sound)
          Row(
            children: [
              Text(
                context.tr('settings.volume'),
                style: const TextStyle(color: Tone.secondary),
              ),
              Expanded(
                child: Slider(
                  key: const ValueKey('fx-volume'),
                  value: volume,
                  divisions: 20,
                  onChanged: (v) => setState(() => _drag = v),
                  onChangeEnd: (v) async {
                    await apply(level: v);
                    if (mounted && _drag == v) setState(() => _drag = null);
                  },
                ),
              ),
              SizedBox(
                width: 44,
                child: Text(
                  '${(volume * 100).round()}%',
                  textAlign: TextAlign.end,
                  style: figures(13, color: Tone.gold),
                ),
              ),
            ],
          ),
        SwitchListTile(
          key: const ValueKey('switch-fast'),
          contentPadding: EdgeInsets.zero,
          title: Text(context.tr('fast')),
          subtitle: Text(
            context.tr('settings.fastHelp'),
            style: const TextStyle(fontSize: 12, color: Tone.secondary),
          ),
          value: desk.fast,
          onChanged: (v) => apply(fast: v),
        ),
      ],
    );
  }
}
