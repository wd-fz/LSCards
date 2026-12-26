import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../../core/core.dart';
import '../style.dart';
import '../words.dart';
import 'insignia.dart';
import 'field_badge.dart';

const _paper = Color(0xfff2e8cf);
const _black = Color(0xff142322);
const _brass = Color(0xffcead70);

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
    final unit = card.kind.isUnit;
    final stats = live;
    final displayText = stats?.suppressed == true
        ? context.tr('battle.suppressed')
        : description;
    final hq = card.kind == CardKind.headquarters;
    final ink = fieldInk(card.faction, tint);
    final rarity = card.collectible ? card.rarity : null;
    final elite = rarity == Rarity.elite;
    final short =
        card.traits.isNotEmpty &&
        card.abilities.isEmpty &&
        description.runes.length <= 10 &&
        !description.contains('\n');
    final long =
        description.runes.length > 27 ||
        '\n'.allMatches(description).length > 1;
    final size = short
        ? 15.0
        : long
        ? 11.45
        : 12.55;
    final margin = unit || hq ? 39.0 : 22.0;
    final rank = switch (rarity) {
      Rarity.limited => const Color(0xffc1e8f8),
      Rarity.special => const Color(0xffe3cbff),
      Rarity.elite => const Color(0xffffd381),
      _ => _paper,
    };
    // Complex mod cards may have several separate conditions and triggers.
    // Lay out against the full text area first, then scale only if needed.
    final body = displayText.trim().isEmpty
        ? CustomPaint(
            size: const Size(112, 46),
            painter: _Seal(card.faction, ink.withValues(alpha: .75)),
          )
        : Text(
            displayText,
            textAlign: TextAlign.center,
            maxLines: long ? 6 : 4,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: 'HarborSans',
              color: stats?.suppressed == true
                  ? const Color(0xff943822)
                  : short
                  ? ink
                  : _black,
              letterSpacing: short ? .6 : 0,
              fontSize: size,
              height: long ? 1.15 : 1.22,
              fontWeight: FontWeight.w700,
            ),
          );
    final legend = long
        ? FittedBox(
            fit: BoxFit.scaleDown,
            child: SizedBox(width: 152, child: body),
          )
        : body;
    return ColoredBox(
      color: _paper,
      child: Stack(
        children: [
          Positioned(left: 4, right: 4, top: 4, height: 114, child: art),
          Positioned.fill(
            child: CustomPaint(painter: _Border(ink, tint, elite)),
          ),
          Positioned(
            left: 9,
            right: 9,
            top: 93,
            height: 21,
            child: Row(
              children: [
                CustomPaint(
                  painter: BranchMark(card.kind, _paper),
                  size: const Size.square(18),
                ),
                const SizedBox(width: 3),
                Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        context.tr('kind.${card.kind.name}'),
                        style: heading(11.5, spacing: .65, color: _paper),
                      ),
                    ),
                  ),
                ),
                if (rarity != null) ...[
                  CustomPaint(
                    painter: _Rank(rarity, rank),
                    size: const Size(16, 13),
                  ),
                  const SizedBox(width: 2),
                  Text(
                    context.tr('rarity.${rarity.name}'),
                    style: heading(11.2, spacing: .3, color: rank),
                  ),
                ],
              ],
            ),
          ),
          Positioned(
            left: 12,
            right: 12,
            top: 115,
            height: 28,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                title,
                style: heading(
                  17.1,
                  spacing: .7,
                  color: elite ? const Color(0xffffdfa0) : _paper,
                ),
              ),
            ),
          ),
          Positioned(
            left: 11,
            right: 11,
            top: 146,
            bottom: 35,
            child: Center(child: legend),
          ),
          Positioned(
            left: margin,
            right: margin,
            bottom: 6,
            height: 25,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CustomPaint(
                    painter: NationSeal(card.faction, ink),
                    size: const Size.square(17),
                  ),
                  const SizedBox(width: 3),
                  Text(nation, style: heading(11.8, spacing: .4, color: ink)),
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
          if (!hq)
            Positioned(left: 5, top: 2, child: FieldStat.cost(card.cost)),
          if (unit)
            Positioned(
              top: 6,
              right: 6,
              child: OperationBadge(card.operation, scale: 1),
            ),
          if (unit)
            Positioned(
              bottom: 4,
              left: 5,
              child: FieldStat.attack(
                stats?.attack ?? card.attack,
                size: 30,
                raised: stats != null && stats.attack > card.attack,
              ),
            ),
          if (unit || hq)
            Positioned(
              bottom: 4,
              right: 5,
              child: FieldStat.defense(
                stats?.health ?? card.health,
                size: 30,
                raised: stats != null && stats.health > card.health,
                wounded: stats != null && stats.health < stats.maxHealth,
              ),
            ),
        ],
      ),
    );
  }
}

