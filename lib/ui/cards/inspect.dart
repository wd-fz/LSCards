import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/core.dart';
import '../../pack/kpack.dart';
import '../style.dart';
import '../words.dart';
import 'battle_card.dart';

Future<void> inspectCard(
  BuildContext context,
  KPack pack,
  String id, {
  Piece? piece,
  Widget Function(BuildContext context)? actions,
}) => showDialog<void>(
  context: context,
  builder: (c) {
    final card = pack.rules[id];
    final traits = piece?.traits ?? card.traits;
    final narrow = MediaQuery.sizeOf(c).width < 560;
    final picture = SizedBox(
      width: narrow ? 178 : 210,
      child: AspectRatio(
        aspectRatio: BattleCardWidget.ratio,
        child: BattleCardWidget(pack: pack, card: card),
      ),
    );
    final detail = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(pack.name(id), style: heading(21)),
        const SizedBox(height: 8),
        Text(
          '${pack.name(card.faction)}  ·  ${c.tr('kind.${card.kind.name}')}',
          style: TextStyle(color: factionColor(pack, card.faction)),
        ),
        const SizedBox(height: 14),
        if (piece != null)
          Text(
            '${c.tr('battle.strength')} ${piece.attack}   /   ${c.tr('battle.defense')} ${piece.health} / ${piece.maxHealth}',
            style: const TextStyle(
              color: Tone.gold,
              fontWeight: FontWeight.bold,
            ),
          ),
        if (pack.description(id).isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              pack.description(id),
              style: const TextStyle(height: 1.52, color: Tone.paper),
            ),
          ),
        const SizedBox(height: 12),
        Text(
          c.tr('help.${card.kind.name}'),
          style: const TextStyle(
            color: Tone.secondary,
            height: 1.45,
            fontSize: 13,
          ),
        ),
        for (final t in traits)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              '${c.tr('trait.${t.name}')}  ·  ${c.tr('help.${t.name}', piece?.armor ?? card.armor)}',
              style: const TextStyle(
                color: Tone.gold,
                height: 1.4,
                fontSize: 13,
              ),
            ),
          ),
      ],
    );
    return Dialog(
      insetPadding: const EdgeInsets.all(14),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 600),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (narrow) ...[
                picture,
                const SizedBox(height: 15),
                detail,
              ] else
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    picture,
                    const SizedBox(width: 22),
                    Expanded(child: detail),
                  ],
                ),
              const SizedBox(height: 18),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.pop(c),
                    child: Text(c.tr('close')),
                  ),
                  if (actions != null) ...[
                    const SizedBox(width: 8),
                    Flexible(child: actions(c)),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  },
);

class PileStrip extends StatelessWidget {
  const PileStrip({
    super.key,
    required this.pack,
    required this.ids,
    required this.title,
  });
  final KPack pack;
  final List<String> ids;
  final String title;

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(title),
    content: SizedBox(
      width: math.min(MediaQuery.sizeOf(context).width * .8, 420),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (ids.isEmpty) Text(context.tr('battle.empty')),
            for (final id in ids.reversed)
              ListTile(
                onTap: () => inspectCard(context, pack, id),
                title: Text(pack.name(id)),
                dense: true,
                leading: Icon(
                  kindIcon(pack.rules[id].kind),
                  color: factionColor(pack, pack.rules[id].faction),
                ),
                trailing: Text(
                  '${pack.rules[id].cost}',
                  style: figures(18, color: Tone.gold),
                ),
              ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(context.tr('close')),
      ),
    ],
  );
}
