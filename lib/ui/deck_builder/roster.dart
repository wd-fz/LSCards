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
  final ValueChanged<String> editName, chooseFaction, add, remove, inspect;
  final VoidCallback fill, clear;
  final VoidCallback? delete;

  @override
  Widget build(BuildContext context) {
    final counts = deck.counts;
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
          const SizedBox(height: 6),
          Row(
            children: [
              Text(
                context.tr('deck.main'),
                style: const TextStyle(fontSize: 13, color: Tone.secondary),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<String>(
                    key: const ValueKey('main-faction'),
                    isExpanded: true,
                    value: pack.rules.factions.containsKey(deck.faction)
                        ? deck.faction
                        : null,
                    onChanged: (v) {
                      if (v != null) chooseFaction(v);
                    },
                    items: [
                      for (final faction in pack.rules.factions.keys)
                        DropdownMenuItem(
                          value: faction,
                          child: Text(
                            pack.name(faction),
                            style: heading(
                              15,
                              color: factionColor(pack, faction),
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ],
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
                child: Text(
                  context.tr(
                    problem == null
                        ? 'deck.ready'
                        : 'deck.issue.${problem.name}',
                  ),
                  style: TextStyle(color: color, fontSize: 12),
                ),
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
    final tint = card != null ? factionColor(pack, card.faction) : Tone.red;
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
                    Expanded(
                      child: Text(
                        pack.name(id),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: heading(13, spacing: .2),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            _small(id, Icons.remove, 'deck.less', context, () => remove(id)),
            Text('$count', style: figures(17)),
            _small(id, Icons.add, 'deck.add', context, () => add(id)),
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
    VoidCallback tap,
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
