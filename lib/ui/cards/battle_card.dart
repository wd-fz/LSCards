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
import 'faction_mark.dart';
import 'stock.dart';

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
  CardKind.order => Icons.priority_high_rounded,
  CardKind.counter => Icons.question_mark_rounded,
};

IconData traitIcon(Trait trait) => switch (trait) {
  Trait.blitz => Icons.bolt,
  Trait.guard => Icons.shield,
  Trait.ambush => Icons.visibility,
  Trait.smoke => Icons.cloud,
  Trait.armor => Icons.security,
  Trait.resistance => Icons.local_fire_department,
  Trait.doubleStrike => Icons.double_arrow,
  Trait.mobilize => Icons.trending_up,
  Trait.mountain => Icons.terrain,
  Trait.shock => Icons.flash_on,
  Trait.covert => Icons.visibility_off,
  Trait.cooperation => Icons.groups,
  Trait.salvage => Icons.inventory_2_outlined,
  Trait.captured => Icons.move_to_inbox,
  Trait.veteran => Icons.military_tech,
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
    this.library,
    this.look,
    this.image,
    this.mountain = 0,
    this.resistance,
    this.known = false,
    this.reserved = false,
    this.morale = 0,
    this.capture,
    this.burn = 0,
    this.flash = 0,
  });
  final KPack pack;
  final CardDef card;

  /// Board tiles use [unit]. A full, inspected print retains its frame and
  /// uses the public piece for current numbers, including wounds.
  final Piece? unit, inspected;
  final int mountain, morale;
  final ResistanceEntry? resistance;
  final bool known, reserved;
  final bool selected, available, tilt, hoverTilt;
  final double burn, flash;
  final Widget Function(bool art, Widget child)? capture;
  final String? title, text;
  final Map<String, ScriptKeyword>? library;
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
      printed: true,
      bytes: widget.image ?? pack.files['assets/art/${look.art}'],
      look: look,
      kind: card.kind,
      tint: tint,
      burn: widget.burn,
    );
    final edge = widget.selected
        ? Tone.mint
        : widget.available
        ? const Color(0xffe9c789)
        : look.foil
        ? Tone.brass
        : const Color(0xff9d8564);
    final cardFace = unit == null
        ? FittedBox(
            fit: BoxFit.contain,
            child: SizedBox.fromSize(
              size: CardFrame.face,
              child: FieldPrint(
                pack: pack,
                card: card,
                live: widget.inspected,
                mountain: widget.mountain,
                resistance: widget.resistance,
                known: widget.known,
                reserved: widget.reserved,
                morale: widget.morale,
                title: title,
                library: widget.library,
                description: widget.text ?? pack.description(card.id),
                art: image,
                tint: tint,
              ),
            ),
          )
        : _TableFace(
            pack: pack,
            p: unit,
            card: card,
            art: image,
            available: widget.available,
            burn: widget.burn,
            capture: widget.capture,
          );
    final body = Semantics(
      label: title,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: corners,
          boxShadow: [
            if (widget.selected || widget.available)
              BoxShadow(
                color: edge.withValues(alpha: widget.selected ? .72 : .42),
                blurRadius: kIsWeb
                    ? 0
                    : widget.selected
                    ? 15
                    : 7,
                spreadRadius: widget.selected
                    ? 2
                    : kIsWeb
                    ? 1.5
                    : 0,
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
              if (look.foil &&
                  widget.burn == 0 &&
                  !MediaQuery.disableAnimationsOf(context))
                IgnorePointer(
                  child: FoilSweep(key: ValueKey((title, widget.selected))),
                ),

              IgnorePointer(
                child: DecoratedBox(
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
                          ? 3.2
                          : widget.available
                          ? 2
                          : 1.1,
                    ),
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
    required this.pack,
    required this.p,
    required this.card,
    required this.art,
    required this.available,
    required this.burn,
    this.capture,
  });
  final Widget Function(bool art, Widget child)? capture;
  final KPack pack;
  final Piece p;
  final CardDef card;
  final Widget art;
  final bool available;
  final double burn;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      Widget layer(bool art, Widget child) =>
          capture?.call(art, child) ?? child;
      final w = c.maxWidth, h = c.maxHeight;
      final hq = card.kind == CardKind.headquarters;
      final inset = math.min(4.0, math.min(w, h) * .035);
      final stat = math.min(38.0, math.min(w * .25, h * .274));
      final base = inset * 1.5;
      final branch = math
          .min(stat * 1.63, w - stat * 2 - 2 * base - 3)
          .clamp(0.0, w);
      final cost = math.min(37.0, math.min(w * .29, h * .265));
      final defense = FieldStat.defense(
        p.health,
        headquarters: hq,
        raised: p.health > card.health,
        wounded: p.health < p.maxHealth,
      );
      final shield = math.min(w * .55, h * .4);
      final attributes = <Widget>[
        if (p.immune) const Icon(Icons.shield, color: Tone.cyan),
        if (p.links.isNotEmpty) const Icon(Icons.link, color: Tone.mint),
        if (p.pinned) const Icon(Icons.pause_circle_filled, color: Stock.amber),
        if (p.suppressed) const Icon(Icons.block, color: Tone.red),
        if (p.fresh && !p.has(Trait.blitz) && !hq)
          const Icon(Icons.bedtime_rounded),
        for (final e in p.keywordLevels.entries)
          if (e.key != ScriptKeyword.resistanceId)
            Semantics(
              label: pack.rules.keywords[e.key]?.label(e.value) ?? e.key,
              child: Text(
                '${(pack.rules.keywords[e.key]?.name ?? e.key).characters.first}${e.value > 1 ? e.value : ''}',
                style: heading(19, color: Tone.mint),
                textScaler: TextScaler.noScaling,
              ),
            ),
        for (final trait in p.traits) ...[
          Icon(
            traitIcon(trait),
            color: trait == Trait.guard ? Stock.amber : Stock.ivory,
          ),
          if (trait.stacked)
            Text(
              '${trait == Trait.armor ? p.armor : p.resistance}',
              style: figures(21, spacing: 0),
              textScaler: TextScaler.noScaling,
            ),
        ],
      ];
      return Stack(
        fit: StackFit.expand,
        children: [
          if (burn == 0) const CustomPaint(painter: CardStock()),
          Positioned.fill(
            left: inset,
            right: inset,
            top: inset,
            bottom: hq ? inset : h * .105,
            child: layer(
              true,
              ClipRRect(
                borderRadius: BorderRadius.circular(inset * .65),
                child: art,
              ),
            ),
          ),
          layer(
            false,
            Opacity(
              opacity: 1 - burn,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (hq) ...[
                    Positioned(
                      top: inset + 1,
                      left: 0,
                      right: 0,
                      child: Center(
                        child: FactionMark(
                          pack: pack,
                          faction: card.faction,
                          size: math.min(stat * 1.08, 38),
                        ),
                      ),
                    ),
                    Positioned(
                      bottom: 1,
                      left: (w - shield) / 2,
                      width: shield,
                      height: shield * .84,
                      child: defense,
                    ),
                  ] else ...[
                    Positioned(
                      top: inset * .5,
                      left: inset * .5,
                      width: cost,
                      height: cost,
                      child: OperationBadge(
                        card.operation,
                        available: available,
                      ),
                    ),
                    Positioned(
                      left: base,
                      bottom: base,
                      width: stat,
                      height: stat,
                      child: FieldStat.attack(
                        p.attack,
                        raised: p.attack > card.attack,
                      ),
                    ),
                    Positioned(
                      right: base,
                      bottom: base,
                      width: stat,
                      height: stat,
                      child: defense,
                    ),
                    Positioned(
                      left: (w - branch) / 2,
                      bottom: base,
                      width: branch,
                      height: stat * (stat < 24 ? .94 : .84),
                      child: BranchBadge(card.kind, compact: stat < 24),
                    ),
                  ],
                  if (attributes.isNotEmpty)
                    Positioned(
                      top: inset + 1,
                      right: inset + 1,
                      width: w * (hq ? .3 : .58),
                      height: cost * .82,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.topRight,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 3,
                            vertical: 2,
                          ),
                          decoration: Stock.plaque(),
                          child: IconTheme(
                            data: const IconThemeData(
                              size: 20,
                              color: Stock.ivory,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: attributes,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      );
    },
  );
}
