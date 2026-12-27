import 'package:material_ui/material_ui.dart';

import '../../pack/kpack.dart';
import 'battle_card.dart';
import 'inspect.dart';

/// Last publicly played cards. For an older record without a summary,
/// show the two headquarters without decoding an entire replay in build().
class CardTrail extends StatelessWidget {
  const CardTrail({
    super.key,
    required this.pack,
    required this.ids,
    required this.factions,
  });
  final KPack pack;
  final List<String> ids, factions;

  @override
  Widget build(BuildContext context) {
    final cards =
        (ids.isNotEmpty
                ? ids
                : factions.map((id) => pack.rules.factions[id]?.hq))
            .whereType<String>()
            .where((id) => pack.rules.resolve(id) != null)
            .toList();
    if (cards.isEmpty) return const SizedBox.shrink();
    return LayoutBuilder(
      builder: (context, c) {
        final count = (c.maxWidth / 41).floor().clamp(0, cards.length);
        if (count == 0) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Row(
            children: [
              for (final id in cards.skip(cards.length - count))
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => inspectCard(context, pack, id),
                  child: Padding(
                    padding: const EdgeInsets.only(right: 4),
                    child: SizedBox(
                      width: 37,
                      height: 52,
                      child: BattleCardWidget(
                        pack: pack,
                        card: pack.rules[id],
                        tilt: false,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}
