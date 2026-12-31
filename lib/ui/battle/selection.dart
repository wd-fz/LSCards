import 'dart:math' as math;
import 'dart:ui' show ClipOp;

import 'package:flutter/gestures.dart'
    show Drag, ImmediateMultiDragGestureRecognizer;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/core.dart';
import '../../pack/kpack.dart';
import '../style.dart';
import '../words.dart';

typedef Cell = ({int row, int slot});
typedef Sight = ({Offset from, Offset to, double clearance, List<Rect> stamps});

String hqLoss(BuildContext c, int dealt) =>
    dealt == 0 ? c.tr('battle.blocked') : '${c.tr('battle.defense')} −$dealt';

Cell cellOf(Piece piece, Side viewer) => (
  row: piece.lane == Lane.front
      ? 1
      : piece.owner == viewer
      ? 2
      : 0,
  slot: piece.slot,
);

/// A selection is not a game action. In particular, manual deployment effects
/// choose a destination first and an effect target second, then dispatch once.
final class Selection {
  const Selection.hand(int index, {this.slot}) : hand = index, unit = null;
  const Selection.unit(int uid) : unit = uid, hand = null, slot = null;
  final int? hand, unit, slot;

  bool same(Selection? other) =>
      other != null && other.hand == hand && other.unit == unit;

  Iterable<GameAction> options(PlayerView view) => view.legal.where(
    (a) => switch (a) {
      Play p => hand == p.index && (slot == null || slot == p.slot),
      Advance p => p.unit == unit,
      Attack p => p.unit == unit,
      _ => false,
    },
  );

  Play? unselectedTarget(PlayerView view) =>
      options(view)
          .whereType<Play>()
          .where((a) => a.target == null && a.slot == slot)
          .firstOrNull;
  // 只有无目标的指令和反制可拖到战场任意位置。
  bool untargeted(PlayerView view) =>
      slot == null && unselectedTarget(view) != null;

  GameAction? match(PlayerView view, Cell cell, Piece? piece) => options(view)
      .where(
        (a) => switch (a) {
          Play p when p.slot != null && slot == null =>
            piece == null && cell.row == 2 && cell.slot == p.slot,
          Play p => p.target == null ? p.slot == null : p.target == piece?.uid,
          Advance m => piece == null && cell.row == 1 && cell.slot == m.slot,
          Attack a => a.target == piece?.uid,
          _ => false,
        },
      )
      .firstOrNull;
}

final class BattleInput extends ChangeNotifier {
  BattleInput(
    this._submit, {
    this.guide,
    this.onMiss,
    this.onZoom,
    this.onRead,
  });
  final ValueChanged<Selection>? onRead;
  final VoidCallback? onZoom;
  final VoidCallback? onMiss;
  // Keep the moving caption on the same layer as the reticle. Recompute only
  // when crossing a hit zone, never on each pointer pixel.
  final hint = ValueNotifier<String>('');
  void Function(String)? guideLabel;
  (Cell?, int?, bool)? _zone;
  void hover(Cell? at, int? uid, bool advancing, String Function() describe) {
    final key = (at, uid, advancing);
    if (!dragging || key == _zone) return;
    _zone = key;
    final label = describe();
    hint.value = label;
    guideLabel?.call(label);
  }

  bool locked = false;
  Selection? reading;
  Selection? _keyboard;
  int _cursor = 0;
  bool get targeting => _keyboard != null;
  ({String id, Piece? unit, bool reserved})? enlarged;
  bool get hasFocus =>
      enlarged != null || reading != null || _selection != null;

  // Pointer taps only inspect. Keyboard navigation previews one of the
  // projected actions and only Enter can commit that selection.
  void read(Selection item) {
    if (_disposed || dragging) return;
    if (onRead case final inspect?) {
      inspect(item);
      return;
    }
    _keyboard = null;
    hot.value = null;
    if (_selection?.slot == null) _selection = null;
    reading = item.same(reading) ? null : item;
    notifyListeners();
  }

