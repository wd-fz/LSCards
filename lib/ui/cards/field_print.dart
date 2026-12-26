import 'package:material_ui/material_ui.dart';

import '../../core/core.dart';
import '../../pack/kpack.dart';
import 'faction_mark.dart';
import '../style.dart';
import '../words.dart';
import 'card_frame.dart';
import 'insignia.dart';
import 'rule_text.dart';
import 'field_badge.dart';

const _black = Color(0xff142322);

/// Dark printed inks sit on the same cream stock even for custom factions
/// with very light UI colours. The narrow bars retain the creator's swatch.
Color fieldInk(String faction, Color tint) => switch (faction) {
  'tide' => const Color(0xff174854),
  'ridge' => const Color(0xff803c26),
  'river' => const Color(0xff715320),
  'ember' => const Color(0xff892f29),
  'pine' => const Color(0xff315530),
  'dune' => const Color(0xff8b532f),
  'reef' => const Color(0xff146051),
  'frost' => const Color(0xff365777),
  'forge' => const Color(0xff50483d),
  'dusk' => const Color(0xff534368),
  _ => Color.alphaBlend(tint.withValues(alpha: .32), _black),
};

/// One matrix for inspection, the builder, printed hand and workshop.
class FieldPrint extends StatelessWidget {
  const FieldPrint({
    super.key,
    required this.card,
    required this.pack,
    this.live,
    required this.title,
    required this.description,
    required this.nation,
    required this.mountain,
    required this.known,
    required this.morale,
    required this.art,
    required this.tint,
  });

  final CardDef card;
  final KPack pack;
  final Piece? live;
  final String title, description, nation;
  final int mountain, morale;
  final bool known;
  final Widget art;
  final Color tint;

  Widget _signal(IconData icon, String text, Color color) => DecoratedBox(
    decoration: BoxDecoration(
      color: const Color(0xf6122324),
      border: Border.all(color: color),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: color, size: 16),
          const SizedBox(width: 3),
          Text(text, style: figures(15, color: color)),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final frame = CardFrame(isUnit: card.kind.isUnit, tint: tint);
    final kind = context.tr('kind.${card.kind.name}');
    final rarity = context.tr('rarity.${card.rarity.name}');
    final hq = card.kind == CardKind.headquarters;

    final stats = live;
    final suppressed = stats?.suppressed == true;
    final text = suppressed
        ? context.tr('battle.suppressed')
        : hq && description.isEmpty
        ? stats == null
              ? context.tr('battle.hqDefense', card.health)
              : "${context.tr('battle.defense')} ${stats.health}"
        : description;
    final factionInk = Color.lerp(tint, Tone.paper, .45)!;
    final rank = switch (card.rarity) {
      Rarity.limited => const Color(0xffc1e8f8),
      Rarity.special => const Color(0xffe3cbff),
      Rarity.elite => const Color(0xffffd381),
      _ => Tone.paper,
    };
    return Stack(
      children: [
        Positioned.fromRect(rect: frame.art, child: art),
        Positioned.fill(child: CustomPaint(painter: frame)),
        Positioned(
          top: 6,
          right: 6,
          child: FactionMark(pack: pack, faction: card.faction, size: 31),
        ),
        Positioned.fromRect(
          rect: const EdgeInsets.symmetric(
            horizontal: 10,
            vertical: 2,
          ).deflateRect(frame.name),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(title, maxLines: 1, style: heading(17, spacing: .4)),
          ),
        ),
        Positioned.fromRect(
          rect: frame.description,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: SizedBox(
              width: frame.description.width,
              child: cardRules(
                context,
                text,
                textAlign: TextAlign.center,
                maxLines: 6,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: suppressed ? const Color(0xff943822) : _black,
                  fontSize: frame.isUnit && text.length > 16 ? 12 : 13,
                  height: 1.1,
                  fontWeight: FontWeight.w400,
                ),
              ),
            ),
          ),
        ),

        Positioned.fromRect(
          rect: CardFrame.cost,
          child: FieldStat.cost(hq ? null : card.cost),
        ),
        if (frame.isUnit) ...[
          Positioned.fromRect(
            rect: CardFrame.action,
            child: OperationBadge.printed(card.operation),
          ),
          Positioned.fromRect(
            rect: CardFrame.attack,
            child: FieldStat.attack(
              stats?.attack ?? card.attack,
              raised: stats != null && stats.attack > card.attack,
            ),
          ),
          Positioned.fromRect(
            rect: CardFrame.defense,
            child: FieldStat.defense(
              stats?.health ?? card.health,
              raised: stats != null && stats.health > card.health,
              wounded: stats != null && stats.health < stats.maxHealth,
            ),
          ),
        ],
        Positioned.fromRect(
          rect: CardFrame.type.deflate(4),
          child: CustomPaint(painter: BranchMark(card.kind, Tone.paper)),
        ),
        Positioned(
          left: 36,
          right: 115,
          bottom: 6,
          height: 15,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              nation,
              style: heading(11, color: factionInk, spacing: 0),
            ),
          ),
        ),
        Positioned(
          left: 115,
          right: 36,
          bottom: 6,
          height: 15,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              children: [
                Text(kind, style: heading(11, spacing: 0)),
                if (card.collectible) ...[
                  const SizedBox(width: 4),
                  Text(rarity, style: heading(11, color: rank, spacing: 0)),
                ],
              ],
            ),
          ),
        ),
        if (mountain > 0 || known || morale > 0)
          Positioned(
            top: 6,
            left: 41,
            right: 39,
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (known)
                      _signal(
                        Icons.visibility,
                        context.tr('battle.known'),
                        Tone.gold,
                      ),
                    if (mountain > 0)
                      _signal(
                        Icons.terrain,
                        '+$mountain/+$mountain',
                        Tone.mint,
                      ),
                    if (morale > 0)
                      _signal(
                        Icons.fort,
                        context.tr('battle.morale', morale),
                        Tone.red,
                      ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}
