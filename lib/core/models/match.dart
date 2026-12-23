import '../engine/codec.dart';
import 'cards.dart';
import 'types.dart';

const laneSize = 5;
const creditLimit = 12;
const handLimit = 9;
const secretLimit = 3;

/// A permanent identity, independent of the current slot and of the card ID.
final class Piece {
  Piece({
    required this.uid,
    required this.owner,
    required this.cardId,
    required this.slot,
    required this.attack,
    required this.health,
    required this.maxHealth,
    this.lane = Lane.support,
    this.armor = 0,
    Iterable<Trait> traits = const [],
    this.fresh = false,
    this.moved = false,
    this.attacks = 0,
    this.suppressed = false,
  }) : traits = Set.unmodifiable(traits);

  factory Piece.deploy(
    int uid,
    Side owner,
    CardDef card,
    int slot, {
    bool fresh = true,
  }) => Piece(
    uid: uid,
    owner: owner,
    cardId: card.id,
    slot: slot,
    attack: card.attack,
    health: card.health,
    maxHealth: card.health,
    armor: card.armor,
    traits: card.traits,
    fresh: fresh,
  );

  final int uid;
  final Side owner;
  final String cardId;
  final Lane lane;
  final int slot;
  final int attack, health, maxHealth, armor;
  final Set<Trait> traits;
  final bool fresh, moved, suppressed;
  final int attacks;

  bool has(Trait t) => traits.contains(t);
  bool adjacent(Piece other) =>
      owner == other.owner &&
      lane == other.lane &&
      (slot - other.slot).abs() == 1;

  Piece copyWith({
    int? slot,
    Lane? lane,
    int? attack,
    int? health,
    int? maxHealth,
    int? armor,
    Iterable<Trait>? traits,
    bool? fresh,
    bool? moved,
    int? attacks,
    bool? suppressed,
  }) => Piece(
    uid: uid,
    owner: owner,
    cardId: cardId,
    slot: slot ?? this.slot,
    lane: lane ?? this.lane,
    attack: attack ?? this.attack,
    health: health ?? this.health,
    maxHealth: maxHealth ?? this.maxHealth,
    armor: armor ?? this.armor,
    traits: traits ?? this.traits,
    fresh: fresh ?? this.fresh,
    moved: moved ?? this.moved,
    attacks: attacks ?? this.attacks,
    suppressed: suppressed ?? this.suppressed,
  );

  factory Piece.fromJson(Json j) => Piece(
    uid: j['uid'] as int,
    owner: Side.values.byName(j['owner'] as String),
    cardId: j['cardId'] as String,
    slot: j['slot'] as int,
    lane: Lane.values.byName(j['lane'] as String),
    attack: j['attack'] as int,
    health: j['health'] as int,
    maxHealth: j['maxHealth'] as int,
    armor: j['armor'] as int,
    fresh: j['fresh'] as bool,
    moved: j['moved'] as bool,
    suppressed: j['suppressed'] as bool,
    attacks: j['attacks'] as int,
    traits: strings(j['traits']).map(Trait.values.byName),
  );

  Json toJson() => {
    'uid': uid,
    'owner': owner.name,
    'cardId': cardId,
    'lane': lane.name,
    'slot': slot,
    'attack': attack,
    'health': health,
    'maxHealth': maxHealth,
    'armor': armor,
    'traits': traits.map((t) => t.name).toList()..sort(),
    'fresh': fresh,
    'moved': moved,
    'attacks': attacks,
    'suppressed': suppressed,
  };
}

final class Commander {
  Commander({
    required this.faction,
    this.credits = 0,
    this.capacity = 0,
    this.fatigue = 0,
    this.reserve = false,
    Iterable<String> deck = const [],
    Iterable<String> hand = const [],
    Iterable<String> secrets = const [],
    Iterable<String> discard = const [],
  }) : deck = List.unmodifiable(deck),
       hand = List.unmodifiable(hand),
       secrets = List.unmodifiable(secrets),
       discard = List.unmodifiable(discard);

