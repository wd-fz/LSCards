import 'package:material_ui/material_ui.dart';

import '../core/core.dart';
import 'cards/battle_card.dart';
import 'style.dart';
import 'training.dart';
import 'words.dart';

class FieldManual extends StatefulWidget {
  const FieldManual({super.key, this.inBattle = false});
  final bool inBattle;
  @override
  State<FieldManual> createState() => _FieldManualState();
}

class _FieldManualState extends State<FieldManual> {
  String query = '';

  @override
  Widget build(BuildContext context) => FieldPage(
    title: context.tr('manual'),
    subtitle: 'FIELD MANUAL',
    actions: [if (!widget.inBattle) const TrainingLink()],
    body: DefaultTabController(
      length: 3,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
            child: TextField(
              key: const ValueKey('manual-search'),
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search),
                hintText: context.tr('ui.searchHelp'),
              ),
              onChanged: (v) => setState(() => query = v.trim().toLowerCase()),
            ),
          ),
          if (query.isEmpty)
            TabBar(
              tabs: [
                for (final key in ['general', 'types', 'traits'])
                  Tab(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(context.tr('help.$key')),
                    ),
                  ),
              ],
            ),
          Expanded(
            child: Builder(
              builder: (_) {
                final sections = [
                  <Widget>[
                    _entry(
                      context,
                      Icons.flag_outlined,
                      'LSCards',
                      context.tr('help.intro'),
                    ),
                    for (final (id, icon) in [
                      ('deck', Icons.collections_bookmark_outlined),
                      ('first', Icons.style_outlined),
                      ('turn', Icons.hexagon_outlined),
                      ('front', Icons.double_arrow_rounded),
                      ('battle', Icons.gps_fixed),
                      ('draw', Icons.layers_outlined),
                      ('privacy', Icons.lock_outline),
                    ])
                      _entry(
                        context,
                        icon,
                        context.tr('help.$id'),
                        context.tr('help.${id}Body'),
                      ),
                  ],
                  <Widget>[
                    for (final kind in CardKind.values)
                      _entry(
                        context,
                        kindIcon(kind),
                        context.tr('kind.${kind.name}'),
                        context.tr('help.${kind.name}'),
                      ),
                  ],
                  <Widget>[
                    for (final trait in Trait.values)
                      _entry(
                        context,
                        traitIcon(trait),
                        context.tr('trait.${trait.name}'),
                        context.tr(
                          trait == Trait.armor
                              ? 'help.armorGeneral'
                              : 'help.${trait.name}',
                        ),
                      ),
                    for (final (id, icon) in [
                      ('exile', Icons.public),
                      ('intel', Icons.visibility_outlined),
                      ('control', Icons.swap_horiz),
                      ('convert', Icons.transform),
                      ('immunity', Icons.shield_outlined),
                      ('link', Icons.link),
                      ('pin', Icons.pause_circle_outline),
                      ('suppress', Icons.block),
                      ('retreat', Icons.undo),
                      ('heal', Icons.health_and_safety_outlined),
                    ])
                      _entry(
                        context,
                        icon,
                        context.tr('effect.$id'),
                        context.tr('help.$id'),
                      ),
                    _entry(
                      context,
                      Icons.local_fire_department_outlined,
                      context.tr('help.death'),
                      context.tr('help.deathBody'),
                    ),
                  ],
                ];
                if (query.isNotEmpty) {
                  return _chapter(
                    sections.expand((s) => s).whereType<Container>().toList(),
                  );
                }
                return TabBarView(children: sections.map(_chapter).toList());
              },
            ),
          ),
        ],
      ),
    ),
  );

  Widget _chapter(List<Widget> entries) => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 810),
      child: ListView(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        children: entries,
      ),
    ),
  );

  Widget _entry(
    BuildContext context,
    IconData icon,
    String title,
    String body,
  ) => query.isNotEmpty && !'$title $body'.toLowerCase().contains(query)
      ? const SizedBox.shrink()
      : Container(
          padding: const EdgeInsets.symmetric(vertical: 17, horizontal: 8),
          decoration: const BoxDecoration(border: Border(bottom: thin)),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: Tone.gold, size: 23),
              const SizedBox(width: 15),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: heading(17)),
                    const SizedBox(height: 7),
                    Text(
                      body,
                      style: const TextStyle(
                        height: 1.6,
                        color: Tone.secondary,
                        fontSize: 15,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
}
