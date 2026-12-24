import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/core.dart';
import '../style.dart';

typedef Cell = ({int row, int slot});
typedef Sight = ({Offset from, Offset to});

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
  BattleInput(this._submit, this._inspect);
  final void Function(GameAction action) _submit;
  final void Function(String id, Piece? piece) _inspect;
  final ValueNotifier<Sight?> sight = ValueNotifier(null);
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
    if (dragging || _disposed || source.options(view).isEmpty) return;
    _drag = source;
    sight.value = (from: _local(from), to: _local(from));
    choose(source);
  }

  /// Only a drop may initiate an order, deployment, attack or advance.
  /// A targeted deployment reserves its gap locally until the target is
  /// chosen. Nothing has been charged or sent to the engine at this point.
  void drop(Selection source, GameAction action) {
    if (!accepts(source)) return;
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
    if (source != null && source.slot != null) {
      final action = source.match(view, cellOf(piece, view.side), piece);
      if (action is Play && action.target == piece.uid) {
        choose(null);
        _submit(action);
        return;
      }
    }
    inspect(piece.cardId, piece);
  }

  void confirmSolo(PlayerView view) {
    if (dragging || _selection?.slot == null) return;
    final action = _selection?.unselectedTarget(view);
    if (action == null) return;
    choose(null);
    _submit(action);
  }

  void inspect(String id, [Piece? unit]) {
    if (!dragging && !_disposed) _inspect(id, unit);
  }

  Offset _local(Offset point) {
    final box = overlay.currentContext?.findRenderObject() as RenderBox?;
    return box?.globalToLocal(point) ?? point;
  }

  void aim(Offset to) {
    if (_disposed) return;
    final current = sight.value;
    if (current != null) sight.value = (from: current.from, to: _local(to));
  }

  void stop() {
    _drag = null;
    if (_disposed) return;
    hot.value = null;
    sight.value = null;
  }

  void end(Selection source) {
    if (_disposed || !source.same(_drag)) return;
    stop();
    // A cancelled or illegal drag must never leave a tappable selection.
    if (_selection?.slot == null) choose(null);
  }

  @override
  void dispose() {
    _disposed = true;
    hot.dispose();
    sight.dispose();
    super.dispose();
  }
}

class PickSource extends StatelessWidget {
  const PickSource({
    super.key,
    required this.input,
    required this.source,
    required this.view,
    required this.child,
    required this.onTap,
    required this.id,
    this.unit,
    this.enabled = true,
  });
  final BattleInput input;
  final Selection source;
  final PlayerView view;
  final Widget child;
  final String id;
  final Piece? unit;
  final VoidCallback onTap;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final gesture = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      onLongPress: () => input.inspect(id, unit),
      onSecondaryTap: () => input.inspect(id, unit),
      child: child,
    );
    if (!enabled || source.options(view).isEmpty) return gesture;
    return MouseRegion(
      cursor: SystemMouseCursors.grab,
      child: Draggable<Selection>(
        data: source,
        maxSimultaneousDrags: input.dragging ? 0 : 1,
        dragAnchorStrategy: pointerDragAnchorStrategy,
        feedback: const FractionalTranslation(
          translation: Offset(-.5, -.5),
          child: Icon(
            Icons.center_focus_strong,
            size: 36,
            color: Tone.gold,
            shadows: [Shadow(color: Colors.black, blurRadius: 6)],
          ),
        ),
        onDragStarted: () {
          final box = context.findRenderObject() as RenderBox;
          input.begin(
            view,
            source,
            box.localToGlobal(box.size.center(Offset.zero)),
          );
        },
        onDragUpdate: (e) => input.aim(e.globalPosition),
        onDragEnd: (_) => input.end(source),
        child: gesture,
      ),
    );
  }
}

class AimPainter extends CustomPainter {
  AimPainter(this.sight) : super(repaint: sight);
  final ValueNotifier<Sight?> sight;
  @override
  void paint(Canvas canvas, Size size) {
    final aim = sight.value;
    if (aim == null || (aim.to - aim.from).distance < 14) return;
    final a = aim.from, b = aim.to;
    final bend = math.min(100.0, (a - b).distance * .24);
    final path = Path()
      ..moveTo(a.dx, a.dy)
      ..cubicTo(
        a.dx,
        a.dy - bend,
        b.dx - (b.dx - a.dx) * .23,
        b.dy - bend,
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
    canvas.drawCircle(b, 22, edge..strokeWidth = 2);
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
  }

  @override
  bool shouldRepaint(AimPainter old) => sight != old.sight;
}
