import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../deck/deck.dart';
import '../../deck/draft.dart';
import '../../pack/kpack.dart';
import '../cards/battle_card.dart';
import '../cards/inspect.dart';
import '../cards/rule_text.dart';
import '../style.dart';
import '../words.dart';

class DraftScreen extends StatefulWidget {
  const DraftScreen({super.key, required this.pack, required this.initial});
  final KPack pack;
  final Draft initial;

  @override
  State<DraftScreen> createState() => _DraftScreenState();
}

class _DraftScreenState extends State<DraftScreen> {
  late final List<Draft> _rounds = [widget.initial];
  Draft get round => _rounds.last;
  KPack get pack => widget.pack;
  void _undo() => setState(() => _rounds.removeLast());
  void _choose(int index) => setState(() => _rounds.add(round.choose(index)));

  @override
  Widget build(BuildContext context) {
    final deck = round.deck;
    final count = deck.cards.length;
    final complete = round.complete;
    final faction = deck.faction;
    final hint = complete
        ? 'draft.full'
        : round.offers.isEmpty
        ? 'deck.insufficient'
        : 'draft.note';
    return PopScope<Deck>(
      canPop: _rounds.length == 1,
      onPopInvokedWithResult: (didPop, _) async {
        if (!didPop &&
            await ask(
              context,
              context.tr('draft.leave'),
              context.tr('draft.leaveBody'),
            ) &&
            context.mounted) {
          Navigator.pop(context);
        }
      },
      child: FieldPage(
        title: context.tr('deck.draft'),
        subtitle: 'DRAFT',
        actions: [
          IconButton(
            key: const ValueKey('draft-undo'),
            onPressed: _rounds.length > 1 ? _undo : null,
            tooltip: context.tr('draft.undo'),
            icon: const Icon(Icons.undo),
          ),
          IconButton(
            key: const ValueKey('draft-chosen'),
            tooltip: context.tr('draft.chosen'),
            icon: const Icon(Icons.style_outlined),
            onPressed: count == 0
                ? null
                : () => showDialog<void>(
                    context: context,
                    builder: (c) => PileStrip(
                      pack: pack,
                      ids: deck.cards,
                      title: context.tr('draft.chosen'),
                    ),
                  ),
          ),
        ],
        body: LayoutBuilder(
          builder: (context, c) {
            final narrow = c.maxWidth < 620;
            final short = c.maxHeight < 510;
            final cardWidth = math
                .min(
                  math.min(
                    (c.maxWidth - 70) / 3,
                    (c.maxHeight - 127) * BattleCardWidget.ratio,
                  ),
                  230.0,
                )
                .clamp(100.0, 230.0);
            return Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(
                  vertical: 10,
                  horizontal: 14,
                ),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 785),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              deck.partner(pack.rules) == null
                                  ? pack.name(faction)
                                  : context.tr(
                                      'deck.coalition',
                                      pack.name(faction),
                                      pack.name(deck.partner(pack.rules)!),
                                    ),
                              overflow: TextOverflow.ellipsis,
                              style: heading(
                                narrow ? 15 : 19,
                                color: factionColor(pack, faction),
                              ),
                            ),
                          ),
                          Text(
                            context.tr(
                              'deck.ally',
                              deck.alliedCount(pack.rules),
                            ),
                            style: const TextStyle(
                              color: Tone.secondary,
                              fontSize: 12,
                            ),
                          ),
                          const SizedBox(width: 15),
                          Text(
                            context.tr('deck.count', count),
                            style: figures(20, color: Tone.gold),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      LinearProgressIndicator(
                        value: count / deckSize,
                        backgroundColor: Tone.high,
                      ),
                      SizedBox(height: short ? 7 : 16),
                      Text(
                        context.tr(hint),
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Tone.paper),
                      ),
                      SizedBox(height: short ? 7 : 18),
                      if (complete)
                        FilledButton.icon(
                          key: const ValueKey('draft-use'),
                          onPressed: () => Navigator.pop(context, deck),
                          icon: const Icon(Icons.done_all),
                          label: Text(context.tr('draft.return')),
                        )
                      else if (narrow && !short)
                        for (final (i, id) in round.offers.indexed) _tile(i, id)
                      else
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                          children: [
                            for (final (i, id) in round.offers.indexed)
                              Flexible(
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 5,
                                  ),
                                  child: SizedBox(
                                    width: cardWidth,
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        MouseRegion(
                                          cursor: SystemMouseCursors.click,
                                          child: GestureDetector(
                                            key: ValueKey('offer-$i'),
                                            onLongPress: () =>
                                                inspectCard(context, pack, id),
                                            onSecondaryTap: () =>
                                                inspectCard(context, pack, id),
                                            onTap: () => _details(i, id),
                                            child: AspectRatio(
                                              aspectRatio:
                                                  BattleCardWidget.ratio,
                                              child: BattleCardWidget(
                                                key: ValueKey((count, i)),
                                                pack: pack,
                                                card: pack.rules[id],
                                              ),
                                            ),
                                          ),
                                        ),
                                        if (!short) ...[
                                          const SizedBox(height: 10),
                                          Text(
                                            pack.name(pack.rules[id].faction),
                                            style: heading(
                                              13,
                                              color: factionColor(
                                                pack,
                                                pack.rules[id].faction,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(height: 6),
                                          OutlinedButton(
                                            key: ValueKey('offer-pick-$i'),
                                            onPressed: () => _choose(i),
                                            child: Text(
                                              context.tr('draft.try'),
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  void _details(int i, String id) => inspectCard(
    context,
    pack,
    id,
    actions: (c) => FilledButton(
      key: ValueKey('inspect-pick-$i'),
      onPressed: () {
        Navigator.pop(c);
        _choose(i);
      },
      child: Text(c.tr('draft.try')),
    ),
  );

  Widget _tile(int i, String id) {
    final card = pack.rules[id];
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Material(
        color: Tone.panel,
        borderRadius: corners,
        child: InkWell(
          key: ValueKey('offer-$i'),
          onLongPress: () => inspectCard(context, pack, id),
          onTap: () => _details(i, id),
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Row(
              children: [
                SizedBox(
                  width: 126 * BattleCardWidget.ratio,
                  height: 126,
                  child: BattleCardWidget(
                    key: ValueKey((round.deck.cards.length, i)),
                    pack: pack,
                    card: card,
                    tilt: false,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(pack.name(id), style: heading(15)),
                      const SizedBox(height: 5),
                      Text(
                        pack.name(card.faction),
                        style: TextStyle(
                          color: factionColor(pack, card.faction),
                          fontSize: 12,
                        ),
                      ),
                      const SizedBox(height: 5),
                      cardRules(
                        context,
                        pack.description(id),
                        maxLines: 4,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          color: Tone.secondary,
                          height: 1.35,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  key: ValueKey('offer-pick-$i'),
                  tooltip: context.tr('draft.try'),
                  icon: const Icon(Icons.add_circle_outline),
                  onPressed: () => _choose(i),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
