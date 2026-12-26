import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';

import '../../core/core.dart';
import '../../pack/kpack.dart';
import '../style.dart';
import '../words.dart';
import 'art.dart';
import 'card_frame.dart';

Color factionColor(KPack pack, String faction) {
  final color = pack.style(faction).color;
  if (color != null) return Color(0xff000000 | color);
  return pack.rules.factions.keys.firstOrNull == faction
      ? Tone.cyan
      : Tone.orange;
}

Color rarityColor(Rarity rarity) => switch (rarity) {
  Rarity.standard => const Color(0xffdfded2),
  Rarity.limited => const Color(0xff96defa),
  Rarity.special => const Color(0xffe2b3ff),
  Rarity.elite => Tone.gold,
};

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
  Trait.mobilize => Icons.trending_up,
  Trait.mountain => Icons.terrain,
  Trait.shock => Icons.flash_on,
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
    this.hoverTilt = true,
    this.title,
    this.text,
    this.look,
    this.image,
    this.mountain = 0,
    this.burn = 0,
    this.flash = 0,
  });
  final KPack pack;
  final CardDef card;
  final Piece? unit;
  final int mountain;
  final bool selected, available, tilt, hoverTilt;
  final double burn, flash;
  final String? title, text;
  final Appearance? look;
  final Uint8List? image;

  static const ratio = CardFrame.ratio;

  @override
  State<BattleCardWidget> createState() => _BattleCardWidgetState();
}

class _BattleCardWidgetState extends State<BattleCardWidget> {
  final _tilt = ValueNotifier(Offset.zero);
  @override
  void dispose() {
    _tilt.dispose();
    super.dispose();
  }

  void _point(Offset point) {
    if (!mounted) return;
    final size = context.size;
    if (size == null || size.isEmpty) return;
    final t = Offset(
      (point.dx / size.width * 2 - 1).clamp(-1, 1).toDouble(),
      (point.dy / size.height * 2 - 1).clamp(-1, 1).toDouble(),
    );
    // CanvasKit redraws the whole surface for a perspective transform.
    // Keep the pointer tilt but coalesce small cursor movements on the web.
    const travel = kIsWeb ? .48 : .06;
    if ((_tilt.value - t).distanceSquared > travel * travel) _tilt.value = t;
  }

