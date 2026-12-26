part of 'session.dart';

/// A hand-authored starting position kept behind the same projection and
/// transport as a live game. The board and hidden zones never leave this file.
final class TrainingLesson {
  TrainingLesson._(
    this._pack,
    this._store,
    this._start,
    this.id,
    this.cover,
    this.hasNext,
  );
  final KPack _pack;
  final LocalStore _store;
  final MatchState _start;
  final String id, cover;
  final bool hasNext;
  int? _best;
  int? get best => _best;
  int get credits => _start.a.credits;
  late final String _key = 'training.v1.$id.${_pack.rulesHash}.${_start.hash}';

  /// Only called with the built-in pack. Workshop edits must not silently
  /// change a puzzle, its hints or its record.
  static Future<List<TrainingLesson>> load(KPack base, LocalStore store) async {
    final data = readJson(base.files['assets/training.json']!) as List;
    final seen = <String>{};
    final out = <TrainingLesson>[];
    for (final (i, entry) in data.indexed) {
      final map = asJson(entry);
      final id = map['id'] as String;
      final cover = map['cover'] as String;
      if (id.isEmpty || !seen.add(id) || !base.rules.cards.containsKey(cover)) {
        throw FormatException('Invalid training lesson: $id');
      }
      final lesson = TrainingLesson._(
        base,
        store,
        _position(base.rules, map),
        id,
        cover,
        i + 1 < data.length,
      );
      try {
        var saved = await store.get(lesson._key);
        for (final prior in base.historicPacks) {
          if (saved != null) break;
          if (!prior.rules.cards.containsKey(cover)) continue;
          final old = _position(prior.rules, map);
          saved = await store.get(
            'training.v1.$id.${prior.rulesHash}.${old.hash}',
          );
        }
        final value = int.tryParse(saved ?? '');
        if (value != null && value > 0) lesson._best = value;
      } catch (_) {
        // Read-only or unavailable storage should still permit practice.
      }
      out.add(lesson);
    }
    return List.unmodifiable(out);
  }

  PlaySession start() => PlaySession._(
    MatchController.sandbox(_pack, _start),
    MatchMode.training,
    Opponent(_pack.rules),
    null,
    false,
    lesson: this,
  );

  Future<void> _record(int steps) async {
    if (_best != null && _best! <= steps) return;
    await _store.put(_key, steps.toString());
    _best = steps;
  }

  static MatchState _position(RuleBook rules, Json data) {
    final me = rules.primary(data['faction'] as String);
    final enemy = rules.primary(data['enemy'] as String);
    final credits = data['credits'] as int;
    final defense = data['defense'] as int;
    final home = rules[me.hq];
    final homeDefense = data['homeDefense'] as int? ?? home.health;
    final hq = rules[enemy.hq];
    List<String> cards(String key) => strings(data[key] ?? const <String>[]);
    final hand = cards('hand');
    final enemyHand = cards('enemyHand');
    final deck = cards('deck');
    final otherDeck = cards('enemyDeck');
    final secrets = cards('secrets');
    if (me == enemy ||
        credits < 1 ||
        credits > creditLimit ||
        defense < 1 ||
        defense > hq.health ||
        homeDefense < 1 ||
        homeDefense > home.health ||
        hand.length > handLimit ||
        enemyHand.length + secrets.length > handLimit ||
        secrets.length > secretLimit ||
        secrets.any((id) => rules[id].kind != CardKind.counter) ||
        [
          ...hand,
          ...enemyHand,
          ...deck,
          ...otherDeck,
        ].any((id) => rules[id].kind == CardKind.headquarters)) {
      throw const FormatException('Invalid training position');
    }
    final pieces = [
      Piece.deploy(
        1,
        Side.a,
        home,
        2,
        fresh: false,
      ).copyWith(health: homeDefense),
      Piece.deploy(2, Side.b, hq, 2, fresh: false).copyWith(health: defense),
    ];
    for (final value in data['pieces'] as List) {
      final unit = asJson(value);
      final card = rules[unit['card'] as String];
      final side = card.faction == me.id ? Side.a : Side.b;
      final slot = unit['slot'] as int;
      final front = unit['front'] == true;
      final lane = front ? Lane.front : Lane.support;
      if (!card.kind.isUnit ||
          (side == Side.b && card.faction != enemy.id) ||
          slot < 0 ||
          slot >= laneSize ||
          pieces.any(
            (p) =>
                p.lane == lane &&
                (front
                    ? p.owner != side || p.slot == slot
                    : p.owner == side && p.slot == slot),
          )) {
        throw const FormatException('Invalid training slot');
      }
      pieces.add(
        Piece.deploy(
          pieces.length + 1,
          side,
          card,
          slot,
          fresh: false,
        ).copyWith(lane: lane),
      );
    }
    final position = MatchState(
      phase: Phase.battle,
      turn: credits * 2 - 1,
      nextUid: pieces.length + 1,
      rng: 0x46f135,
      a: Commander(
        faction: me.id,
        credits: credits,
        capacity: credits,
        hand: hand,
        deck: deck,
      ),
      b: Commander(
        faction: enemy.id,
        capacity: credits - 1,
        deck: otherDeck,
        hand: enemyHand,
        secrets: secrets,
      ),
      pieces: pieces,
    );
    return position.copyWith(
      a: position.a.copyWith(
        formation: position.startingFormation(rules, Side.a),
      ),
    );
  }
}
