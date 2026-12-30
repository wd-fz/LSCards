import 'dart:convert';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/core.dart';
import '../../pack/kpack.dart';
import '../../state/animation_director.dart';
import '../../state/battle_cue.dart';
import '../../state/card_effect.dart';
import '../cards/battle_card.dart';
import '../cards/card_back.dart';
import '../cards/stock.dart';
import '../style.dart';
import '../words.dart';
import 'battle_effects.dart';
import 'conversion_effects.dart';
import 'stat_preview.dart';
import 'fx_surface.dart';
import 'dock.dart';
import 'selection.dart';
import 'stage.dart';
import 'status.dart' show signedStat, statChange;

class BattleBoard extends StatelessWidget {
  const BattleBoard({
    super.key,
    required this.pack,
    required this.view,
    required this.input,
    required this.director,
    this.interactive = true,
    this.onFocus,
  });

  final KPack pack;
  final PlayerView view;
  final BattleInput input;
  final AnimationDirector director;
  final bool interactive;
  final void Function(Piece? piece)? onFocus;

  @override
  Widget build(BuildContext context) => StageHost(
    director: director,
    builder: (context, platform) => _field(context, platform),
  );

  Widget _field(BuildContext context, BattleStage? platform) => LayoutBuilder(
    builder: (context, c) {
      final grid = _Grid(c.biggest);
      final formation = ListenableBuilder(
        listenable: Listenable.merge([director, input]),
        builder: (context, _) {
          final event = MediaQuery.disableAnimationsOf(context)
              ? null
              : director.event;
          final start = director.before(view);
          final end = director.after(view);
          final from = grid.positions(start, view.side);
          final to = identical(start, end)
              ? from
              : grid.positions(end, view.side);
          // Use the live layout for input, but leave room on each affected
          // line for departing units until their exit animations finish.
          // Otherwise survivors slide over the very targets being hit.
          final live = interactive && event != null
              ? grid.positions(view.pieces, view.side)
              : null;
          final departing = {
            if (live != null)
              for (final p in start)
                if (!live.containsKey(p.uid)) from[p.uid]!.center.dy,
          };
          Rect? fixedRect(int? id) =>
              departing.contains(from[id]?.center.dy) ? null : live?[id];
          final visible = [
            if (live != null) ...view.pieces,
            for (final p in start)
              if (live == null || !live.containsKey(p.uid)) p,
            for (final p in end)
              if (!from.containsKey(p.uid) &&
                  (live == null || !live.containsKey(p.uid)))
                p,
          ];
          // The card making the move passes in front of the formation.
          final actor = visible
              .where((p) => p.uid == event?.source)
              .firstOrNull;
          if (actor != null) {
            visible.remove(actor);
            visible.add(actor);
          }
          final stage = platform != null && platform.active && event != null
              ? platform
              : null;
          Widget plate(Object id, Widget child, {Object? signature}) =>
              platform?.plate(id, child, signature: signature) ?? child;
          const damageTint = Color(0xffffcc9e);
          Object numberKey(int n) => (
            n,
            MediaQuery.textScalerOf(context),
            Localizations.maybeLocaleOf(context),
            Directionality.of(context),
          );
          Widget number(String value, Color tint) => Text(
            value,
            maxLines: 1,
            textAlign: TextAlign.center,
            style: figures(38, color: tint).copyWith(
              shadows: const [
                Shadow(
                  color: Colors.black,
                  blurRadius: 5,
                  offset: Offset(1, 2),
                ),
              ],
            ),
          );
          final faces = {
            for (final p in visible)
              p.uid: _unit(context, p, grid, stage, platform),
          };
          final terrain = [
            Positioned.fill(
              child: IgnorePointer(
                child: RepaintBoundary(
                  child: Image.asset(
                    'assets/field-map.webp',
                    fit: BoxFit.cover,
                    color: const Color(0x61202626),
                    colorBlendMode: BlendMode.srcATop,
                    excludeFromSemantics: true,
                  ),
                ),
              ),
            ),
            for (var row = 0; row < 3; row++)
              Positioned.fromRect(
                rect: grid.lane(row),
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: input.clear,
                  child: _Lane(
                    view: view,
                    row: row,
                    grid: grid,
                    stage: platform,
                  ),
                ),
              ),
          ];
          final table = [
            Positioned.fill(
              child: plate(
                Plate.field,
                Stack(clipBehavior: Clip.none, children: terrain),
              ),
            ),
          ];
          final zones = _destinations(context, grid);
          final warm = platform != null && director.playback == platform;
          platform?.prime(
            idle:
                warm &&
                event == null &&
                input.selection == null &&
                !input.hasFocus &&
                !input.dragging,
          );
          if (event == null) {
            // Keep the same element tree when an input stops the ticker.
            // Replacing PickSource here would cancel the in-flight gesture.
            return AnimatedBuilder(
              animation: director.clock,
              builder: (_, _) => Transform.translate(
                offset: Offset.zero,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    ...table,
                    if (warm)
                      for (final n in {
                        for (final p in visible)
                          if (!p.masked && p.attack > 0) p.attack,
                      })
                        Positioned(
                          left: 0,
                          top: 0,
                          width: 88,
                          child: platform.standby(
                            plate(
                              (Plate.damage, numberKey(n)),
                              number('−$n', damageTint),
                              signature: numberKey(n),
                            ),
                          ),
                        ),
                    for (final piece in visible)
                      Positioned.fromRect(
                        key: ValueKey(piece.uid),
                        rect: from[piece.uid]!,
                        child: Transform.scale(
                          scale: 1,
                          child: faces[piece.uid]!,
                        ),
                      ),
                    ...zones,
                  ],
                ),
              ),
            );
          }
          ({
            Widget overlay,
            CardPose Function(Piece, double) pose,
            Offset Function(double) boardShake,
            bool hasLabel,
            Widget Function(double) renderLabel,
          })
          plan(BattleCue cue, {bool ahead = false}) {
            final event = cue.event;
            final shot =
                event.type == EventType.attack ||
                event.type == EventType.retaliate;
            final hit =
                event.type == EventType.damage && (event.value ?? 0) > 0;
            final closing =
                event.type == EventType.death || event.type == EventType.recall;
            final focus =
                (fixedRect(event.target) ?? from[event.target])?.center;
            final style = CardEffect.of(cue, pack.name);
            final effects = BattleEffects(
              style: style,
              affected: [
                for (final uid in cue.affected)
                  if ((fixedRect(uid) ?? from[uid]) case final rect?)
                    rect.center,
              ],
              cue: cue,
              clock: director.clock,
              origin: fixedRect(event.source) ?? from[event.source],
              destination: to[event.source],
              target: fixedRect(event.target) ?? from[event.target],
              front: grid.lane(1),
              height: grid.cardHeight,
            );
            final buff =
                event.type == EventType.buff || event.type == EventType.link;
            final notice = switch (event.type) {
              EventType.buff when event.code != null =>
                '${context.tr('trait.${event.code}')} ${statChange(event, headquarters: cue.headquarters)}',
              EventType.buff => statChange(
                event,
                headquarters: cue.headquarters,
              ),
              EventType.pin => context.tr(
                event.value == 0 ? 'battle.unpin' : 'effect.pin',
              ),
              EventType.link => context.tr(
                'battle.linkChange',
                signedStat(event.value ?? 0),
              ),
              EventType.immunity => context.tr(
                event.value == 0 ? 'battle.vulnerable' : 'effect.immunity',
              ),
              EventType.damage when event.code == 'immune' => context.tr(
                'effect.immunity',
              ),
              EventType.suppress => context.tr('effect.suppress'),
              EventType.heal => '+${event.value}',
              EventType.damage when cue.blocked => context.tr('battle.blocked'),
              EventType.damage => '−${event.value}',
              _ => '',
            };
            final labelWidth = buff ? 134.0 : 88.0;
            final label =
                buff ||
                event.type == EventType.pin ||
                event.type == EventType.immunity ||
                cue.blocked ||
                event.code == 'immune' ||
                event.type == EventType.suppress;
            final tint = switch (event.type) {
              EventType.pin when event.value != 0 => Tone.gold,
              EventType.suppress => Tone.gold,
              EventType.link when (event.value ?? 0) < 0 => Tone.gold,
              EventType.immunity when event.value == 0 => Tone.gold,
              EventType.damage when hit => damageTint,
              EventType.damage => Tone.cyan,
              EventType.buff
                  when (event.value ?? 0) < 0 || (event.defense ?? 0) < 0 =>
                const Color(0xffffcc9e),
              _ => Tone.mint,
            };
            final floating = label
                ? Text(
                    notice,
                    maxLines: 1,
                    textAlign: TextAlign.center,
                    style: heading(17, color: tint, spacing: .2),
                  )
                : number(notice, tint);
            final overlay = Positioned.fill(
              child: IgnorePointer(
                child: RepaintBoundary(child: CustomPaint(painter: effects)),
              ),
            );
            Offset hitShake(double t) => hit
                ? Offset(math.sin(38 * t), math.sin(27 * t)) *
                      (1 - t) *
                      (1 - t) *
                      (cue.headquarters
                          ? 9.0
                          : 3.5 + (event.value ?? 0).clamp(0, 5))
                : Offset.zero;
            Offset boardShake(double t) =>
                cue.headquarters ? hitShake(t) * .21 : Offset.zero;
            CardPose pose(Piece piece, double t) {
              final progress = Curves.easeInOut.transform(
                closing ? ((t - .44) / .56).clamp(0, 1).toDouble() : t,
              );
              final id = piece.uid;
              final fixed = fixedRect(id);
              final a = fixed ?? from[id] ?? to[id]!;
              final b = fixed ?? to[id] ?? a;
              var rect = a == b ? a : Rect.lerp(a, b, progress)!;
              var scale = 1.0;
              if (shot && event.source == id && focus != null) {
                final wave = math.sin(t * math.pi);
                rect = rect.shift(effects.recoil(t));
                scale = 1 + (cue.air ? .02 : .06) * wave;
              } else if (hit && event.target == id) {
                rect = rect.shift(hitShake(t));
                scale = 1 - .07 * math.sin(math.pi * t) * (1 - t);
              } else if (fixed == null &&
                  event.type == EventType.deploy &&
                  event.source == id) {
                scale = .32 + .68 * Curves.easeOutBack.transform(t);
                rect = rect.shift(
                  Offset(
                    0,
                    (1 - t) *
                        grid.cardHeight *
                        .55 *
                        (piece.owner == view.side ? 1 : -1),
                  ),
                );
              } else if (event.type == EventType.recall && event.target == id) {
                scale = 1 - .96 * t;
              }
              return (rect: rect, scale: scale);
            }

            final hasLabel = focus != null && notice.isNotEmpty;
            Offset labelAt(double t) => Offset(
              (focus!.dx - labelWidth / 2)
                  .clamp(0.0, math.max(0.0, c.maxWidth - labelWidth))
                  .toDouble(),
              (focus.dy - 26 - t * grid.cardHeight * .44)
                  .clamp(0.0, math.max(0.0, c.maxHeight - 44))
                  .toDouble(),
            );
            stage?.scene(
              ahead: ahead,
              markings: (canvas) {
                for (var row = 0; row < 3; row++) {
                  final lane = grid.lane(row);
                  canvas.save();
                  canvas.translate(lane.left, lane.top);
                  _FormationLines(grid, row == 1).draw(canvas, lane.size);
                  canvas.restore();
                }
              },
              effects: effects,
              pieces: visible,
              pose: pose,
              shake: boardShake,
              label: hasLabel ? labelAt : null,
            );

            Widget renderLabel(double t) => Positioned(
              left: labelAt(t).dx,
              top: labelAt(t).dy,
              width: labelWidth,
              child: ExcludeSemantics(
                excluding: ahead,
                child: IgnorePointer(
                  child: Opacity(
                    opacity: (1 - t * t * t).clamp(0, 1).toDouble(),
                    child: plate(
                      Plate.label,
                      label
                          ? Center(
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xf4102725),
                                  borderRadius: corners,
                                  border: Border.all(color: tint),
                                ),
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: floating,
                                ),
                              ),
                            )
                          : floating,
                      signature: hit && !label ? numberKey(event.value!) : null,
                    ),
                  ),
                ),
              ),
            );
            return (
              overlay: overlay,
              pose: pose,
              boardShake: boardShake,
              hasLabel: hasLabel,
              renderLabel: renderLabel,
            );
          }

          final (:overlay, :pose, :boardShake, :hasLabel, :renderLabel) = plan(
            director.cue!,
          );
          Widget? impactLabel;
          if (stage != null && director.upcomingImpact != null) {
            final impact = plan(director.upcomingImpact!, ahead: true);
            // Paint the future numeric label behind the opaque map so
            // it joins this atlas, without announcing damage prematurely.
            if (impact.hasLabel) impactLabel = impact.renderLabel(0);
          }
          return AnimatedBuilder(
            animation: stage == null
                ? director.clock
                : kAlwaysDismissedAnimation,
            builder: (context, _) {
              final t = director.progress;
              Widget position(Piece piece) {
                final id = piece.uid;
                final (:rect, :scale) = pose(piece, t);
                final face = faces[id]!;
                return Positioned.fromRect(
                  key: ValueKey(id),
                  rect: rect,
                  child: Transform.scale(
                    scale: scale,
                    transformHitTests: false,
                    child: live != null && !live.containsKey(id)
                        ? IgnorePointer(child: face)
                        : face,
                  ),
                );
              }

              return Transform.translate(
                offset: boardShake(t),
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    ?impactLabel,
                    ...table,
                    for (final p in visible) position(p),
                    ...zones,
                    if (stage == null) overlay,
                    if (hasLabel) renderLabel(t),

                    if ((event.type == EventType.cancel ||
                        event.type == EventType.intel ||
                        event.type == EventType.morale ||
                        event.type == EventType.capacity ||
                        (event.type == EventType.credits &&
                            (event.value ?? 0) > 0)))
                      Center(
                        child: IgnorePointer(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 25,
                              vertical: 13,
                            ),
                            decoration: BoxDecoration(
                              color: Tone.deep.withValues(alpha: .96),
                              border: Border.all(color: Tone.gold),
                              borderRadius: corners,
                            ),
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                event.type == EventType.capacity ||
                                        event.type == EventType.intel ||
                                        event.type == EventType.morale
                                    ? context.tr(
                                        'event.${event.type.name}',
                                        context.tr(
                                          'player.${event.side?.name}',
                                        ),
                                        event.type == EventType.capacity
                                            ? signedStat(event.value!)
                                            : event.value,
                                      )
                                    : event.type == EventType.credits
                                    ? context.tr(
                                        event.code == 'reserve'
                                            ? 'event.reserve'
                                            : 'event.supply',
                                        context.tr(
                                          'player.${event.side?.name}',
                                        ),
                                        '+${event.value}',
                                      )
                                    : context.tr('event.cancel'),
                                style: heading(
                                  20,
                                  color:
                                      event.type == EventType.capacity &&
                                          (event.value ?? 0) < 0
                                      ? Tone.red
                                      : Tone.gold,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              );
            },
          );
        },
      );
      final layers = Stack(
        fit: StackFit.expand,
        clipBehavior: Clip.none,
        children: [
          platform?.plate(Plate.formation, formation) ??
              RepaintBoundary(child: formation),
          if (interactive)
            IgnorePointer(
              child: ListenableBuilder(
                listenable: Listenable.merge([input, input.hot]),
                builder: (_, _) => _forecasts(grid),
              ),
            ),
          ListenableBuilder(
            listenable: director,
            builder: (context, _) {
              final pulse = director.conversions;
              if (pulse == null || MediaQuery.disableAnimationsOf(context)) {
                return const SizedBox.shrink();
              }
              return ConversionEffects(
                clock: director.conversionClock,
                pulse: pulse,
                viewer: view.side,
                positions: grid.positions(
                  interactive ? view.pieces : director.before(view),
                  view.side,
                ),
              );
            },
          ),
        ],
      );
      if (!interactive) return layers;
      // Keep the target mounted before the first pointer move. Even a fast
      // one-frame drag uses the same geometry as a slow, highlighted drop.
      // The view and grid are immutable until the next layout. Reuse hit
      // rectangles throughout a drag, including every pointer move on Web.
      late final hitRects = grid.positions(view.pieces, view.side);
      // Reuse the visible hit areas across pointer events on one target.
      // Other hits can lie on the arrow's path, including the player's HQ.
      final targets = <GameAction, Set<int>>{};
      final stampRects = <GameAction, List<Rect>>{};

      DropHit? locate(Selection source, Offset global) {
        if (!input.accepts(source)) return null;
        final box = context.findRenderObject() as RenderBox;
        final local = box.globalToLocal(global);
        final hit = grid.locate(view, source, local, hitRects);
        final origin = box.localToGlobal(Offset.zero);
        final action = hit?.action;
        int? focus;
        input.aimStamps = const [];
        if (action != null &&
            (action is Attack || action is Play && action.slot == null)) {
          final ids = targets.putIfAbsent(
            action,
            () => previewAction(pack.rules, view, action).affected,
          );
          focus = action is Attack
              ? action.target
              : (action as Play).target ??
                    ids
                        .where((id) => hitRects[id]!.contains(local))
                        .firstOrNull;
          input.aimStamps = stampRects.putIfAbsent(
            action,
            () => [
              for (final id in ids)
                if (hitRects[id] case final r?)
                  Rect.fromCenter(
                    center: r.center + origin + Offset(0, r.height * .16),
                    width: r.width * _stampWidth,
                    height: r.height * _stampHeight,
                  ),
            ],
          );
        }
        input.aimTarget = hitRects[focus]?.shift(origin);
        final over = (Offset.zero & box.size).contains(local);
        final target = hit != null
            ? null
            : view.pieces
                  .where((u) => hitRects[u.uid]!.contains(local))
                  .firstOrNull;
        final advancing =
            over &&
            grid.lane(1).contains(local) &&
            source.unit != null &&
            target == null;
        input.hover(hit?.cell, target?.uid, advancing, () {
          if (hit != null) {
            return describeAction(context, pack, view, hit.action);
          }
          if (!over) return '';
          final why = source.unit == null
              ? explainCard(view, pack.rules, source.hand!, target: target?.uid)
              : explainUnit(
                  view,
                  pack.rules,
                  source.unit!,
                  target: target?.uid,
                  advance: advancing,
                );
          return why == null
              ? context.tr('ui.target')
              : reasonText(context, why);
        });
        return hit;
      }

      if (input.guide != null) {
        return DropSurface(input: input, locate: locate, child: layers);
      }

      return DragTarget<Selection>(
        key: const ValueKey('play-field'),
        hitTestBehavior: HitTestBehavior.opaque,
        // Flutter probes a unit's initial target before onDragStarted.
        // At drop, locate() also checks the live drag identity and the
        // destination against this seat's actual legal actions.
        onWillAcceptWithDetails: (d) => d.data.options(view).isNotEmpty,
        onMove: (d) => input.hot.value = locate(d.data, d.offset)?.cell,
        onLeave: (_) {
          input.aimTarget = null;
          input.aimStamps = const [];
          input.hot.value = null;
          input.hover(null, null, false, () => '');
        },
        onAcceptWithDetails: (d) {
          final hit = locate(d.data, d.offset);
          if (hit != null) input.drop(d.data, hit.action);
        },
        builder: (_, _, _) => layers,
      );
    },
  );

  static const _stampWidth = .94, _stampHeight = .66;

  Widget _forecasts(_Grid grid) {
    // A tap only inspects. Preview a playable card without turning a later
    // tap on the board into a play, or accidentally enabling reserved cards.
    final reading = input.reading;
    final index = reading?.hand;
    final inspectingCard =
        index != null &&
        index >= 0 &&
        index < view.hand.length &&
        pack.rules[view.hand[index]].kind != CardKind.counter;
    final choice = input.selection ?? (inspectingCard ? reading : null);
    if (choice == null) return const SizedBox.shrink();
    final hot = input.hot.value;
    final positions = grid.positions(view.pieces, view.side);
    final target = view.pieces
        .where((p) => cellOf(p, view.side) == hot)
        .firstOrNull;
    final action =
        input.candidate(view) ??
        (choice.untargeted(view)
            ? choice.unselectedTarget(view)
            : hot == null
            ? null
            : choice.match(view, hot, target));
    final hits = <int, ProjectedHit>{};
    final stats = <int, ProjectedStats>{};
    final draws = <Side, ProjectedDraw>{};
    if (action != null &&
        (action is! Play ||
            action.slot == null ||
            choice.slot != null ||
            action.target == null ||
            input.targeting)) {
      final result = previewAction(pack.rules, view, action);
      hits.addAll(result.hits);
      stats.addAll(result.stats);
      draws.addAll(result.draws);
    } else if (choice.hand != null) {
      // Keep independent targets separate. Effects shared by every legal
      // aim (including drawing cards) can be shown before the drop.
      final options = choice.options(view).whereType<Play>();
      final seen = <int?>{};
      Map<int, ProjectedHit>? commonHits;
      Map<int, ProjectedStats>? commonStats;
      for (final option in options) {
        if (!seen.add(option.target)) continue;
        final result = previewAction(pack.rules, view, option);
        final uid = option.target;
        if (uid != null && (option.slot == null || choice.slot != null)) {
          if (result.hits[uid] case final hit?) hits[uid] = hit;
          if (result.stats[uid] case final value?) stats[uid] = value;
        }
        if (commonHits == null) {
          commonHits = Map.of(result.hits);
          commonStats = Map.of(result.stats);
          draws.addAll(result.draws);
        } else {
          commonHits.removeWhere((id, hit) => result.hits[id] != hit);
          commonStats!.removeWhere((id, value) => result.stats[id] != value);
          draws.removeWhere((seat, value) => result.draws[seat] != value);
        }
      }
      if (commonHits != null) hits.addAll(commonHits);
      if (commonStats != null) stats.addAll(commonStats);
    }
    return Stack(
      children: [
        if (action == null && choice.unit != null)
          for (final attack in choice.options(view).whereType<Attack>())
            if (view.piece(attack.target) case final p?)
              Positioned.fromRect(
                rect: positions[p.uid]!,
                child: FractionallySizedBox(
                  heightFactor: .32,
                  child: p.masked
                      ? const Icon(Icons.help, color: Tone.gold, size: 24)
                      : _ExchangeTag(
                          key: ValueKey('estimate-${p.uid}'),
                          headquarters:
                              pack.rules[p.cardId].kind ==
                              CardKind.headquarters,
                          compact: grid.cardWidth < 96 || grid.cardHeight < 80,
                          estimate: estimateFire(pack.rules, view, attack),
                        ),
                ),
              ),
        for (final uid in {...hits.keys, ...stats.keys})
          if (view.piece(uid) case final piece?)
            Positioned.fromRect(
              key: ValueKey('stat-preview-$uid'),
              rect: positions[uid]!,
              child: StatPreview(
                piece: piece,
                headquarters:
                    !piece.masked &&
                    pack.rules[piece.cardId].kind == CardKind.headquarters,
                hit: hits[uid],
                stats: stats[uid],
              ),
            ),
        for (final entry in draws.entries)
          Positioned(
            left: grid.sideLabels ? 4 : null,
            right: grid.sideLabels ? null : 4,
            top:
                grid.rowHeight * (entry.key == view.side ? 2 : 0) +
                (grid.sideLabels ? grid.rowHeight * .62 : 0),
            width: grid.size.width * (grid.sideLabels ? .15 : .34),
            height: grid.sideLabels
                ? math.min(32, grid.rowHeight * .32)
                : math.max(15, grid.labelHeight),
            child: Align(
              alignment: grid.sideLabels
                  ? Alignment.centerLeft
                  : Alignment.centerRight,
              child: DrawHint(
                entry.value,
                key: ValueKey('preview-draw-${entry.key.name}'),
              ),
            ),
          ),
      ],
    );
  }

  /// Hit areas join at each card's centre. Even a drop near a screen edge
  /// chooses the nearest legal gap. There are no permanent empty cells.
  List<Widget> _destinations(BuildContext context, _Grid grid) {
    final choice = input.selection;
    if (!interactive || choice == null) return const [];
    if (choice.untargeted(view)) {
      return [
        Positioned.fill(
          child: IgnorePointer(
            child: ValueListenableBuilder(
              valueListenable: input.hot,
              builder: (_, hit, _) => ColoredBox(
                color: hit == null
                    ? Colors.transparent
                    : Tone.mint.withValues(alpha: .1),
              ),
            ),
          ),
        ),
      ];
    }
    final row = choice.unit == null ? 2 : 1;
    final count = view.pieces
        .where((p) => cellOf(p, view.side).row == row)
        .length;
    final result = <Widget>[];
    for (var gap = 0; gap <= count; gap++) {
      final at = (row: row, slot: gap);
      final marked = row == 2 && choice.slot == gap;
      if (!marked && choice.match(view, at, null) == null) continue;
      final area = grid.dropZone(at, count);
      final dx = grid.slot(at, count + 1).center.dx - area.left;
      Widget indicator(bool hover) =>
          _Insertion(dx: dx, active: hover, marked: marked, empty: count == 0);
      result.add(
        Positioned.fromRect(
          key: ValueKey('cell-$row-$gap'),
          rect: area,
          child: IgnorePointer(
            child: Semantics(
              label: context.tr('battle.insert', gap + 1),
              child: ValueListenableBuilder(
                valueListenable: input.hot,
                builder: (_, hit, _) => indicator(marked || hit == at),
              ),
            ),
          ),
        ),
      );
    }
    return result;
  }

  Widget _unit(
    BuildContext context,
    Piece piece,
    _Grid grid,
    BattleStage? stage,
    BattleStage? platform,
  ) {
    final at = cellOf(piece, view.side);
    final selected = input.selection;
    final dest = selected?.match(view, at, piece);
    final highlight =
        interactive && dest != null && !selected!.untargeted(view);
    final event = MediaQuery.disableAnimationsOf(context)
        ? null
        : director.event;
    final burn =
        event?.source == piece.uid && event?.type == EventType.death ||
        event?.target == piece.uid && director.cue?.lethal == true;
    final damaged =
        event?.target == piece.uid &&
        event?.type == EventType.damage &&
        (event?.value ?? 0) > 0;
    final hitColor = dest is Attack || piece.owner != view.side
        ? Tone.red
        : Tone.mint;
    final choice = Selection.unit(piece.uid);
    final available = interactive && choice.options(view).isNotEmpty;
    final marked = choice.same(selected) || choice.same(input.reading);
    final ready = available && (selected == null || choice.same(selected));
    final separate =
        platform != null &&
        !piece.masked &&
        (burn || pack.rules[piece.cardId].kind == CardKind.headquarters);
    final stable =
        platform != null && (piece.masked || !pack.style(piece.cardId).foil);
    final appearance = platform == null
        ? null
        : (
            pack,
            jsonEncode(piece.toJson()),
            separate,
            Localizations.maybeLocaleOf(context),
            MediaQuery.textScalerOf(context),
            Directionality.of(context),
          );
    Widget face(double t) {
      final widget = piece.masked
          ? CardBack(unit: true, key: ValueKey('unit-${piece.uid}'))
          : BattleCardWidget(
              pack: pack,
              card: pack.rules[piece.cardId],
              key: ValueKey('unit-${piece.uid}'),
              unit: piece,
              selected: marked,
              available: ready,
              tilt: false,
              capture: platform == null
                  ? null
                  : (isArt, child) => isArt
                        ? platform.plate((Plate.art, piece.uid), child)
                        : separate
                        ? platform.plate(
                            (Plate.badges, piece.uid),
                            child,
                            signature: burn && stage == null
                                ? null
                                : (appearance, ready),
                          )
                        : child,
              burn: burn ? t : 0,
              flash: damaged && stage == null
                  ? math.pow(1 - t, 3).toDouble()
                  : 0,
            );
      if (platform == null) return RepaintBoundary(child: widget);
      return platform.plate(
        piece.uid,
        widget,
        signature: stable
            ? (
                appearance,
                ready,
                marked,
                ifStatic: stage != null || !(burn || damaged) ? 0.0 : t,
              )
            : null,
      );
    }

    final card = (burn || damaged) && stage == null
        ? AnimatedBuilder(
            animation: director.clock,
            builder: (_, _) => face(director.progress),
          )
        : face(0);
    final body = MouseRegion(
      onEnter: (_) => onFocus?.call(piece),
      onExit: (_) => onFocus?.call(null),
      child: PickSource(
        pack: pack,
        input: input,
        source: choice,
        view: view,
        id: piece.cardId,
        unit: piece,
        enabled: interactive,
        onTap: () => input.tapPiece(view, piece),
        child: Stack(
          fit: StackFit.expand,
          children: [
            card,
            if (platform != null &&
                director.playback == platform &&
                event == null &&
                available &&
                stable &&
                !piece.masked &&
                !separate)
              platform.standby(
                platform.plate(
                  (Plate.resting, piece.uid),
                  BattleCardWidget(
                    pack: pack,
                    card: pack.rules[piece.cardId],
                    unit: piece,
                    tilt: false,
                  ),
                  signature: (appearance, false, false, ifStatic: 0.0),
                ),
              ),
            if (piece.masked && choice.same(input.reading))
              IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: corners,
                    border: Border.all(color: Tone.mint, width: 3),
                  ),
                ),
              ),
            if (highlight)
              IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: corners,
                    border: Border.all(color: hitColor, width: 3),
                    color: hitColor.withValues(alpha: .17),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
    if (!highlight) return body;
    return ValueListenableBuilder(
      valueListenable: input.hot,
      child: body,
      builder: (_, hot, child) => Stack(
        fit: StackFit.expand,
        clipBehavior: Clip.none,
        children: [
          child!,
          if (hot == at)
            IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: Tone.gold.withValues(alpha: .32),
                  borderRadius: corners,
                  border: Border.all(color: Tone.paper, width: 3),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _ExchangeTag extends StatelessWidget {
  const _ExchangeTag({
    super.key,
    required this.headquarters,
    required this.estimate,
    required this.compact,
  });
  final bool compact, headquarters;
  final FireEstimate estimate;

  @override
  Widget build(BuildContext context) {
    final (:dealt, :taken, :conditional) = estimate;
    final label = headquarters
        ? hqLoss(context, dealt)
        : context.tr('battle.exchange', dealt, taken);
    final size = compact ? 16.0 : 21.0;
    return Semantics(
      label: conditional ? '$label · ${context.tr('battle.unknown')}' : label,
      excludeSemantics: true,
      child: Center(
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: compact ? 2 : 4),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Container(
              padding: EdgeInsets.symmetric(
                horizontal: compact ? 3 : 7,
                vertical: compact ? 1 : 3,
              ),
              decoration: const BoxDecoration(
                color: Color(0xf5091518),
                borderRadius: corners,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (!compact) ...[
                    const Icon(
                      Icons.gps_fixed_rounded,
                      size: 15,
                      color: Tone.red,
                    ),
                    const SizedBox(width: 4),
                  ],
                  Text(
                    dealt == 0 ? '0' : '-$dealt',
                    style: figures(size, color: Tone.red, spacing: 0),
                  ),
                  if (!headquarters) ...[
                    SizedBox(width: compact ? 5 : 8),
                    if (!compact) ...[
                      const Icon(
                        Icons.reply_rounded,
                        size: 17,
                        color: Tone.cyan,
                      ),
                      const SizedBox(width: 3),
                    ],
                    Text(
                      taken == 0 ? '0' : '-$taken',
                      style: figures(size, color: Tone.cyan, spacing: 0),
                    ),
                  ],
                  if (conditional) ...[
                    SizedBox(width: compact ? 3 : 6),
                    Icon(
                      Icons.help_outline,
                      size: compact ? 12 : 15,
                      color: Tone.gold,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Grid {
  _Grid(this.size);
  final Size size;
  double get gap => size.width < 550 ? 5 : 10;
  bool get sideLabels => size.width >= 600;
  double get labelHeight => sideLabels || size.height < 255
      ? 0
      : size.height < 360
      ? 16
      : 22;
  double get rowHeight => size.height / 3;
  double get cardWidth => math.max(
    1,
    math.min(
      (size.width * (sideLabels ? .74 : 1) - gap * 6) / 5,
      math.max(1, rowHeight - labelHeight - gap) * 1.36,
    ),
  );
  double get cardHeight => math.max(
    1,
    math.min(
      cardWidth * (sideLabels ? .86 : 1.27),
      rowHeight - labelHeight - gap,
    ),
  );
  Rect lane(int row) =>
      Rect.fromLTWH(0, row * rowHeight, size.width, rowHeight);
  Rect slot(Cell cell, int count) => Rect.fromCenter(
    center: Offset(
      size.width * (sideLabels ? .56 : .5) +
          (cell.slot - (count - 1) / 2) * (cardWidth + gap),
      (cell.row + .5) * rowHeight + labelHeight / 2,
    ),
    width: cardWidth,
    height: cardHeight,
  );

  Rect dropZone(Cell at, int count) {
    final row = at.row;
    final left = at.slot == 0
        ? 0.0
        : slot((row: row, slot: at.slot - 1), count).center.dx;
    final right = at.slot == count ? size.width : slot(at, count).center.dx;
    return Rect.fromLTRB(
      left,
      row * rowHeight + labelHeight,
      right,
      (row + 1) * rowHeight,
    );
  }

  ({Cell cell, GameAction action})? locate(
    PlayerView view,
    Selection choice,
    Offset point,
    Map<int, Rect> frames,
  ) {
    if (!(Offset.zero & size).contains(point)) return null;
    if (choice.untargeted(view)) {
      return (
        cell: (row: -1, slot: -1),
        action: choice.unselectedTarget(view)!,
      );
    }
    final row = choice.unit == null ? 2 : 1;
    if (lane(row).contains(point)) {
      final n = view.pieces
          .where((p) => cellOf(p, view.side).row == row)
          .length;
      for (var i = 0; i <= n; i++) {
        final cell = (row: row, slot: i);
        if (!dropZone(cell, n).contains(point)) continue;
        final action = choice.match(view, cell, null);
        if (action != null) return (cell: cell, action: action);
      }
    }
    for (final unit in view.pieces) {
      if (!frames[unit.uid]!.contains(point)) continue;
      final cell = cellOf(unit, view.side);
      final action = choice.match(view, cell, unit);
      if (action != null) return (cell: cell, action: action);
    }
    return null;
  }

  Map<int, Rect> positions(List<Piece> pieces, Side viewer) {
    final cells = {for (final p in pieces) p.uid: cellOf(p, viewer)};
    final counts = [0, 0, 0];
    for (final cell in cells.values) {
      counts[cell.row]++;
    }
    return {
      for (final e in cells.entries) e.key: slot(e.value, counts[e.value.row]),
    };
  }
}

class _Lane extends StatelessWidget {
  const _Lane({
    required this.view,
    required this.row,
    required this.grid,
    required this.stage,
  });
  final BattleStage? stage;
  final PlayerView view;
  final int row;
  final _Grid grid;
  @override
  Widget build(BuildContext context) {
    final front = row == 1;
    final color = view.front == null
        ? Stock.amber
        : view.front == view.side
        ? Tone.mint
        : Tone.red;
    final status = view.front == null
        ? context.tr('battle.neutral')
        : context.tr(
            'battle.owner',
            context.tr(view.front == view.side ? 'you' : 'enemy'),
          );
    final title = context.tr(switch (row) {
      0 => 'battle.opp',
      1 => 'battle.front',
      _ => 'battle.self',
    });
    final side = grid.sideLabels;
    Widget label(Widget child) =>
        stage?.plate(
          'lane$row',
          child,
          signature: (grid.size, status, color, title),
        ) ??
        child;
    return CustomPaint(
      painter: _FormationLines(grid, front),
      child: side || grid.labelHeight > 0
          ? Align(
              alignment: side ? Alignment.centerLeft : Alignment.topCenter,
              child: Padding(
                padding: EdgeInsets.only(
                  left: side ? grid.size.width * .093 : 0,
                ),
                child: SizedBox(
                  width: grid.size.width * (side ? .096 : .84),
                  height: side ? grid.rowHeight * .63 : grid.labelHeight,
                  child: label(
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: side ? Alignment.centerLeft : Alignment.center,
                      child: Text.rich(
                        TextSpan(
                          text: title,
                          children: [
                            if (front)
                              TextSpan(
                                text: side ? '\n$status' : '   ·   $status',
                                style: TextStyle(
                                  color: color,
                                  fontSize: side ? 13 : null,
                                ),
                              ),
                          ],
                        ),
                        style: TextStyle(
                          color: Stock.ivory,
                          fontSize: side
                              ? 17
                              : grid.labelHeight > 18
                              ? 12
                              : 10,
                          fontWeight: FontWeight.w600,
                          height: 1.4,
                          letterSpacing: .7,
                          shadows: const [Shadow(blurRadius: 4)],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            )
          : null,
    );
  }
}

class _FormationLines extends CustomPainter {
  const _FormationLines(this.grid, this.front);
  final _Grid grid;
  final bool front;

  @override
  void paint(Canvas canvas, Size size) => draw(FlutterFx(canvas), size);
  void draw(FxSurface canvas, Size size) {
    final line = FxInk()
      ..color = const Color(0x55f5e9cf)
      ..strokeWidth = grid.sideLabels ? 1.5 : 1;
    final w = size.width;
    final h = size.height;
    if (grid.sideLabels) {
      final x = w * .08;
      final y = h * .26;
      line
        ..strokeWidth = 2
        ..color = const Color(0x99d8c8a9);
      canvas.drawLine(Offset(x, y), Offset(x, h - y), line);
      for (final dy in [y, h - y]) {
        canvas.drawLine(Offset(x - 6, dy), Offset(x + 6, dy), line);
      }
    }
    if (!front) return;
    final margin = grid.sideLabels ? w * .065 : 0.0;
    final stripe = grid.sideLabels ? 2.3 : 1.4;
    line
      ..strokeWidth = 0
      ..color = const Color(0x3ce6d9bf);
    final hatches = canvas.path();
    for (var x = margin; x < w - margin - 10; x += 14) {
      hatches.moveTo(x, stripe);
      hatches.lineTo(x + 5, -stripe);
      hatches.lineTo(x + 12, -stripe);
      hatches.lineTo(x + 7, stripe);
      hatches.close();
    }
    for (final dy in [0.0, h]) {
      canvas.drawRect(
        Rect.fromLTRB(margin, dy - stripe, w - margin, dy + stripe),
        line,
      );
      canvas.save();
      canvas.translate(0, dy);
      canvas.drawPath(hatches, FxInk()..color = const Color(0x68e6d9bf));
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_FormationLines old) =>
      old.front != front || old.grid.size != grid.size;
}

class _Insertion extends StatefulWidget {
  const _Insertion({
    required this.dx,
    required this.active,
    required this.marked,
    required this.empty,
  });
  final double dx;
  final bool active, marked, empty;
  @override
  State<_Insertion> createState() => _InsertionState();
}

class _InsertionState extends State<_Insertion> {
  bool hover = false;
  @override
  Widget build(BuildContext context) {
    final hot = hover || widget.active;
    final color = hot ? Tone.gold : Tone.mint;
    return MouseRegion(
      onEnter: (_) => setState(() => hover = true),
      onExit: (_) => setState(() => hover = false),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          if (widget.empty || hot)
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      Colors.transparent,
                      color.withValues(alpha: hot ? .15 : .07),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
          Positioned(
            left: widget.dx - 1.5,
            top: 6,
            bottom: 6,
            width: 3,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.transparent,
                    color,
                    color,
                    Colors.transparent,
                  ],
                ),
                boxShadow: hot
                    ? [
                        BoxShadow(
                          color: color.withValues(alpha: .45),
                          blurRadius: 9,
                        ),
                      ]
                    : null,
              ),
            ),
          ),
          Positioned(
            left: widget.dx - 13,
            top: 0,
            bottom: 0,
            width: 26,
            child: Center(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Tone.deep,
                  border: Border.all(color: color, width: 1.5),
                ),
                child: Icon(
                  widget.marked ? Icons.check : Icons.add,
                  size: hot ? 23 : 18,
                  color: color,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
