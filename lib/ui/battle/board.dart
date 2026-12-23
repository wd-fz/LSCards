import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/core.dart';
import '../../pack/kpack.dart';
import '../../state/animation_director.dart';
import '../cards/battle_card.dart';
import '../style.dart';
import '../words.dart';
import 'selection.dart';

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
  final void Function(String? id)? onFocus;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      final grid = _Grid(c.biggest);
      return AnimatedBuilder(
        animation: Listenable.merge([director, input]),
        builder: (context, _) {
          final event = director.event;
          final t = director.progress;
          final pieces = director.visiblePieces(view).toList();
          final byCell = {for (final u in pieces) cellOf(u, view.side): u};
          final centers = {
            for (final u in pieces)
              u.uid: grid.slot(cellOf(u, view.side)).center,
          };
          final focus = centers[event?.target];
          final origin = centers[event?.source];
          final hit =
              event?.type == EventType.damage && (event?.value ?? 0) > 0;
          final shake = hit
              ? Offset(math.sin(42 * t), math.cos(29 * t)) * (1 - t) * 4
              : Offset.zero;
          final shot =
              event?.type == EventType.attack ||
              event?.type == EventType.retaliate;
          final move = event?.type == EventType.advance;
          final cells = [
            for (var row = 0; row < 3; row++)
              for (var slot = 0; slot < laneSize; slot++)
                (row: row, slot: slot),
          ];
          final moving = cells
              .where(
                (cell) =>
                    byCell[cell]?.uid == event?.source && event?.source != null,
              )
              .firstOrNull;
          if (moving != null && (move || shot)) {
            cells.remove(moving);
            cells.add(moving);
          }

          return Transform.translate(
            offset: shake,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                for (var row = 0; row < 3; row++)
                  Positioned.fromRect(
                    rect: grid.lane(row),
                    child: _Lane(view: view, row: row, grid: grid),
                  ),
                for (final cell in cells)
                  Positioned.fromRect(
                    key: ValueKey('cell-${cell.row}-${cell.slot}'),
                    rect: grid.slot(cell),
                    child: _slot(context, cell, byCell[cell], grid, focus),
                  ),
                if (event != null && shot && origin != null && focus != null)
                  Positioned.fill(
                    child: IgnorePointer(
                      child: CustomPaint(painter: _Tracer(origin, focus, t)),
                    ),
                  ),
                if (event != null &&
                    focus != null &&
                    (hit ||
                        event.type == EventType.heal ||
                        (event.type == EventType.damage && event.value == 0)))
                  Positioned(
                    left: focus.dx - 44,
                    top: focus.dy - 26 - t * grid.cardHeight * .44,
                    width: 88,
                    child: IgnorePointer(
                      child: Opacity(
                        opacity: (1 - t * t * t).clamp(0, 1).toDouble(),
                        child: Text(
                          '${event.type == EventType.heal ? '+' : '−'}${event.value}',
                          textAlign: TextAlign.center,
                          style:
                              figures(
                                38,
                                color: hit
                                    ? const Color(0xffffcc9e)
                                    : Tone.mint,
                              ).copyWith(
                                shadows: const [
                                  Shadow(
                                    color: Colors.black,
                                    blurRadius: 5,
                                    offset: Offset(1, 2),
                                  ),
                                ],
                              ),
                        ),
                      ),
                    ),
                  ),
                if (event != null &&
                    (event.type == EventType.order ||
                        event.type == EventType.reveal ||
                        event.type == EventType.cancel ||
                        event.type == EventType.secretSet))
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
                        child: Text(
                          event.cardId == null
                              ? context.tr(
                                  event.type == EventType.cancel
                                      ? 'event.cancel'
                                      : 'battle.playCounter',
                                )
                              : pack.name(event.cardId!),
                          style: heading(20, color: Tone.gold),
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

  Widget _slot(
    BuildContext context,
    Cell at,
    Piece? piece,
    _Grid grid,
    Offset? target,
  ) {
    final selected = input.selection;
    final dest = selected?.match(view, at, piece);
    final marked = at.row == 2 && selected?.slot == at.slot;
    final highlight = interactive && (dest != null || marked);
    final t = director.progress;
    final event = director.event;
    final isActor = piece != null && event?.source == piece.uid;
    final damaged =
        piece != null &&
        event?.target == piece.uid &&
        event?.type == EventType.damage;
    final hitColor =
        dest is Attack || (piece != null && piece.owner != view.side)
        ? Tone.red
        : Tone.mint;

    Widget contents() {
      if (piece == null) {
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => input.activate(view, at, null),
          child: _Vacancy(
            active: highlight,
            marker: marked ? Tone.gold : hitColor,
            slot: at.slot,
          ),
        );
      }
      final choice = Selection.unit(piece.uid);
      final available = interactive && choice.options(view).isNotEmpty;
      final actor = isActor ? event?.type : null;
      var delta = Offset.zero;
      var scale = 1.0;
      if (actor == EventType.advance) {
        final end = grid.slot((row: 1, slot: event!.slot!)).center;
        delta = (end - grid.slot(at).center) * Curves.easeInOut.transform(t);
      } else if ((actor == EventType.attack || actor == EventType.retaliate) &&
          target != null) {
        final vector = target - grid.slot(at).center;
        delta = vector * math.sin(t * math.pi) * .25;
        scale = 1 + .06 * math.sin(t * math.pi);
      } else if (actor == EventType.deploy) {
        scale = .66 + .34 * Curves.easeOutBack.transform(t);
        delta = Offset(
          0,
          (1 - t) * grid.cardHeight * .25 * (piece.owner == view.side ? 1 : -1),
        );
      } else if (event?.type == EventType.recall &&
          event?.target == piece.uid) {
        scale = 1 - .8 * t;
      }
      final face = BattleCardWidget(
        pack: pack,
        card: pack.rules[piece.cardId],
        key: ValueKey('unit-${piece.uid}'),
        unit: piece,
        selected: choice.same(selected),
        available: available && selected == null,
        tilt: false,
        burn: actor == EventType.death ? t : 0,
        flash: damaged ? math.pow(1 - t, 3).toDouble() : 0,
      );
      return Transform.translate(
        offset: delta,
        child: Transform.scale(
          scale: scale,
          child: MouseRegion(
            onEnter: (_) => onFocus?.call(piece.cardId),
            onExit: (_) => onFocus?.call(null),
            child: PickSource(
              input: input,
              source: choice,
              view: view,
              id: piece.cardId,
              unit: piece,
              enabled: interactive,
              onTap: () => interactive
                  ? input.activate(view, at, piece)
                  : input.inspect(piece.cardId, piece),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  face,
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
                  if (highlight && dest is Attack)
                    IgnorePointer(
                      child: _ExchangeTag(
                        key: ValueKey('estimate-${piece.uid}'),
                        compact: grid.cardWidth < 96,
                        estimate: estimateFire(pack.rules, view, dest),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return DragTarget<Selection>(
      onWillAcceptWithDetails: (d) =>
          interactive && d.data.match(view, at, piece) != null,
      onAcceptWithDetails: (d) =>
          input.activate(view, at, piece, dragged: d.data),
      builder: (context, incoming, _) => Stack(
        fit: StackFit.expand,
        clipBehavior: Clip.none,
        children: [
          contents(),
          if (incoming.isNotEmpty)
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
    required this.estimate,
    required this.compact,
  });
  final bool compact;
  final FireEstimate estimate;

  @override
  Widget build(BuildContext context) {
    final (:dealt, :taken, :conditional) = estimate;
    final label = context.tr('battle.exchange', dealt, taken);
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
                vertical: 3,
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
                  SizedBox(width: compact ? 5 : 8),
                  if (!compact) ...[
                    const Icon(Icons.reply_rounded, size: 17, color: Tone.cyan),
                    const SizedBox(width: 3),
                  ],
                  Text(
                    taken == 0 ? '0' : '-$taken',
                    style: figures(size, color: Tone.cyan, spacing: 0),
                  ),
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
  double get labelHeight => size.height < 255
      ? 0
      : size.height < 360
      ? 16
      : 22;
  double get rowHeight => size.height / 3;
  double get cardWidth => math.max(
    1,
    math.min(
      (size.width - gap * 6) / 5,
      math.max(1, rowHeight - labelHeight - gap) * 1.64,
    ),
  );
  double get cardHeight =>
      math.max(1, math.min(cardWidth * 1.55, rowHeight - labelHeight - gap));
  Rect lane(int row) =>
      Rect.fromLTWH(0, row * rowHeight, size.width, rowHeight);
  Rect slot(Cell cell) => Rect.fromCenter(
    center: Offset(
      size.width / 2 + (cell.slot - 2) * (cardWidth + gap),
      (cell.row + .5) * rowHeight + labelHeight / 2,
    ),
    width: cardWidth,
    height: cardHeight,
  );
}

class _Lane extends StatelessWidget {
  const _Lane({required this.view, required this.row, required this.grid});
  final PlayerView view;
  final int row;
  final _Grid grid;
  @override
  Widget build(BuildContext context) {
    final front = row == 1;
    final color = front
        ? view.front == null
              ? Tone.gold
              : view.front == view.side
              ? Tone.mint
              : Tone.red
        : row == 0
        ? Tone.red
        : Tone.cyan;
    final status = view.front == null
        ? context.tr('battle.neutral')
        : context.tr(
            'battle.owner',
            context.tr(view.front == view.side ? 'you' : 'enemy'),
          );
    final label = front
        ? '${context.tr('battle.front')}  ·  $status'
        : context.tr(row == 0 ? 'battle.opp' : 'battle.self');
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            Colors.transparent,
            color.withValues(alpha: front ? .10 : .032),
            Colors.transparent,
          ],
        ),
        border: front
            ? Border.symmetric(
                horizontal: BorderSide(color: color.withValues(alpha: .32)),
              )
            : null,
      ),
      child: grid.labelHeight == 0
          ? null
          : Align(
              alignment: Alignment.topCenter,
              child: SizedBox(
                height: grid.labelHeight,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      width: 30,
                      height: 1,
                      color: color.withValues(alpha: .45),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      label,
                      style: TextStyle(
                        color: color,
                        fontSize: grid.labelHeight > 18 ? 12 : 10,
                        letterSpacing: 1.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Container(
                      width: 30,
                      height: 1,
                      color: color.withValues(alpha: .45),
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}

class _Vacancy extends StatelessWidget {
  const _Vacancy({
    required this.active,
    required this.marker,
    required this.slot,
  });
  final bool active;
  final Color marker;
  final int slot;
  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      borderRadius: corners,
      color: active ? marker.withValues(alpha: .12) : const Color(0x33091413),
      border: Border.all(
        width: active ? 1.8 : 1,
        color: active ? marker : const Color(0x385b8076),
      ),
    ),
    child: Center(
      child: active
          ? Icon(Icons.add_circle_outline, color: marker, size: 25)
          : Text(
              ['I', 'II', 'III', 'IV', 'V'][slot],
              style: figures(15, color: const Color(0x4785a59c), spacing: 2),
            ),
    ),
  );
}

class _Tracer extends CustomPainter {
  const _Tracer(this.start, this.end, this.t);
  final Offset start, end;
  final double t;
  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(start.dx, start.dy)
      ..quadraticBezierTo(
        (start.dx + end.dx) / 2 + 18,
        (start.dy + end.dy) / 2 - 28,
        end.dx,
        end.dy,
      );
    final line = path.computeMetrics().firstOrNull;
    if (line == null) return;
    final distance = line.length * t;
    final stroke = line.extractPath(math.max(0, distance - 65), distance);
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..color = Tone.orange
      ..strokeWidth = 6;
    canvas.drawPath(stroke, pen);
    canvas.drawPath(
      stroke,
      pen
        ..color = Tone.paper
        ..strokeWidth = 2.5,
    );
  }

  @override
  bool shouldRepaint(_Tracer old) => true;
}
