import 'dart:math' as math;
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../core/core.dart';
import '../../pack/kpack.dart';
import '../style.dart';
import '../words.dart';
import 'art.dart';

Color factionColor(KPack pack, String faction) =>
    pack.rules.factions.keys.firstOrNull == faction ? Tone.cyan : Tone.orange;

IconData kindIcon(CardKind kind) => switch (kind) {
  CardKind.headquarters => Icons.fort_outlined,
  CardKind.infantry => Icons.directions_run_rounded,
  CardKind.tank => Icons.shield_outlined,
  CardKind.artillery => Icons.gps_fixed,
  CardKind.fighter => Icons.flight,
  CardKind.bomber => Icons.airplanemode_active,
  CardKind.order => Icons.description_outlined,
  CardKind.counter => Icons.radar,
};

IconData traitIcon(Trait trait) => switch (trait) {
  Trait.blitz => Icons.bolt,
  Trait.guard => Icons.shield,
  Trait.ambush => Icons.adjust,
  Trait.smoke => Icons.cloud,
  Trait.armor => Icons.security,
  Trait.doubleStrike => Icons.double_arrow,
};

class BattleCardWidget extends StatefulWidget {
  const BattleCardWidget({
    super.key,
    required this.pack,
    required this.card,
    this.unit,
    this.selected = false,
    this.available = false,
    this.tilt = true,
    this.title,
    this.text,
    this.look,
    this.image,
    this.burn = 0,
    this.flash = 0,
  });
  final KPack pack;
  final CardDef card;
  final Piece? unit;
  final bool selected, available, tilt;
  final double burn, flash;
  final String? title, text;
  final Appearance? look;
  final Uint8List? image;

  static const ratio = 174 / 240;

  @override
  State<BattleCardWidget> createState() => _BattleCardWidgetState();
}

class _BattleCardWidgetState extends State<BattleCardWidget> {
  Offset _tilt = Offset.zero;
  void _point(Offset point) {
    if (!mounted) return;
    final size = context.size;
    if (size == null || size.isEmpty) return;
    final t = Offset(
      (point.dx / size.width * 2 - 1).clamp(-1, 1).toDouble(),
      (point.dy / size.height * 2 - 1).clamp(-1, 1).toDouble(),
    );
    if ((_tilt - t).distance > .04) setState(() => _tilt = t);
  }

  void _reset() {
    if (mounted && _tilt != Offset.zero) setState(() => _tilt = Offset.zero);
  }