  void back() {
    if (enlarged != null) {
      enlarged = null;
      notifyListeners();
    } else if (reading != null && selection?.slot != null) {
      reading = null;
      notifyListeners();
    } else {
      clear();
    }
  }

  void clear() {
    if (_disposed) return;
    stop();
    enlarged = null;
    reading = null;
    _keyboard = null;
    choose(null);
  }

  void keys(PlayerView view, Selection item) {
    if (locked || dragging || _disposed) return;
    reading = item;
    _cursor = 0;
    _keyboard = item.options(view).isEmpty ? null : item;
    _markCandidate(view);
    choose(_keyboard);
  }

  GameAction? candidate(PlayerView view) {
    // The hand choice comes after confirming a drop or board target.
    final routes = <(int?, int?)>{};
    final list = _keyboard
        ?.options(view)
        .where(
          (a) =>
              a is! Play ||
              a.handTarget == null && a.option == null ||
              routes.add((a.slot, a.target)),
        )
        .toList();
    return list == null || list.isEmpty ? null : list[_cursor % list.length];
  }

  void cycle(PlayerView view, int delta) {
    if (locked || dragging) return;
    if (_keyboard == null) {
      final sources = [
        for (final i in view.handOrder) Selection.hand(i),
        for (final u in view.pieces) Selection.unit(u.uid),
      ];
      if (sources.isEmpty) return;
      final old = sources.indexWhere((s) => s.same(reading));
      read(sources[(old == -1 ? 0 : old + delta) % sources.length]);
      return;
    }
    _cursor += delta;
    _markCandidate(view);
    notifyListeners();
  }

  void _markCandidate(PlayerView v) {
    final a = candidate(v);
    final target = switch (a) {
      Attack attack => attack.target,
      Play play => play.target,
      _ => null,
    };
    hot.value = target != null
        ? cellOf(v.piece(target)!, v.side)
        : switch (a) {
            Advance move => (row: 1, slot: move.slot),
            Play play => (
              row: play.slot == null ? -1 : 2,
              slot: play.slot ?? -1,
            ),
            _ => null,
          };
  }

  // Drop stale actions on a network update, retaining a public preview
  // only if the same object is still in the same seat.
  void refresh(PlayerView before, PlayerView after) {
    final old = reading;
    final index = old?.hand;
    final keep =
        before.side == after.side &&
        old != null &&
        (index != null
            ? index < after.handOrder.length &&
                  index < before.handOrder.length &&
                  after.handCard(index) == before.handCard(index)
            : after.piece(old.unit!) != null);
    stop();
    enlarged = null;
    reading = keep ? old : null;
    _keyboard = null;
    choose(null);
  }

  void confirmKey(PlayerView view) {
    if (locked || dragging) return;
    final index = reading?.hand;
    if (index != null && view.reserved(index)) return;
    final next = candidate(view);
    if (next == null) {
      if (reading != null) keys(view, reading!);
      return;
    }
    clear();
    _submit(next);
  }

  final ValueChanged<Sight?>? guide;
  final surface = GlobalKey();
  final void Function(GameAction action) _submit;
  final ValueNotifier<Sight?> sight = ValueNotifier(null);
  Rect? aimTarget;
  List<Rect> aimStamps = const [];
  final overlay = GlobalKey();

  Selection? _selection;
  Selection? get selection => _selection;
  void choose(Selection? choice) {
    _selection = choice;
    notifyListeners();
  }

  final hot = ValueNotifier<Cell?>(null);
  Selection? _drag;
  bool _disposed = false;
  bool get dragging => _drag != null;
  bool accepts(Selection source) =>
      !_disposed && identical(_drag, source) && identical(_selection, source);

  void begin(PlayerView view, Selection source, Offset from) {
    if (locked || dragging || _disposed || source.options(view).isEmpty) return;
    // On narrow screens the inspected order replaces the hand. Keep its
    // drag recognizer mounted until release or cancellation.
    if (!identical(reading, source)) reading = null;
    _keyboard = null;
    _zone = null;
    hint.value = "";
    _drag = source;
    final start = guide == null ? _local(from) : from;
    sight.value = (from: start, to: start, clearance: 0.0, stamps: const []);
    choose(source);
  }