  final String faction;
  final int credits, capacity, fatigue;
  final bool reserve;
  final List<String> deck, hand, secrets, discard;

  Commander copyWith({
    int? credits,
    int? capacity,
    int? fatigue,
    bool? reserve,
    Iterable<String>? deck,
    Iterable<String>? hand,
    Iterable<String>? secrets,
    Iterable<String>? discard,
  }) => Commander(
    faction: faction,
    credits: credits ?? this.credits,
    capacity: capacity ?? this.capacity,
    fatigue: fatigue ?? this.fatigue,
    reserve: reserve ?? this.reserve,
    deck: deck ?? this.deck,
    hand: hand ?? this.hand,
    secrets: secrets ?? this.secrets,
    discard: discard ?? this.discard,
  );

  factory Commander.fromJson(Json j) => Commander(
    faction: j['faction'] as String,
    credits: j['credits'] as int,
    capacity: j['capacity'] as int,
    fatigue: j['fatigue'] as int,
    reserve: j['reserve'] as bool? ?? false,
    deck: strings(j['deck']),
    hand: strings(j['hand']),
    secrets: strings(j['secrets']),
    discard: strings(j['discard']),
  );

  Json toJson() => {
    'faction': faction,
    'credits': credits,
    'capacity': capacity,
    'fatigue': fatigue,
    'reserve': reserve,
    'deck': deck,
    'hand': hand,
    'secrets': secrets,
    'discard': discard,
  };
}

/// Only the engine, persistence and synchronization layer handle this snapshot.
/// UI and AI receive a PlayerView, never a MatchState.
final class MatchState {
  MatchState({
    required this.a,
    required this.b,
    required this.rng,
    required Iterable<Piece> pieces,
    this.phase = Phase.mulligan,
    this.turn = 0,
    this.active = Side.a,
    this.nextUid = 3,
    this.revision = 0,
    this.winner,
  }) : pieces = List.unmodifiable(pieces);

  final Commander a, b;
  final List<Piece> pieces;
  final Phase phase;
  final int turn, nextUid, revision, rng;
  final Side active;
  final Side? winner;
  String get hash => hashJson(toJson());
  Commander player(Side side) => side == Side.a ? a : b;
  Piece? piece(int uid) => pieces.where((u) => u.uid == uid).firstOrNull;
  Side? get front =>
      pieces.where((u) => u.lane == Lane.front).firstOrNull?.owner;

  MatchState copyWith({
    Commander? a,
    Commander? b,
    int? rng,
    Iterable<Piece>? pieces,
    Phase? phase,
    int? turn,
    Side? active,
    int? nextUid,
    int? revision,
    Side? winner,
  }) => MatchState(
    a: a ?? this.a,
    b: b ?? this.b,
    rng: rng ?? this.rng,
    pieces: pieces ?? this.pieces,
    phase: phase ?? this.phase,
    turn: turn ?? this.turn,
    active: active ?? this.active,
    nextUid: nextUid ?? this.nextUid,
    revision: revision ?? this.revision,
    winner: winner ?? this.winner,
  );

  factory MatchState.fromJson(Json j) => MatchState(
    a: Commander.fromJson(asJson(j['a'])),
    b: Commander.fromJson(asJson(j['b'])),
    rng: j['rng'] as int,
    pieces: readList(j['pieces'], Piece.fromJson),
    phase: Phase.values.byName(j['phase'] as String),
    turn: j['turn'] as int,
    active: Side.values.byName(j['active'] as String),
    nextUid: j['nextUid'] as int,
    revision: j['revision'] as int,
    winner: enumOrNull(Side.values, j['winner']),
  );

  Json toJson() => {
    'a': a.toJson(),
    'b': b.toJson(),
    'rng': rng,
    'pieces': pieces.map((u) => u.toJson()).toList(),
    'phase': phase.name,
    'turn': turn,
    'active': active.name,
    'nextUid': nextUid,
    'revision': revision,
    'winner': winner?.name,
  };
}