class _Border extends CustomPainter {
  const _Border(this.ink, this.tint, this.elite);
  final Color ink, tint;
  final bool elite;
  @override
  void paint(Canvas c, Size s) {
    final edge = elite ? _brass : const Color(0xffcbc2a7);
    final p = Paint();
    void fill(double x, double y, double w, double h, Color color) {
      c.drawRect(Rect.fromLTWH(x, y, w, h), p..color = color);
    }

    const shadow = Rect.fromLTRB(4, 64, 170, 115);
    c.drawRect(
      shadow,
      Paint()
        ..shader = ui.Gradient.linear(
          shadow.topCenter,
          shadow.bottomCenter,
          const [Color(0x00081113), Color(0x50081113), Color(0xd9081113)],
          const [0, .42, 1],
        ),
    );
    const sheet = Rect.fromLTRB(3, 141, 171, 237);
    c.drawRect(
      sheet,
      Paint()
        ..shader = ui.Gradient.linear(
          sheet.topLeft,
          sheet.bottomRight,
          const [
            Color(0xffd9c9a6),
            Color(0xfff5ecd6),
            Color(0xffeee4c9),
            Color(0xffcfbe98),
          ],
          const [0, .23, .78, 1],
        ),
    );
    // Light survey grid and coastal chart contours printed into the stock.
    final grid = Paint()
      ..color = ink.withValues(alpha: .047)
      ..strokeWidth = .45;
    for (var y = 150.0; y < 235; y += 10) {
      c.drawLine(Offset(3, y), Offset(171, y), grid);
    }
    for (var x = 7.0; x < 171; x += 10) {
      c.drawLine(Offset(x, 144), Offset(x, 237), grid);
    }
    c.save();
    c.clipRect(sheet);
    for (var i = 0; i < 8; i++) {
      final n = i * 5.5;
      c.drawPath(
        Path()
          ..moveTo(184, 147 + n)
          ..cubicTo(144, 145 + n, 159, 172 + n, 132, 176 + n)
          ..cubicTo(77, 185 + n, 159, 236 + n, 75, 237 + n),
        grid
          ..style = PaintingStyle.stroke
          ..color = ink.withValues(alpha: .065)
          ..strokeWidth = .7,
      );
    }
    c.restore();
    fill(1, 115, 172, 28, ink);
    fill(2, 114, 170, 1.2, edge);
    fill(2, 142, 170, 1.25, edge);
    fill(3, 144, 168, .55, ink);
    fill(32, 205, 110, .7, ink.withValues(alpha: .52));
    fill(36, 207, 102, .45, ink.withValues(alpha: .36));
    for (final x in [5.0, 165.0]) {
      fill(x, 119, 4, 20, tint);
      fill(x, 126, 4, 6, ink);
    }
    c.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTRB(2, 2, 172, 238),
        const Radius.circular(3),
      ),
      Paint()
        ..style = PaintingStyle.stroke
        ..color = ink
        ..strokeWidth = 3.4,
    );
    c.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTRB(4, 4, 170, 236),
        const Radius.circular(2),
      ),
      Paint()
        ..style = PaintingStyle.stroke
        ..color = edge
        ..strokeWidth = 1.05,
    );
    if (elite) {
      final pen = Paint()
        ..color = _brass
        ..strokeWidth = .8
        ..style = PaintingStyle.stroke;
      c.drawRect(const Rect.fromLTRB(6, 6, 168, 112), pen);
      for (final x in [12.0, 162.0]) {
        c.drawCircle(Offset(x, 129), 1.4, Paint()..color = _brass);
      }
    }
  }

  @override
  bool shouldRepaint(_Border oldDelegate) =>
      ink != oldDelegate.ink ||
      tint != oldDelegate.tint ||
      elite != oldDelegate.elite;
}

/// A dry stamp fills the writing area on cards without rules text.
class _Seal extends CustomPainter {
  const _Seal(this.faction, this.ink);
  final String faction;
  final Color ink;
  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final stroke = Paint()
      ..color = ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;
    canvas.drawCircle(center, 21, stroke);
    canvas.drawCircle(center, 18, stroke..strokeWidth = .65);
    for (var i = 0; i < 3; i++) {
      final offset = i * 4.0;
      for (final direction in [-1, 1]) {
        canvas.drawLine(
          center + Offset(24.0 * direction, offset - 4),
          center + Offset((54 - i * 6.0) * direction, offset - 4),
          stroke..strokeWidth = i == 0 ? 2.8 : 1.4,
        );
      }
    }
    canvas.save();
    canvas.translate(center.dx - 13, center.dy - 13);
    NationSeal(faction, ink).paint(canvas, const Size.square(26));
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Seal oldDelegate) =>
      oldDelegate.ink != ink || oldDelegate.faction != faction;
}

class _Rank extends CustomPainter {
  const _Rank(this.rarity, this.color);
  final Rarity rarity;
  final Color color;
  @override
  void paint(Canvas c, Size size) {
    final p = Paint()..color = color;
    if (rarity == Rarity.elite) {
      final star = Path();
      for (var i = 0; i < 10; i++) {
        final a = i * math.pi / 5;
        final r = i.isEven ? 7 : 3.3;
        final x = 8 + math.sin(a) * r;
        final y = 7 - math.cos(a) * r;
        if (i == 0) {
          star.moveTo(x, y);
        } else {
          star.lineTo(x, y);
        }
      }
      c.drawPath(star..close(), p);
    } else {
      for (var i = 0; i <= rarity.index; i++) {
        final x = 10 - i * 4.4;
        c.drawPath(
          Path()
            ..moveTo(x, 11)
            ..lineTo(x + 3, 2)
            ..lineTo(x + 6, 2)
            ..lineTo(x + 3, 11)
            ..close(),
          p,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_Rank oldDelegate) =>
      rarity != oldDelegate.rarity || color != oldDelegate.color;
}