  /// Only a drop may initiate an order, deployment, attack or advance.
  /// A targeted deployment reserves its gap locally until the target is
  /// chosen. Nothing has been charged or sent to the engine at this point.
  void drop(Selection source, GameAction action) {
    if (locked || !accepts(source)) return;
    stop();
    if (action is Play && action.slot != null && action.target != null) {
      choose(Selection.hand(action.index, slot: action.slot));
      return;
    }
    choose(null);
    _submit(action);
  }

  void tapPiece(PlayerView view, Piece piece) {
    if (dragging) return;
    final source = _selection;
    if (!locked && source != null && source.slot != null && !targeting) {
      final action = source.match(view, cellOf(piece, view.side), piece);
      if (action is Play && action.target == piece.uid) {
        choose(null);
        _submit(action);
        return;
      }
    }
    read(Selection.unit(piece.uid));
  }

  void confirmSolo(PlayerView view) {
    if (locked || dragging || _selection?.slot == null) return;
    final action = _selection?.unselectedTarget(view);
    if (action == null) return;
    choose(null);
    _submit(action);
  }

  void inspect(String id, [Piece? unit, bool reserved = false]) {
    if (dragging || _disposed) return;
    onZoom?.call();
    enlarged = (id: id, unit: unit, reserved: reserved);
    notifyListeners();
  }

  Offset _local(Offset point) {
    final box = overlay.currentContext?.findRenderObject() as RenderBox?;
    return box?.globalToLocal(point) ?? point;
  }

  void aim(Offset to) {
    if (_disposed) return;
    final current = sight.value;
    if (current == null) return;
    final target = aimTarget;
    final destination = target?.center ?? to;
    final end = guide == null ? _local(destination) : destination;
    final ray = end - current.from;
    // Stop at the edge intersected by this ray. Using the shortest side
    // alone put diagonal arrowheads over the projected defense number.
    final clearance = target == null || ray == Offset.zero
        ? 0.0
        : math.min(target.width / ray.dx.abs(), target.height / ray.dy.abs()) *
                  ray.distance /
                  2 +
              5;
    final next = (
      from: current.from,
      to: end,
      clearance: clearance,
      stamps: guide == null && aimStamps.isNotEmpty
          ? [for (final r in aimStamps) r.shift(_local(Offset.zero))]
          : aimStamps,
    );
    if (guide != null) {
      guide!(next);
    } else {
      sight.value = next;
    }
  }

  void stop() {
    if (dragging) guide?.call(null);
    if (dragging && identical(reading, _drag)) reading = null;
    _drag = null;
    aimTarget = null;
    aimStamps = const [];
    if (_disposed) return;
    hot.value = null;
    sight.value = null;
  }

  void end(Selection source) {
    if (_disposed || !source.same(_drag)) return;
    stop();
    // A cancelled or illegal drag must never leave a tappable selection.
    if (_selection?.slot == null) {
      choose(null);
      onMiss?.call();
    }
  }

  @override
  void dispose() {
    if (dragging) guide?.call(null);
    _disposed = true;
    hint.dispose();
    hot.dispose();
    sight.dispose();
    super.dispose();
  }
}

typedef DropHit = ({Cell cell, GameAction action});

/// Points to the *current* board and layout even if they changed mid-drag.
/// Both the browser guide and Flutter's DragTarget use the same locator.
class DropSurface extends StatelessWidget {
  DropSurface({
    required BattleInput input,
    required this.locate,
    required this.child,
  }) : super(key: input.surface);

  final DropHit? Function(Selection, Offset) locate;
  final Widget child;
  @override
  Widget build(BuildContext context) =>
      KeyedSubtree(key: const ValueKey('play-field'), child: child);
}

/// A Flutter drag avatar rebuilds its overlay on every move. When a separate
/// cursor is available, only changes of target should invalidate the table.
class _GuidedDrag implements Drag {
  _GuidedDrag(this.input, this.source, this.position);
  final BattleInput input;
  final Selection source;
  Offset position;

  DropHit? get _hit {
    final board = input.surface.currentWidget;
    return board is DropSurface ? board.locate(source, position) : null;
  }

