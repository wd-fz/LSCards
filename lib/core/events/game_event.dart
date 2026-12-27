import '../engine/codec.dart';
import '../models/match.dart';
import '../models/types.dart';

enum EventType {
  mulligan,
  turn,
  draw,
  overdraw,
  fatigue,
  credits,
  order,
  deploy,
  advance,
  capture,
  attack,
  retaliate,
  damage,
  heal,
  buff,
  trait,
  death,
  recall,
  suppress,
  pin,
  immunity,
  link,
  retreat,
  secretSet,
  reveal,
  cancel,
  victory,
  error,
  intel,
  unmask,
  control,
  morale,
  convert,
  salvage,
  promote,
  capacity,
}

/// Public events cannot contain a drawn card, secret payload or deck index.
/// For events with two pieces, source acts on target. Value is the actual delta.
final class GameEvent {
  const GameEvent(
    this.type, {
    this.side,
    this.source,
    this.target,
    this.cardId,
    this.slot,
    this.value,
    this.defense,
    this.exposed,
    this.code,
  });
  final EventType type;
  final Side? side;
  final int? source, target, value, defense, slot;
  final String? cardId, code;

  /// A unit becomes public at this exact point. Its current damage and bonuses
  /// cannot be inferred from either the printed stats or the final board.
  final Piece? exposed;

  // Old event streams may contain these markers. Neither belongs to the
  // public journal, mixer or animation queue, even in a replay.
  bool get privateCounter =>
      type == EventType.secretSet ||
      type == EventType.credits && code == 'disarm';

  factory GameEvent.fromJson(Json j) => GameEvent(
    EventType.values.byName(j['type'] as String),
    side: enumOrNull(Side.values, j['side']),
    source: j['source'] as int?,
    target: j['target'] as int?,
    value: j['value'] as int?,
    defense: j['defense'] as int?,
    exposed: j['exposed'] == null ? null : Piece.fromJson(asJson(j['exposed'])),
    slot: j['slot'] as int?,
    cardId: j['cardId'] as String?,
    code: j['code'] as String?,
  );

  Json toJson() => {
    'type': type.name,
    'side': ?side?.name,
    'source': ?source,
    'target': ?target,
    'value': ?value,
    'defense': ?defense,
    'exposed': ?exposed?.toJson(),
    'slot': ?slot,
    'cardId': ?cardId,
    'code': ?code,
  };
}

final class Transition {
  Transition(this.state, Iterable<GameEvent> events)
    : events = List.unmodifiable(events);

  final MatchState state;
  final List<GameEvent> events;
  bool get accepted => !events.any((e) => e.type == EventType.error);
}
