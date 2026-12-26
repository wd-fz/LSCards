import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';

import '../../core/core.dart';
import '../../pack/kpack.dart';
import '../style.dart';
import 'art.dart';
import 'card_frame.dart';
import 'field_badge.dart';
import 'field_print.dart';
import 'insignia.dart';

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
  Trait.covert => Icons.visibility_off,
  Trait.cooperation => Icons.groups,
};

class BattleCardWidget extends StatefulWidget {
  const BattleCardWidget({
    super.key,
    required this.pack,
    required this.card,
    this.unit,
    this.inspected,
    this.selected = false,
    this.available = false,
    this.tilt = true,
    this.hoverTilt = true,
    this.title,
    this.text,
    this.look,
    this.image,
    this.mountain = 0,
    this.known = false,
    this.morale = 0,
    this.burn = 0,
    this.flash = 0,
  });
  final KPack pack;
  final CardDef card;

  /// Board tiles use [unit]. A full, inspected print retains its frame and
  /// uses the public piece for current numbers, including wounds.
  final Piece? unit, inspected;
  final int mountain, morale;
  final bool known;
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
              child: FieldPrint(
                card: card,
                live: widget.inspected,
                mountain: widget.mountain,
                known: widget.known,
                morale: widget.morale,
                nation: pack.name(card.faction),
                title: title,
                description: widget.text ?? pack.description(card.id),
                art: image,
                tint: tint,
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
        onPointerMove: (e) {
          if (!kIsWeb || !widget.selected) _point(e.localPosition);
        },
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
      final caption = showName || (hq && w > 50);
      final bandHeight = size * .78 + 3;
      final rim = fieldInk(card.faction, tint);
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
                if (caption)
                  Positioned(
                    bottom: 0,
                    left: 0,
                    right: 0,
                    height: bandHeight,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: rim.withValues(alpha: .95),
                        border: Border(top: BorderSide(color: tint, width: .8)),
                      ),
                    ),
                  ),
                if (!hq)
                  Positioned(
                    bottom: 3,
                    left: 3,
                    child: FieldStat.attack(
                      p.attack,
                      size: size,
                      raised: p.attack > card.attack,
                    ),
                  ),
                Positioned(
                  bottom: 3,
                  right: 3,
                  child: FieldStat.defense(
                    p.health,
                    size: hq ? size * 1.13 : size,
                    raised: p.health > card.health,
                    wounded: p.health < p.maxHealth,
                  ),
                ),
                if (caption)
                  Positioned(
                    bottom: 1,
                    left: hq ? 5 : size + 6,
                    right: size + (hq ? 10 : 6),
                    height: bandHeight - 3,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (w >= 130 || hq && w > 96) ...[
                            CustomPaint(
                              size: const Size.square(17),
                              painter: hq
                                  ? NationSeal(card.faction, Tone.paper)
                                  : BranchMark(card.kind, Tone.paper),
                            ),
                            const SizedBox(width: 4),
                          ],
                          Text(
                            hq && w < 105 ? 'HQ' : title,
                            style: heading(14, spacing: .4),
                          ),
                        ],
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