  @override
  void update(DragUpdateDetails details) {
    if (!input.accepts(source)) return;
    position += details.delta;
    input.hot.value = _hit?.cell;
    input.aim(position);
  }

  @override
  void end(DragEndDetails details) {
    if (!input.accepts(source)) return;
    final hit = _hit;
    if (hit != null) input.drop(source, hit.action);
    input.end(source);
  }

  @override
  void cancel() {
    if (input.accepts(source)) input.end(source);
  }
}

String reasonText(BuildContext c, BlockReason reason) =>
    c.tr('ui.${reason.code}', reason.amount);

String describeSource(
  BuildContext c,
  KPack pack,
  PlayerView v,
  Selection item,
) {
  final p = item.unit == null ? null : v.piece(item.unit!);
  if (p == null && item.hand == null) {
    // The deployment animation may precede the next projected snapshot.
    return '';
  }
  final position = p == null
      ? ''
      : c.tr(
          'ui.place',
          c.tr(p.lane == Lane.front ? 'ui.frontLine' : 'ui.supportLine'),
          p.slot + 1,
        );
  if (p?.masked == true) return '${c.tr('ui.hidden')}，$position';
  final card = pack.rules[p?.cardId ?? v.handCard(item.hand!)];
  if (p == null && v.reserved(item.hand!)) {
    return '${pack.name(card.id)}，${c.tr('battle.secrets')}';
  }
  final why = p == null
      ? explainCard(v, pack.rules, item.hand!)
      : explainUnit(v, pack.rules, p.uid);
  return [
    pack.name(card.id),
    c.tr('kind.${card.kind.name}'),
    if (p != null)
      position
    else if (card.kind != CardKind.headquarters)
      c.tr('ui.costLine', card.cost),
    if (card.kind == CardKind.headquarters)
      '${c.tr('battle.defense')} ${p?.health ?? card.health}'
    else if (card.kind.isUnit)
      c.tr('ui.stats', p?.attack ?? card.attack, p?.health ?? card.health),
    if (p == null)
      pack.description(card.id)
    else ...[
      for (final trait in p.traits) c.tr('trait.${trait.name}'),
      if (p.suppressed) c.tr('battle.suppressed'),
      if (p.immune) c.tr('effect.immunity'),
    ],
    why == null
        ? c.tr(p == null ? 'ui.ready' : 'ui.active')
        : reasonText(c, why),
  ].where((t) => t.isNotEmpty).join('，');
}

class PickSource extends StatelessWidget {
  const PickSource({
    super.key,
    required this.input,
    required this.source,
    required this.view,
    required this.child,
    required this.onTap,
    required this.pack,
    required this.id,
    this.unit,
    this.enabled = true,
  });
  final BattleInput input;
  final Selection source;
  final PlayerView view;
  final Widget child;
  final String id;
  final KPack pack;
  final Piece? unit;
  final VoidCallback onTap;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    void enlarge() => input.inspect(
      id,
      unit,
      source.hand != null && view.reserved(source.hand!),
    );
    final gesture = _CardFocus(
      onTap: onTap,
      label: describeSource(context, pack, view, source),
      onActivate: () {
        if (input.targeting) {
          input.confirmKey(view);
        } else if (enabled) {
          input.keys(view, source);
        } else {
          onTap();
        }
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        onLongPress: enlarge,
        onSecondaryTap: enlarge,
        child: child,
      ),
    );
    if (!enabled || source.options(view).isEmpty) return gesture;
    void begin() {
      final box = context.findRenderObject() as RenderBox;
      input.begin(
        view,
        source,
        box.localToGlobal(box.size.center(Offset.zero)),
      );
    }

