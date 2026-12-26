import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../state/desk.dart';
import '../state/store.dart';
import 'deck_builder/shelf.dart';
import 'editor/mod_workshop.dart';
import 'history.dart';
import 'share.dart';
import 'style.dart';
import 'words.dart';

const _repository = 'https://github.com/wd-fz/LSCards';

class GameSettings extends ConsumerWidget {
  const GameSettings({super.key, this.inBattle = false});
  final bool inBattle;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(resourcesProvider);
    final pack = ref.watch(deskProvider).pack;
    final desk = ref.watch(deskProvider);
    final display = desk.display;
    final ctl = ref.read(deskProvider.notifier);
    Future<void> apply(Future<void> change) async {
      try {
        await change;
      } catch (_) {
        if (context.mounted) notice(context, context.tr('settings.fail'));
      }
    }

    Widget header(String key) => Padding(
      padding: const EdgeInsets.only(top: 16, bottom: 8),
      child: Text(context.tr(key), style: heading(18, color: Tone.gold)),
    );
    Widget options<T>(
      List<T> values,
      T current,
      List<String> labels,
      ValueChanged<T> change,
    ) => Wrap(
      spacing: 8,
      runSpacing: 4,
      children: [
        for (final (i, value) in values.indexed)
          ChoiceChip(
            label: Text(context.tr('ui.${labels[i]}')),
            selected: current == value,
            onSelected: (_) => change(value),
          ),
      ],
    );
    return FieldPage(
      title: context.tr('settings'),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 660),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
            children: [
              header('ui.sound'),
              SwitchListTile(
                key: const ValueKey('switch-sound'),
                contentPadding: EdgeInsets.zero,
                title: Text(context.tr('sound')),
                value: desk.sound,
                onChanged: (v) => apply(ctl.settings(sound: v)),
              ),
              if (desk.sound)
                _Volume(
                  volume: display.volume,
                  save: (v) => apply(ctl.settings(volume: v)),
                ),
              header('ui.motion'),
              options(Motion.values, display.speed, [
                'standard',
                'quick',
                'instant',
              ], (v) => apply(ctl.settings(speed: v))),
              const SizedBox(height: 12),
              Text(context.tr('ui.reduce')),
              options(
                ['system', 'on', 'off'],
                display.reduce == null
                    ? 'system'
                    : display.reduce!
                    ? 'on'
                    : 'off',
                ['system', 'on', 'off'],
                (v) => apply(ctl.settings(reduction: v)),
              ),
              header('ui.display'),
              options(
                [1.0, 1.4, 2.0],
                display.scale,
                ['standard', 'bigText', 'hugeText'],
                (v) => apply(ctl.settings(scale: v)),
              ),
              const SizedBox(height: 12),
              ExpansionTile(
                title: Text(context.tr('ui.keys')),
                children: [Text(context.tr('ui.keyHelp'))],
              ),
              TextButton.icon(
                icon: const Icon(Icons.school_outlined),
                label: Text(context.tr('ui.reteach')),
                onPressed: () async {
                  try {
                    await data.store.remove('coach.v1');
                    if (context.mounted) {
                      notice(context, context.tr('ui.coached'));
                    }
                  } catch (_) {
                    if (context.mounted) {
                      notice(context, context.tr('settings.fail'));
                    }
                  }
                },
              ),
              header('ui.data'),
              Text(
                context.tr('ui.backup'),
                style: const TextStyle(height: 1.5),
              ),
              if (!inBattle)
                Wrap(
                  children: [
                    for (final (key, page) in [
                      ('decks', const DeckShelf()),
                      ('record', const BattleHistory()),
                      ('editor', const ModWorkshop()),
                    ])
                      TextButton(
                        onPressed: () => push<void>(context, page),
                        child: Text(context.tr(key)),
                      ),
                  ],
                ),
              header('ui.about'),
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

class _Volume extends StatefulWidget {
  const _Volume({required this.volume, required this.save});
  final double volume;
  final ValueChanged<double> save;
  @override
  State<_Volume> createState() => _VolumeState();
}

class _VolumeState extends State<_Volume> {
  late double v = widget.volume;
  @override
  Widget build(BuildContext context) => Row(
    children: [
      Text(context.tr('ui.volume')),
      Expanded(
        child: Slider(
          key: const ValueKey('fx-volume'),
          value: v,
          divisions: 20,
          onChanged: (n) => setState(() => v = n),
          onChangeEnd: widget.save,
        ),
      ),
      Text('${(v * 100).round()}%'),
    ],
  );
}
