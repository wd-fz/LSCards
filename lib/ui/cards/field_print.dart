import 'package:material_ui/material_ui.dart';

import '../../core/core.dart';
import '../../pack/kpack.dart';
import '../style.dart';
import '../words.dart';
import 'faction_mark.dart';
import 'field_badge.dart';
import 'insignia.dart';
import 'rule_text.dart';
import 'stock.dart';

/// Gameplay coordinates are in the 200 × 280 print, including PNG exports.
class PrintLayout {
  const PrintLayout(this.kind);
  final CardKind kind;
  bool get unit => kind.isUnit;
  bool get headquarters => kind == CardKind.headquarters;
  static const cost = Rect.fromLTWH(4, 4, 34, 34);
  static const action = Rect.fromLTWH(39, 19, 19, 19);
  static const attack = Rect.fromLTWH(16, 169, 34, 34);
  static const defense = Rect.fromLTWH(150, 169, 34, 34);
  static const crest = Rect.fromLTWH(163, 4, 33, 34);
  Rect get name => Rect.fromLTRB(unit ? 59 : 39, 4, 162, 38);
  Rect get art => Rect.fromLTRB(4, 39, 196, unit || headquarters ? 188 : 158);
  Rect get type => Rect.fromCenter(
    center: Offset(100, art.bottom),
    width: headquarters ? 50 : 55,
    height: headquarters ? 42 : 28,
  );
  Rect get description =>
      Rect.fromLTRB(9, type.bottom + 4, 191, headquarters ? 275 : 249);
}

/// One print is shared by hand, inspection, deck builder and workshop.
class FieldPrint extends StatelessWidget {
  const FieldPrint({
    super.key,
    required this.card,
    required this.pack,
    this.live,
    this.library,
    required this.title,
    required this.description,
    required this.mountain,
    this.resistance,
    required this.known,
    this.reserved = false,
    required this.morale,
    required this.art,
    required this.tint,
  });

  final CardDef card;
  final KPack pack;
  final Piece? live;
  final Map<String, ScriptKeyword>? library;
  final String title, description;
  final int mountain, morale;
  final ResistanceEntry? resistance;
  final bool known, reserved;
  final Widget art;
  final Color tint;

  Widget _signal(IconData icon, String text, Color color) => DecoratedBox(
    decoration: Stock.plaque(),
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
    final frame = PrintLayout(card.kind);
    final hq = frame.headquarters;
    final stats = live;
    final defense = card.health + (frame.unit ? mountain : 0);
    final suppressed = stats?.suppressed == true;
    final text = suppressed
        ? context.tr('battle.suppressed')
        : hq
        ? [
            context.tr('battle.hqDefense', card.health),
            if (description.isNotEmpty) description,
          ].join('\n')
        : description;
    final rank = context.tr('rarity.${card.rarity.name}');
    Widget panel(Rect rect, Widget content, {Color color = Stock.ink}) =>
        Positioned.fromRect(
          rect: rect,
          child: ColoredBox(color: color, child: content),
        );
    return CustomPaint(
      painter: const CardStock(),
      child: Stack(
        children: [
          Positioned.fromRect(rect: frame.art, child: art),
          if (hq)
            panel(
              PrintLayout.cost,
              const Padding(
                padding: EdgeInsets.all(3),
                child: CustomPaint(
                  painter: BranchMark(CardKind.headquarters, Stock.ivory),
                ),
              ),
              color: Stock.black,
            )
          else
            panel(
              PrintLayout.cost,
              FieldStat.cost(card.cost, reserved: reserved),
              color: reserved ? Stock.amber : Stock.black,
            ),
          if (frame.unit) ...[
            panel(
              const Rect.fromLTWH(39, 4, 19, 15),
              FittedBox(
                child: Text('K', style: figures(15, color: Stock.paper)),
              ),
            ),
            panel(PrintLayout.action, OperationBadge.printed(card.operation)),
          ],
          panel(
            frame.name,
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  title,
                  maxLines: 1,
                  style: heading(16.5, spacing: .3, color: Stock.ivory),
                ),
              ),
            ),
            color: Color.lerp(Stock.ink, tint, .065)!,
          ),
          panel(
            PrintLayout.crest,
            FactionMark(
              pack: pack,
              faction: card.faction,
              size: 33,
              embedded: true,
            ),
            color: Color.lerp(Stock.black, tint, .16)!,
          ),
          if (frame.unit)
            Positioned.fromRect(
              rect: PrintLayout.attack,
              child: FieldStat.attack(
                stats?.attack ?? card.attack + mountain,
                base: card.attack,
              ),
            ),
          if (frame.unit || hq)
            Positioned.fromRect(
              rect: hq ? frame.type : PrintLayout.defense,
              child: FieldStat.defense(
                stats?.health ?? resistance?.healthAfter(defense) ?? defense,
                base: card.health,
                maximum:
                    stats?.maxHealth ?? defense + (resistance?.defense ?? 0),
                headquarters: hq,
              ),
            ),
          if (!hq)
            Positioned.fromRect(
              rect: frame.type,
              child: BranchBadge(card.kind),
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
                  library: library ?? pack.rules.keywords,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: suppressed ? const Color(0xff832615) : Stock.ink,
                    fontSize: text.length > 24 ? 12.5 : 14,
                    fontWeight: FontWeight.w400,
                    height: 1.24,
                  ),
                ),
              ),
            ),
          ),
          if (card.collectible)
            Positioned(
              left: 68,
              top: 251,
              width: 64,
              height: 22,
              child: Semantics(
                label: rank,
                child: CustomPaint(painter: RankMark(card.rarity)),
              ),
            ),
          if (mountain > 0 ||
              known ||
              morale > 0 ||
              (resistance?.damage ?? 0) > 0 ||
              (resistance?.defense ?? 0) > 0)
            Positioned(
              top: frame.art.top + 3,
              left: 8,
              right: 8,
              child: Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (known)
                        _signal(
                          Icons.visibility,
                          context.tr('battle.known'),
                          Stock.amber,
                        ),
                      if (mountain > 0)
                        _signal(
                          Icons.terrain,
                          '+$mountain/+$mountain',
                          Tone.mint,
                        ),
                      if (resistance case final entry?
                          when entry.damage > 0 || entry.defense > 0)
                        _signal(
                          Icons.local_fire_department,
                          entry.defense > 0
                              ? context.tr(
                                  'battle.resistanceDefense',
                                  entry.defense,
                                )
                              : context.tr(
                                  'battle.resistanceDamage',
                                  entry.damage,
                                ),
                          entry.defense > 0 ? Tone.mint : Tone.red,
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
      ),
    );
  }
}