    if (input.guide != null) {
      return MouseRegion(
        cursor: SystemMouseCursors.grab,
        child: RawGestureDetector(
          gestures: {
            ImmediateMultiDragGestureRecognizer:
                GestureRecognizerFactoryWithHandlers<
                  ImmediateMultiDragGestureRecognizer
                >(ImmediateMultiDragGestureRecognizer.new, (recognizer) {
                  recognizer.onStart = (point) {
                    if (input.dragging || !context.mounted) return null;
                    begin();
                    return input.accepts(source)
                        ? _GuidedDrag(input, source, point)
                        : null;
                  };
                }),
          },
          child: gesture,
        ),
      );
    }
    return MouseRegion(
      cursor: SystemMouseCursors.grab,
      child: Draggable<Selection>(
        data: source,
        maxSimultaneousDrags: input.dragging ? 0 : 1,
        dragAnchorStrategy: pointerDragAnchorStrategy,
        feedback: const SizedBox.shrink(),
        onDragStarted: begin,
        onDragUpdate: (e) => input.aim(e.globalPosition),
        onDragEnd: (_) => input.end(source),
        child: gesture,
      ),
    );
  }
}

class _CardFocus extends StatefulWidget {
  const _CardFocus({
    required this.child,
    required this.label,
    required this.onActivate,
    required this.onTap,
  });
  final Widget child;
  final String label;
  final VoidCallback onActivate, onTap;
  @override
  State<_CardFocus> createState() => _CardFocusState();
}

class _CardFocusState extends State<_CardFocus> {
  bool focused = false;
  @override
  Widget build(BuildContext context) => Focus(
    onFocusChange: (v) {
      if (mounted) setState(() => focused = v);
    },
    onKeyEvent: (node, e) {
      if (e.logicalKey != LogicalKeyboardKey.enter &&
          e.logicalKey != LogicalKeyboardKey.numpadEnter) {
        return KeyEventResult.ignored;
      }
      if (e is KeyDownEvent) widget.onActivate();
      return KeyEventResult.handled;
    },
    child: Semantics(
      button: true,
      label: widget.label,
      excludeSemantics: true,
      onTap: widget.onTap,
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          border: focused ? Border.all(color: Tone.paper, width: 2) : null,
          borderRadius: corners,
        ),
        child: widget.child,
      ),
    ),
  );
}

class AimPainter extends CustomPainter {
  AimPainter(this.sight) : super(repaint: sight);
  final ValueNotifier<Sight?> sight;
  @override
  void paint(Canvas canvas, Size size) {
    final aim = sight.value;
    if (aim == null || (aim.to - aim.from).distance < 14) return;
    canvas.save();
    for (final rect in aim.stamps) {
      canvas.clipRect(rect, clipOp: ClipOp.difference);
    }
    // Keep the arc off both cards' damage numbers on a direct hit.
    final delta = aim.to - aim.from;
    final margin = math.min(aim.clearance, delta.distance * .38);
    final gap = delta / delta.distance * margin;
    final a = aim.from + gap, b = aim.to - gap;
    final bend = math.min(100.0, (a - b).distance * .24);
    final path = Path()
      ..moveTo(a.dx, a.dy)
      ..cubicTo(
        a.dx,
        a.dy - bend,
        b.dx - (b.dx - a.dx) * .23,
        margin > 0 ? b.dy + (a.dy - b.dy) * .25 : b.dy - bend,
        b.dx,
        b.dy,
      );
    final edge = Paint()
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke
      ..strokeWidth = 7
      ..color = Colors.black54;
    canvas.drawPath(path, edge);
    canvas.drawPath(
      path,
      edge
        ..strokeWidth = 3
        ..color = Tone.gold,
    );
    if (margin == 0) canvas.drawCircle(b, 22, edge..strokeWidth = 2);
    canvas.drawCircle(a, 5, edge..style = PaintingStyle.fill);
    final metric = path.computeMetrics().first;
    final tangent = metric.getTangentForOffset(metric.length - 4);
    if (tangent != null) {
      canvas.save();
      canvas.translate(tangent.position.dx, tangent.position.dy);
      canvas.rotate(tangent.vector.direction);
      canvas.drawPath(
        Path()
          ..moveTo(6, 0)
          ..lineTo(-13, -8)
          ..lineTo(-9, 0)
          ..lineTo(-13, 8)
          ..close(),
        edge,
      );
      canvas.restore();
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(AimPainter old) => sight != old.sight;
}