  @override
  Widget build(BuildContext context) {
    final card = widget.card;
    final unit = widget.unit;
    final pack = widget.pack;
    final look = widget.look ?? pack.style(card.id);
    final tint = factionColor(pack, card.faction);
    final title = widget.title ?? pack.name(card.id);
    final image = CardArt(
      bytes: widget.image ?? pack.files['assets/art/${look.art}'],
      look: look,
      kind: card.kind,
      tint: tint,
      burn: widget.burn,
    );
    final edge = widget.selected
        ? Tone.gold
        : widget.available
        ? Tone.mint
        : look.foil
        ? Tone.brass
        : unit == null
        ? const Color(0xffafa88d)
        : tint;
    final cardFace = unit == null
        ? FittedBox(
            fit: BoxFit.fill,
            child: SizedBox(
              width: 174,
              height: 240,
              child: _PrintedFace(
                card: card,
                title: title,
                description: widget.text ?? pack.description(card.id),
                art: image,
                tint: tint,
                foil: look.foil,
              ),
            ),
          )
        : _TableFace(
            p: unit,
            card: card,
            art: image,
            title: title,
            tint: tint,
            burn: widget.burn,
          );
    final body = Semantics(
      label: title,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: corners,
          boxShadow: [
            if (widget.selected || widget.available)
              BoxShadow(
                color: edge.withValues(alpha: .42),
                blurRadius: widget.selected ? 15 : 7,
              ),
            BoxShadow(
              color: Colors.black.withValues(alpha: .48 * (1 - widget.burn)),
              blurRadius: 7,
              offset: Offset(1 - _tilt.dx * 3, 4 - _tilt.dy * 3),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: corners,
          child: Stack(
            fit: StackFit.expand,
            children: [
              cardFace,
              if (look.foil && widget.burn == 0)
                IgnorePointer(
                  child: TweenAnimationBuilder<double>(
                    key: ValueKey((title, widget.selected)),
                    tween: Tween(begin: 0, end: 1),
                    duration: const Duration(milliseconds: 1450),
                    builder: (context, value, _) =>
                        CustomPaint(painter: FoilPainter(value)),
                  ),
                ),
              if (widget.flash > 0)
                ColoredBox(
                  color: Colors.white.withValues(alpha: widget.flash * .85),
                ),
              DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: corners,
                  border: Border.all(
                    color: edge.withValues(alpha: 1 - widget.burn),
                    width: widget.selected
                        ? 2.8
                        : widget.available
                        ? 2
                        : 1.1,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (!widget.tilt) return body;
    final matrix = Matrix4.identity()
      ..setEntry(3, 2, .0012)
      ..rotateX(-_tilt.dy * .115)
      ..rotateY(_tilt.dx * .115);
    return MouseRegion(
      onExit: (_) => _reset(),
      onHover: (e) => _point(e.localPosition),
      child: Listener(
        onPointerMove: (e) => _point(e.localPosition),
        onPointerUp: (_) => _reset(),
        onPointerCancel: (_) => _reset(),
        child: Transform(
          transform: matrix,
          alignment: Alignment.center,
          child: body,
        ),
      ),
    );
  }
}

class _PrintedFace extends StatelessWidget {
  const _PrintedFace({
    required this.card,
    required this.title,
    required this.description,
    required this.art,
    required this.tint,
    required this.foil,
  });
  final CardDef card;
  final String title, description;
  final Widget art;
  final Color tint;
  final bool foil;

  @override
  Widget build(BuildContext context) {
    final isUnit = card.kind.isUnit;
    final hq = card.kind == CardKind.headquarters;
    return ColoredBox(
      color: const Color(0xffe8dfc5),
      child: Stack(
        children: [
          Positioned(top: 0, left: 0, right: 0, height: 114, child: art),
          Positioned(
            left: 0,
            right: 0,
            top: 86,
            height: 28,
            child: DecoratedBox(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Colors.transparent, Color(0xce0a191b)],
                ),
              ),
              child: Row(
                children: [
                  const SizedBox(width: 8),
                  Icon(kindIcon(card.kind), size: 13, color: Tone.paper),
                  const SizedBox(width: 4),
                  Text(
                    context.tr('kind.${card.kind.name}'),
                    style: heading(11, spacing: .3),
                  ),
                  const Spacer(),
                  if (foil)
                    const Padding(
                      padding: EdgeInsets.only(right: 6),
                      child: Icon(Icons.star, color: Tone.gold, size: 15),
                    ),
                ],
              ),
            ),
          ),
          Positioned(
            top: 114,
            right: 0,
            left: 0,
            height: 3,
            child: ColoredBox(color: tint),
          ),
          Positioned(
            left: 9,
            right: 9,
            top: 119,
            height: 28,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                title,
                style: heading(17, color: Tone.deep, spacing: .3),
              ),
            ),
          ),
          Positioned(
            top: 148,
            left: 10,
            right: 10,
            child: Container(height: 1, color: const Color(0x4034413b)),
          ),
          Positioned(
            left: 10,
            right: 10,
            top: 154,
            bottom: isUnit || hq ? 32 : 9,
            child: Text(
              description,
              textAlign: TextAlign.center,
              maxLines: isUnit || hq ? 4 : 5,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Color(0xff2e3a35),
                fontSize: 11.3,
                height: 1.18,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          if (!hq)
            Positioned(
              top: 5,
              left: 5,
              child: StatBadge(
                text: '${card.cost}',
                color: Tone.gold,
                size: 33,
              ),
            ),
          if (isUnit)
            Positioned(
              top: 6,
              right: 6,
              child: OperationBadge(card.operation, scale: 1),
            ),
          if (isUnit)
            Positioned(
              bottom: 4,
              left: 6,
              child: StatBadge(
                text: '${card.attack}',
                color: const Color(0xffb44c2b),
                size: 28,
              ),
            ),
          if (isUnit || hq)
            Positioned(
              bottom: 4,
              right: 6,
              child: StatBadge(
                text: '${card.health}',
                color: const Color(0xff19625d),
                size: 28,
              ),
            ),
          if (isUnit || hq)
            Positioned(
              left: 37,
              right: 37,
              bottom: 9,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (final t in card.traits.take(5))
                    Icon(traitIcon(t), color: Tone.ground, size: 15),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _TableFace extends StatelessWidget {
  const _TableFace({
    required this.p,
    required this.card,
    required this.art,
    required this.title,
    required this.tint,
    required this.burn,
  });
  final Piece p;
  final CardDef card;
  final Widget art;
  final String title;
  final Color tint;
  final double burn;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      final w = c.maxWidth, h = c.maxHeight;
      final hq = card.kind == CardKind.headquarters;
      final size = math.min(w * .29, h * .32).clamp(15.0, 34.0).toDouble();
      final showName = w > 88 && h > 58;
      final top = math.min(17.0, h * .21);
      final showTraits = w > 55 && h > 50;
      return Stack(
        fit: StackFit.expand,
        children: [
          art,
          Opacity(
            opacity: 1 - burn,
            child: Stack(
              fit: StackFit.expand,
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.black.withValues(alpha: .32),
                        Colors.transparent,
                        Colors.transparent,
                        const Color(0xf7101c1b),
                      ],
                      stops: const [0, .29, .5, 1],
                    ),
                  ),
                ),
                if (hq)
                  Positioned(
                    top: 3,
                    left: 3,
                    child: Icon(
                      Icons.fort,
                      color: Tone.paper,
                      size: top + 3,
                      shadows: const [Shadow(blurRadius: 3)],
                    ),
                  )
                else if (w > 48)
                  Positioned(
                    top: 3,
                    right: 3,
                    child: OperationBadge(card.operation, scale: top / 18),
                  ),
                if (showTraits && !hq)
                  Positioned(
                    top: 3,
                    left: 3,
                    right: top * 2.1,
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (p.suppressed)
                              Icon(Icons.block, size: top, color: Tone.red),
                            for (final t in p.traits)
                              Container(
                                padding: const EdgeInsets.all(1),
                                color: const Color(0xce0c1819),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      traitIcon(t),
                                      size: top,
                                      color: t == Trait.guard
                                          ? Tone.gold
                                          : Tone.paper,
                                    ),
                                    if (t == Trait.armor)
                                      Text('${p.armor}', style: figures(top)),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                if (!hq)
                  Positioned(
                    bottom: 3,
                    left: 3,
                    child: StatBadge(
                      text: '${p.attack}',
                      size: size,
                      color: const Color(0xffb44c2b),
                    ),
                  ),
                Positioned(
                  bottom: 3,
                  right: 3,
                  child: StatBadge(
                    text: '${p.health}',
                    size: hq ? size * 1.13 : size,
                    color: p.health < p.maxHealth
                        ? const Color(0xff964433)
                        : const Color(0xff20675d),
                  ),
                ),
                if (showName || (hq && w > 50))
                  Positioned(
                    bottom: 4,
                    left: hq ? 6 : size + 5,
                    right: size + (hq ? 8 : 5),
                    height: size * .94,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        hq && w < 105 ? 'HQ' : title,
                        style: heading(14, spacing: 0),
                      ),
                    ),
                  ),
                if (p.fresh && !p.has(Trait.blitz) && !hq && w > 50)
                  Positioned(
                    top: top + 6,
                    right: 5,
                    child: Icon(
                      Icons.bedtime_rounded,
                      color: Tone.paper,
                      size: top,
                      shadows: const [Shadow(blurRadius: 3)],
                    ),
                  ),
              ],
            ),
          ),
        ],
      );
    },
  );
}

class StatBadge extends StatelessWidget {
  const StatBadge({
    super.key,
    required this.text,
    required this.color,
    required this.size,
  });
  final String text;
  final Color color;
  final double size;
  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: color,
      shape: BoxShape.circle,
      border: Border.all(color: const Color(0xfff3e1b6), width: 1.15),
      boxShadow: const [
        BoxShadow(color: Colors.black45, offset: Offset(0, 1), blurRadius: 3),
      ],
    ),
    child: FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(
        text,
        style: figures(
          size * .7,
          spacing: 0,
          color: color == Tone.gold ? Tone.deep : Colors.white,
        ),
      ),
    ),
  );
}

class OperationBadge extends StatelessWidget {
  const OperationBadge(this.cost, {super.key, required this.scale});
  final int cost;
  final double scale;
  @override
  Widget build(BuildContext context) => Container(
    padding: EdgeInsets.symmetric(horizontal: 4 * scale, vertical: 1 * scale),
    decoration: BoxDecoration(
      color: const Color(0xe5122020),
      borderRadius: BorderRadius.circular(3),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.double_arrow, size: 12 * scale, color: Tone.gold),
        Text('$cost', style: figures(16 * scale)),
      ],
    ),
  );
}