  void _reset() {
    if (mounted) _tilt.value = Offset.zero;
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
        ? Tone.deep
        : tint;
    final cardFace = unit == null
        ? FittedBox(
            fit: BoxFit.contain,
            child: SizedBox.fromSize(
              size: CardFrame.face,
              child: _PrintedFace(
                card: card,
                mountain: widget.mountain,
                nation: pack.name(card.faction),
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
                blurRadius: kIsWeb
                    ? 0
                    : widget.selected
                    ? 15
                    : 7,
                spreadRadius: kIsWeb ? (widget.selected ? 2.5 : 1.5) : 0,
              ),
            BoxShadow(
              color: Colors.black.withValues(alpha: .48 * (1 - widget.burn)),
              blurRadius: kIsWeb ? 0 : 7,
              offset: const Offset(1, 4),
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
                  child: FoilSweep(key: ValueKey((title, widget.selected))),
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
    final painted = RepaintBoundary(child: body);
    if (!widget.tilt) return painted;
    return MouseRegion(
      onExit: (_) => _reset(),
      onHover: widget.hoverTilt ? (e) => _point(e.localPosition) : null,
      child: Listener(
        onPointerMove: (e) => _point(e.localPosition),
        onPointerUp: (_) => _reset(),
        onPointerCancel: (_) => _reset(),
        child: ValueListenableBuilder(
          valueListenable: _tilt,
          child: painted,
          builder: (_, point, child) => Transform(
            transform: Matrix4.identity()
              ..setEntry(3, 2, .0012)
              ..rotateX(-point.dy * .115)
              ..rotateY(point.dx * .115),
            alignment: Alignment.center,
            child: child,
          ),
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
    required this.nation,
    required this.mountain,
    required this.art,
    required this.tint,
    required this.foil,
  });
  final CardDef card;
  final String title, description, nation;
  final int mountain;
  final Widget art;
  final Color tint;
  final bool foil;

  @override
  Widget build(BuildContext context) {
    final frame = CardFrame(isUnit: card.kind.isUnit, tint: tint);
    final kind = context.tr('kind.${card.kind.name}');
    final rarity = context.tr('rarity.${card.rarity.name}');
    final hq = card.kind == CardKind.headquarters;
    Widget number(
      Rect rect,
      int value,
      double size, {
      Color color = Colors.white,
    }) => Positioned.fromRect(
      rect: rect.deflate(3),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text('$value', style: figures(size, color: color, spacing: 0)),
      ),
    );
    return Stack(
      children: [
        Positioned.fromRect(rect: frame.art, child: art),
        Positioned.fill(child: CustomPaint(painter: frame)),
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
              child: Text(
                hq && description.isEmpty
                    ? context.tr('battle.hqDefense', card.health)
                    : description,
                textAlign: TextAlign.center,
                maxLines: frame.isUnit ? 4 : 5,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: const Color(0xff22312c),
                  fontSize: frame.isUnit && description.length > 16 ? 12 : 13,
                  height: 1.1,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ),
        if (hq)
          Positioned.fromRect(
            rect: CardFrame.cost,
            child: const Icon(Icons.remove, size: 20, color: Tone.deep),
          )
        else
          number(CardFrame.cost, card.cost, 26, color: Tone.deep),
        if (frame.isUnit) ...[
          number(CardFrame.action, card.operation, 18, color: Tone.gold),
          number(CardFrame.attack, card.attack, 22),
          number(CardFrame.defense, card.health, 22),
        ],
        Positioned.fromRect(
          rect: CardFrame.type,
          child: Icon(kindIcon(card.kind), size: 15, color: Tone.paper),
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
              style: heading(
                11,
                color: Color.lerp(tint, Tone.paper, .45)!,
                spacing: 0,
              ),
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
                  Text(
                    rarity,
                    style: heading(
                      11,
                      color: rarityColor(card.rarity),
                      spacing: 0,
                    ),
                  ),
                ] else if (foil)
                  const Icon(Icons.star, color: Tone.gold, size: 13),
              ],
            ),
          ),
        ),
        if (mountain > 0)
          Positioned(
            top: 6,
            left: 41,
            right: 39,
            child: Center(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: const Color(0xf00a3731),
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(color: Tone.mint),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 5,
                    vertical: 2,
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.terrain, color: Tone.mint, size: 17),
                        const SizedBox(width: 3),
                        Text(
                          '+$mountain/+$mountain',
                          style: figures(16, color: Tone.mint),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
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
                      shadows: kIsWeb ? null : const [Shadow(blurRadius: 3)],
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
                            if (p.immune)
                              Icon(Icons.shield, size: top, color: Tone.cyan),
                            if (p.links.isNotEmpty)
                              Icon(Icons.link, size: top, color: Tone.mint),
                            if (p.pinned)
                              Icon(
                                Icons.pause_circle_filled,
                                size: top,
                                color: Tone.gold,
                              ),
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
                      color: p.attack > card.attack
                          ? const Color(0xff287140)
                          : const Color(0xffb44c2b),
                    ),
                  ),
                Positioned(
                  bottom: 3,
                  right: 3,
                  child: StatBadge(
                    text: '${p.health}',
                    size: hq ? size * 1.13 : size,
                    color: p.health > card.health
                        ? const Color(0xff287140)
                        : p.health < p.maxHealth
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
                      shadows: kIsWeb ? null : const [Shadow(blurRadius: 3)],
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
        BoxShadow(
          color: Colors.black45,
          offset: Offset(0, 1),
          blurRadius: kIsWeb ? 0 : 3,
        ),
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
