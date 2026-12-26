import 'package:material_ui/material_ui.dart';

import '../../core/core.dart';
import '../../pack/kpack.dart';
import '../cards/battle_card.dart';
import '../cards/card_back.dart';
import '../cards/inspect.dart';
import '../style.dart';
import '../words.dart';

/// Neither row receives private cards. The owner sees exactly which of their
/// cards are public, including when multiple copies share the same title.
class IntelSheet extends StatelessWidget {
  const IntelSheet({super.key, required this.pack, required this.view});
  final KPack pack;
  final PlayerView view;

  @override
  Widget build(BuildContext context) => Dialog(
    key: const ValueKey('intel-sheet'),
    insetPadding: const EdgeInsets.all(12),
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 674),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 6, left: 17, right: 6),
            child: Row(
              children: [
                const Icon(Icons.visibility_outlined, color: Tone.gold),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(context.tr('battle.intel'), style: heading(19)),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close),
                  tooltip: context.tr('close'),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(17),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _row(context, view.opponent, false),
                  const Divider(height: 28),
                  _row(context, view.me, true),
                  const SizedBox(height: 19),
                  Text(
                    context.tr('battle.intelTip'),
                    style: const TextStyle(color: Tone.secondary, height: 1.5),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    ),
  );

  Widget _row(BuildContext c, PublicCommander p, bool mine) {
    final color = mine ? Tone.gold : Tone.mint;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          c.tr(
            mine ? 'battle.knownUs' : 'battle.knownEnemy',
            p.revealed.length,
            p.handCount,
          ),
          style: heading(15, color: color),
        ),
        Wrap(
          spacing: 12,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              c.tr('ui.pileSize', p.deckCount),
              style: const TextStyle(color: Tone.secondary),
            ),
            TextButton.icon(
              icon: const Icon(Icons.delete_outline, size: 17),
              onPressed: () => showDialog<void>(
                context: c,
                builder: (_) => PileStrip(
                  pack: pack,
                  ids: p.discard,
                  title: c.tr('battle.discard'),
                ),
              ),
              label: Text(c.tr('ui.discardSize', p.discard.length)),
            ),
          ],
        ),
        if (p.handCount == 0)
          Text(
            c.tr('battle.intelNone'),
            style: const TextStyle(color: Tone.dim),
          )
        else
          LayoutBuilder(
            builder: (context, box) {
              final n = (box.maxWidth / 93).floor().clamp(2, 6);
              final w = (box.maxWidth - (n - 1) * 7) / n;
              return Wrap(
                spacing: 7,
                runSpacing: 9,
                children: [
                  for (var i = 0; i < p.handCount; i++)
                    SizedBox(
                      width: w,
                      height: w / BattleCardWidget.ratio,
                      child: p.revealed[i] == null
                          ? CardBack(key: ValueKey('unknown-$mine-$i'))
                          : _face(c, p.revealed[i]!, mine, i),
                    ),
                ],
              );
            },
          ),
        if (p.morale > 0) ...[
          const SizedBox(height: 10),
          Text(
            c.tr('battle.moraleCounter', p.morale + 1),
            style: const TextStyle(color: Tone.red),
          ),
        ],
      ],
    );
  }

  Widget _face(BuildContext c, String id, bool mine, int index) => InkWell(
    key: ValueKey('known-$mine-$index'),
    onTap: () => inspectCard(c, pack, id),
    child: BattleCardWidget(card: pack.rules[id], pack: pack, tilt: false),
  );
}
