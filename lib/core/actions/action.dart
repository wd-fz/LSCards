import '../engine/codec.dart';

sealed class GameAction {
  const GameAction();

  factory GameAction.fromJson(Json j) => switch (j['type']) {
    'mulligan' => Mulligan((j['indices'] as List<Object?>).cast<int>()),
    'play' => Play(
      j['index'] as int,
      slot: j['slot'] as int?,
      target: j['target'] as int?,
      handTarget: j['handTarget'] as int?,
      option: j['option'] as String?,
    ),
    'advance' => Advance(j['unit'] as int, j['slot'] as int),
    'attack' => Attack(j['unit'] as int, j['target'] as int),
    'disarm' => Disarm(j['index'] as int),
    'reserve' => const CallReserve(),
    'end' => const EndTurn(),
    'resign' => const Resign(),
    _ => throw const FormatException('Unknown action'),
  };

  Json toJson();
}

final class Mulligan extends GameAction {
  Mulligan([Iterable<int> indices = const []])
    : indices = List.unmodifiable(indices);
  final List<int> indices;
  bool sameSelection(Mulligan other) =>
      indices.length == other.indices.length &&
      other.indices.toSet().length == other.indices.length &&
      other.indices.every(indices.contains);
  @override
  Json toJson() => {'type': 'mulligan', 'indices': indices};
}

final class Play extends GameAction {
  const Play(
    this.index, {
    this.slot,
    this.target,
    this.handTarget,
    this.option,
  });
  final int index;
  final int? slot, target;

  /// Index in the acting hand before this play is paid and removed.
  final int? handTarget;
  final String? option;
  @override
  Json toJson() => {
    'type': 'play',
    'index': index,
    'slot': ?slot,
    'target': ?target,
    'handTarget': ?handTarget,
    'option': ?option,
  };
}

final class Advance extends GameAction {
  const Advance(this.unit, this.slot);
  final int unit, slot;
  @override
  Json toJson() => {'type': 'advance', 'unit': unit, 'slot': slot};
}

final class Attack extends GameAction {
  const Attack(this.unit, this.target);
  final int unit, target;
  @override
  Json toJson() => {'type': 'attack', 'unit': unit, 'target': target};
}

/// Return an activated counter to its owner's hand before ending the turn.
final class Disarm extends GameAction {
  const Disarm(this.index);
  final int index;
  @override
  Json toJson() => {'type': 'disarm', 'index': index};
}

final class CallReserve extends GameAction {
  const CallReserve();
  @override
  Json toJson() => {'type': 'reserve'};
}

final class EndTurn extends GameAction {
  const EndTurn();
  @override
  Json toJson() => {'type': 'end'};
}

final class Resign extends GameAction {
  const Resign();
  @override
  Json toJson() => {'type': 'resign'};
}
