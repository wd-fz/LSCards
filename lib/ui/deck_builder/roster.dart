import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../deck/deck.dart';
import '../../deck/edit.dart';
import '../../pack/kpack.dart';
import '../cards/battle_card.dart';
import '../style.dart';
import '../words.dart';

class Roster extends StatelessWidget {
  const Roster({
    super.key,
    required this.pack,
    required this.deck,
    required this.name,
    required this.editName,
    required this.chooseFaction,
    required this.chooseAlly,
    required this.add,
    required this.remove,
    required this.inspect,
    required this.fill,
    required this.clear,
    this.delete,
  });
  final KPack pack;
  final Deck deck;
  final TextEditingController name;
  final ValueChanged<String> editName,
      chooseFaction,
      chooseAlly,
      add,
      remove,
      inspect;
  final VoidCallback fill, clear;
  final VoidCallback? delete;

  @override
  Widget build(BuildContext context) {
    final counts = deck.counts;
    final hq = pack.rules.factions[deck.faction]?.hq;
    final partner = deck.partner(pack.rules);
    Widget dropdown(bool ally) {
      final selected = ally ? partner : deck.faction;
      final choices = [
        if (ally) '',
        for (final f in pack.rules.factions.values)
          if (ally ? f.id != deck.faction : !f.allyOnly) f.id,
      ];
      return Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              context.tr(ally ? 'deck.partner' : 'deck.main'),
              style: const TextStyle(fontSize: 12, color: Tone.secondary),
            ),
            DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                key: ValueKey(ally ? 'ally-faction' : 'main-faction'),
                isExpanded: true,
                value: choices.contains(selected)
                    ? selected
                    : (ally ? '' : null),
                onChanged: (v) {
                  if (v != null) (ally ? chooseAlly : chooseFaction)(v);
                },
                items: [
                  for (final id in choices)
                    DropdownMenuItem(
                      value: id,
                      child: Text(
                        id.isEmpty ? context.tr('deck.noAlly') : pack.name(id),
                        style: heading(
                          14,
                          color: id.isEmpty
                              ? Tone.secondary
                              : factionColor(pack, id),
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    final list = counts.keys.toList()
      ..sort(
        (a, b) => (pack.rules.cards[a]?.cost ?? -1).compareTo(
          pack.rules.cards[b]?.cost ?? -1,
        ),
      );
    final problem = deck.inspect(pack.rules).firstOrNull;
    final color = problem == null ? Tone.mint : Tone.gold;
    return ColoredBox(
      color: const Color(0xec0f1f21),
      child: ListView(
        key: const PageStorageKey('deck-scroll'),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
        children: [
          Row(
            children: [
              Expanded(
                child: TextField(
                  key: const ValueKey('deck-name'),
                  controller: name,
                  onChanged: editName,
                  maxLength: 36,
                  decoration: InputDecoration(
                    labelText: context.tr('deck.name'),
                    counterText: '',
                  ),
                ),
              ),
              if (delete != null)
                IconButton(
                  key: const ValueKey('delete-deck'),
                  onPressed: delete,
                  tooltip: context.tr('delete'),
                  icon: const Icon(Icons.delete_outline, color: Tone.red),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              dropdown(false),
              const SizedBox(width: 12),
              dropdown(true),
            ],
          ),
          if (hq != null && hq.isNotEmpty)
            Container(
              margin: const EdgeInsets.only(bottom: 9),
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
              decoration: BoxDecoration(
                color: Tone.ground,
                borderRadius: corners,
                border: Border(
                  left: BorderSide(
                    color: factionColor(pack, deck.faction),
                    width: 3,
                  ),
                ),
              ),
              child: Row(
                children: [
                  const Icon(Icons.fort_outlined, color: Tone.gold, size: 17),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      pack.name(hq),
                      style: heading(13),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Text(
                    context.tr('deck.total', deck.cards.length + 1),
                    style: const TextStyle(color: Tone.gold, fontSize: 12),
                  ),
                ],
              ),
            ),
          Text(
            context.tr('deck.rules'),
            style: const TextStyle(
              fontSize: 12,
              color: Tone.secondary,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 15),
          Row(
            children: [
              Text(
                context.tr('deck.count', deck.cards.length),
                key: const ValueKey('deck-total'),
                style: figures(24, color: color),
              ),
              const Spacer(),
              Text(
                context.tr('deck.ally', deck.alliedCount(pack.rules)),
                style: const TextStyle(color: Tone.secondary, fontSize: 13),
              ),
              const SizedBox(width: 12),
              IconButton(
                key: const ValueKey('clear-list'),
                onPressed: deck.cards.isEmpty ? null : clear,
                tooltip: context.tr('deck.clear'),
                icon: const Icon(Icons.playlist_remove),
              ),
            ],
          ),
          Row(
            children: [
              Expanded(
                child: Text(switch (problem) {
                  null => context.tr('deck.ready'),
                  DeckIssue.size when deck.cards.length < deckSize =>
                    context.tr('deck.remaining', deckSize - deck.cards.length),
                  _ => context.tr('deck.issue.${problem.name}'),
                }, style: TextStyle(color: color, fontSize: 12)),
              ),
              TextButton.icon(
                key: const ValueKey('fill-list'),
                onPressed: deck.cards.length < deckSize ? fill : null,
                icon: const Icon(Icons.auto_fix_high, size: 17),
                label: Text(context.tr('deck.random')),
              ),
            ],
          ),
          if (list.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 20),
              child: Text(
                context.tr('deck.empty'),
                textAlign: TextAlign.center,
                style: const TextStyle(color: Tone.secondary),
              ),
            ),
          for (final id in list) _row(context, id, counts[id]!),
          const SizedBox(height: 17),
          Text(
            context.tr('deck.curve'),
            style: heading(14, color: Tone.secondary),
          ),
          const SizedBox(height: 8),
          _Curve(values: deck.curve(pack.rules)),
          const SizedBox(height: 9),
        ],
      ),
    );
  }

  Widget _row(BuildContext context, String id, int count) {
    final card = pack.rules.cards[id];
    final forbidden = card?.eliteOutside(deck.faction) ?? false;
    final tint = card != null && !forbidden
        ? factionColor(pack, card.faction)
        : Tone.red;
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Material(
        color: Tone.panel,
        borderRadius: corners,
        child: Row(
          children: [
            Container(width: 4, height: 41, color: tint),
            Expanded(
              child: InkWell(
                onTap: card != null ? () => inspect(id) : null,
                child: Row(
                  children: [
                    SizedBox(
                      width: 34,
                      height: 40,
                      child: Center(
                        child: Text(
                          card == null ? '?' : '${card.cost}',
                          style: figures(19, color: Tone.gold),
                        ),
                      ),
                    ),
                    if (forbidden)
                      Tooltip(
                        message: context.tr('deck.issue.allyElite'),
                        child: const Icon(
                          Icons.error_outline,
                          color: Tone.red,
                          size: 16,
                        ),
                      ),
                    Expanded(
                      child: Text(
                        pack.name(id),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: heading(
                          13,
                          spacing: .2,
                          color: forbidden ? Tone.red : Tone.paper,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            _small(id, Icons.remove, 'deck.less', context, () => remove(id)),
            Text('$count', style: figures(17)),
            _small(
              id,
              Icons.add,
              'deck.add',
              context,
              deck.additionIssue(pack.rules, id) == null ? () => add(id) : null,
            ),
          ],
        ),
      ),
    );
  }

  Widget _small(
    String id,
    IconData icon,
    String hint,
    BuildContext context,
    VoidCallback? tap,
  ) => IconButton(
    key: ValueKey('$hint-$id'),
    tooltip: context.tr(hint),
    icon: Icon(icon, size: 18),
    onPressed: tap,
    padding: EdgeInsets.zero,
    constraints: const BoxConstraints.tightFor(width: 36, height: 40),
    style: IconButton.styleFrom(
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    ),
  );
}

class _Curve extends StatelessWidget {
  const _Curve({required this.values});
  final List<int> values;
  @override
  Widget build(BuildContext context) {
    final largest = math.max(1, values.reduce(math.max));
    return SizedBox(
      height: 97,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (final (i, n) in values.indexed)
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Text(
                    '$n',
                    style: figures(15, color: n == 0 ? Tone.dim : Tone.paper),
                  ),
                  const SizedBox(height: 6),
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 195),
                    height: 2 + 46 * n / largest,
                    width: 20,
                    color: n > 0 ? Tone.brass : Tone.stroke,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    i == 6 ? '6+' : '$i',
                    style: figures(15, color: Tone.secondary),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
