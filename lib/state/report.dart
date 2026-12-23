part of 'match_controller.dart';

/// Public values through one replay step. Counts include summoned units,
/// resolved orders and revealed counters only.
typedef SideReport = ({
  int defense,
  int deployed,
  int lost,
  int captured,
  int orders,
  int revealed,
});
typedef ReportPoint = ({int turn, Side? front, SideReport a, SideReport b});

final class BattleReport {
  BattleReport._(this.points, this.peak);

  final List<ReportPoint> points;
  final int peak;

  factory BattleReport._from(ReplayTimeline replay) {
    if (replay.winner == null) throw StateError('Unfinished match');
    final first = replay._states.first;
    final headquarters = {
      for (final u in first.pieces)
        if (replay._engine.rules[u.cardId].kind == CardKind.headquarters)
          u.owner: u.uid,
    };
    final counts = <(Side, EventType), int>{};
    final series = <ReportPoint>[];
    var high = 1;
    for (final (step, state) in replay._states.indexed) {
      for (final event in replay.events(step)) {
        final side = event.side;
        if (side == null) continue;
        counts.update(
          (side, event.type),
          (value) => value + 1,
          ifAbsent: () => 1,
        );
      }
      SideReport score(Side side) {
        final hp = state.piece(headquarters[side]!)!.health;
        if (hp > high) high = hp;
        int count(EventType t) => counts[(side, t)] ?? 0;
        return (
          defense: hp,
          deployed: count(EventType.deploy),
          lost: count(EventType.death),
          captured: count(EventType.capture),
          orders: count(EventType.order),
          revealed: count(EventType.reveal),
        );
      }

      series.add((
        turn: state.turn,
        front: state.front,
        a: score(Side.a),
        b: score(Side.b),
      ));
    }
    return BattleReport._(List.unmodifiable(series), high);
  }

  bool changed(int at) {
    if (at == 0) return false;
    final now = points[at], before = points[at - 1];
    return now.front != before.front ||
        now.a.defense != before.a.defense ||
        now.b.defense != before.b.defense;
  }

  /// Skip uneventful steps in either direction, including multiple changes
  /// within the same turn. Step zero is the opening, never a fabricated hit.
  int? changeFrom(int step, {required bool forward}) {
    final delta = forward ? 1 : -1;
    for (var i = step + delta; i > 0 && i < points.length; i += delta) {
      if (changed(i)) return i;
    }
    return null;
  }

  int turnStart(int step) {
    final turn = points[step].turn;
    while (step > 0 && points[step - 1].turn == turn) {
      step--;
    }
    return step;
  }
}
