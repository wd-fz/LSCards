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
    this.hand = false,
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
  final bool known, hand;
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

  Widget _compact(Widget image, String name, Color tint) {
    final d = widget.card;
    final available = widget.available;
    final bonus = widget.mountain;
    final cost = Text(
      '${d.cost}',
      style: available
          ? figures(31, color: Tone.deep)
          : TextStyle(
              fontFamily: 'Barlow',
              fontSize: 31,
              fontWeight: FontWeight.bold,
              foreground: Paint()
                ..style = PaintingStyle.stroke
                ..strokeWidth = 1.6
                ..color = Tone.paper,
            ),
    );
    return FittedBox(
      child: SizedBox(
        width: 120,
        height: 168,
        child: ColoredBox(
          color: Tone.deep,
          child: Stack(
            fit: StackFit.expand,
            children: [
              Positioned.fill(
                bottom: 36,
                child: available
                    ? image
                    : ColorFiltered(
                        colorFilter: const ColorFilter.matrix([
                          .41,
                          .39,
                          .08,
                          0,
                          0,
                          .14,
                          .66,
                          .08,
                          0,
                          0,
                          .14,
                          .39,
                          .35,
                          0,
                          0,
                          0,
                          0,
                          0,
                          1,
                          0,
                        ]),
                        child: image,
                      ),
              ),
              Positioned(
                top: 3,
                left: 3,
                width: 36,
                height: 36,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: corners,
                    color: available ? Tone.gold : Tone.deep,
                    border: Border.all(color: Tone.paper),
                  ),
                  child: FittedBox(fit: BoxFit.scaleDown, child: cost),
                ),
              ),
              if (widget.known)
                const Positioned(
                  top: 5,
                  right: 6,
                  child: Icon(
                    Icons.visibility,
                    color: Tone.paper,
                    shadows: [Shadow(blurRadius: 6)],
                  ),
                ),
              if (widget.morale > 0)
                Positioned(
                  top: 42,
                  left: 4,
                  child: ColoredBox(
                    color: Tone.deep,
                    child: Text(
                      context.tr('battle.morale', widget.morale),
                      style: const TextStyle(fontSize: 14, color: Tone.red),
                    ),
                  ),
                ),
              Positioned(
                bottom: 0,
                height: 36,
                left: 0,
                right: 0,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    border: Border(top: BorderSide(width: 3, color: tint)),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(5),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(name, style: heading(19, spacing: 0)),
                    ),
                  ),
                ),
              ),
              if (d.kind.isUnit) ...[
                Positioned(
                  bottom: 35,
                  left: 3,
                  child: FieldStat.attack(
                    d.attack + bonus,
                    size: 30,
                    raised: bonus > 0,
                  ),
                ),
                Positioned(
                  bottom: 35,
                  right: 3,
                  child: FieldStat.defense(
                    d.health + bonus,
                    size: 30,
                    raised: bonus > 0,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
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
              if (widget.hand)
                LayoutBuilder(
                  builder: (_, c) => c.maxWidth < 150
                      ? _compact(image, title, tint)
                      : cardFace,
                )
              else
                cardFace,
              if (look.foil &&
                  widget.burn == 0 &&
                  !MediaQuery.disableAnimationsOf(context))
                IgnorePointer(
                  child: FoilSweep(key: ValueKey((title, widget.selected))),
                ),

              DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: corners,
                  border: Border.all(
                    color: Color.lerp(
                      edge.withValues(alpha: 1 - widget.burn),
                      Tone.paper,
                      widget.flash,
                    )!,
                    width: widget.flash > 0
                        ? 4
                        : widget.selected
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
    if (MediaQuery.disableAnimationsOf(context) || !widget.tilt) return painted;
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
      final size = math
          .min(w * (hq ? 0.35 : .29), h * (hq ? 0.38 : .32))
          .clamp(15.0, hq ? 40.0 : 34.0)
          .toDouble();
      final showName = w > 88 && h > 58;
      final caption = showName || (hq && w > 50);
      final bandHeight = size * .78 + 3;
      final rim = fieldInk(card.faction, tint);
      final top = math.min(17.0, h * .21);
      final showTraits = w > 55 && h > 50;
      final header = (h * .30).clamp(16.0, 22.0);
      // Reserve room for the longest aircraft labels, even at five cards across.
      final costWidth = w > 48 ? math.min(w * .29, header * 1.5) : 0.0;
      final statusHeight = math.max(0.0, h - header - size - 8);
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
                else ...[
                  Positioned(
                    top: 3,
                    left: 3,
                    right: costWidth > 0 ? costWidth + 5 : 3,
                    height: header,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.topLeft,
                      child: _BranchBadge(
                        card.kind,
                        size: math.min(w * .17, header * .7).clamp(12.0, 16.0),
                        showMark: w >= 88,
                      ),
                    ),
                  ),
                  if (costWidth > 0)
                    Positioned(
                      top: 3,
                      right: 3,
                      width: costWidth,
                      height: header,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.topRight,
                        child: OperationBadge(card.operation, scale: top / 18),
                      ),
                    ),
                ],
                if (showTraits && !hq)
                  Positioned(
                    top: header + 5,
                    left: 3,
                    right: top + 7,
                    height: statusHeight,
                    child: Align(
                      alignment: Alignment.topLeft,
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
                          if (hq && w > 96) ...[
                            CustomPaint(
                              size: const Size.square(17),
                              painter: NationSeal(card.faction, Tone.paper),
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
                    top: header + 5,
                    right: 5,
                    child: Icon(
                      Icons.bedtime_rounded,
                      color: Tone.paper,
                      size: math.min(top, statusHeight),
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

class _BranchBadge extends StatelessWidget {
  const _BranchBadge(this.kind, {required this.size, required this.showMark});
  final CardKind kind;
  final double size;
  final bool showMark;

  @override
  Widget build(BuildContext context) {
    final background = switch (kind) {
      CardKind.tank => const Color(0xffc4d79b),
      CardKind.artillery => const Color(0xffffcc88),
      CardKind.fighter => const Color(0xffa4def4),
      CardKind.bomber => const Color(0xffd9c7f1),
      _ => Tone.paper,
    };
    return Container(
      padding: EdgeInsets.symmetric(horizontal: showMark ? 3 : 1, vertical: 1),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(3),
        border: Border.all(color: Tone.deep),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (showMark) ...[
            CustomPaint(
              size: Size.square(size * 1.15),
              painter: BranchMark(kind, Tone.deep),
            ),
            const SizedBox(width: 2),
          ],
          Text(
            context.tr('kind.${kind.name}'),
            maxLines: 1,
            style: heading(size, color: Tone.deep, spacing: 0),
          ),
        ],
      ),
    );
  }
}
