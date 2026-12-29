import 'dart:async';
import 'dart:convert';

import '../ai/opponent.dart';
import '../core/core.dart';
import '../deck/deck.dart';
import '../network/envelope.dart';
import '../network/transport.dart';
import '../pack/kpack.dart';
import '../pack/share_code.dart';

part 'replay.dart';
part 'report.dart';

enum MatchMode {
  practice,
  hotseat,
  sandbox,
  rehearsal,
  training,
  online;

  bool get temporary =>
      this == sandbox || this == rehearsal || this == training;
}

final class Lineup {
  Lineup({
    required this.a,
    required this.b,
    required this.seed,
    this.mode = MatchMode.practice,
    this.first = Side.a,
    this.difficulty = Difficulty.officer,
  });

  final Deck a, b;
  final int seed;
  final Side first;
  final MatchMode mode;
  final Difficulty difficulty;

  factory Lineup.fromJson(Json j) => Lineup(
    a: Deck.fromJson(asJson(j['a'])),
    b: Deck.fromJson(asJson(j['b'])),
    seed: j['seed'] as int,
    mode: MatchMode.values.byName(j['mode'] as String),
    first: Side.values.byName(j['first'] as String? ?? Side.a.name),
    difficulty: Difficulty.values.byName(j['difficulty'] as String),
  );
  Json toJson() => {
    'a': a.toJson(),
    'b': b.toJson(),
    'seed': seed,
    'mode': mode.name,
    if (first != Side.a) 'first': first.name,
    'difficulty': difficulty.name,
  };

  late final String matchId = hashJson(toJson()).substring(0, 24);

  MatchState _initial(GameEngine engine, {bool archived = false}) {
    for (final deck in [a, b]) {
      if (archived) {
        // Only the pre-1.3 lineup may retain an elite from another nation.
        final issues = deck.inspect(engine.rules)..remove(DeckIssue.allyElite);
        if (issues.isNotEmpty) throw const FormatException('Invalid old deck');
      } else {
        deck.validate(engine.rules);
      }
    }
    if (seed < 0 || seed > XorShift32.mask || mode.temporary) {
      throw const FormatException('Invalid setup');
    }
    return engine.start(a.loadout, b.loadout, seed: seed, first: first);
  }
}

/// Presentation receives public events and a revision, never a Transition.
final class MatchUpdate {
  MatchUpdate(this.revision, Iterable<GameEvent> events, {this.queued = false})
    : events = List.unmodifiable(events);
  final int revision;
  // A confirmed opening selection may be waiting for the first echo.
  // Queuing a choice never increments revision or emits a match event.
  final bool queued;
  final List<GameEvent> events;
  String? get error =>
      events.where((e) => e.type == EventType.error).firstOrNull?.code;
  bool get accepted => error == null;
}

String? _envelopeError(
  ActionEnvelope e,
  String matchId,
  MatchState state, {
  required bool online,
}) {
  if (e.matchId != matchId) return 'match';
  if (e.sequence != state.revision + 1) return 'sequence';
  if (e.playerId != state.active && !(online && e.action is Resign)) {
    return 'actor';
  }
  if (e.beforeHash != state.hash) return 'hash';
  return null;
}

final class MatchController {
  MatchController._(
    this._pack,
    this._lineup,
    this._state,
    this._wire,
    List<ActionEnvelope> history, {
    this.restoredEvents = const [],
    this.legacy,
    this._oldLineupHash,
    this._cappedThrough,
    this._pk36Through = 0,
  }) : _engine = GameEngine(_pack.rules),
       _history = history {
    _remember(restoredEvents);
    _subscription = _wire.incoming.listen(
      _receive,
      onDone: () {
        _ended = true;
        _abort('closed');
      },
      onError: (Object _) => _abort('transport'),
    );
  }

  factory MatchController.start(
    KPack pack,
    Lineup lineup, {
    MatchTransport? transport,
  }) => MatchController._(
    pack,
    lineup,
    lineup._initial(GameEngine(pack.rules)),
    transport ?? LocalLoopbackTransport(),
    [],
  );

  factory MatchController.resume(
    KPack pack,
    MatchLog log, {
    MatchTransport? transport,
  }) {
    final replay = ReplayTimeline.verify(pack, log);
    return MatchController._(
      pack.rulesForLog(log.rulesHash),
      log.setup,
      replay._playable(replay.length - 1),
      transport ?? LocalLoopbackTransport(),
      log.actions.toList(),
      legacy: log.prefix,
      pk36Through: log.pk36Through,
      cappedThrough: log.rulesRevision == 3 || log.rulesRevision == 4
          ? log.cappedCount
          : log.cappedThrough,
      oldLineupHash: log.rulesRevision == 3 ? log.rulesHash : null,
      // 复用已经完整校验过的回放，只保留公共事件，不把双方局面带进界面。
      restoredEvents: List.unmodifiable(replay._events.expand((step) => step)),
    );
  }

  /// The workshop builds a temporary position in the state layer. It still
  /// dispatches every move through precisely the same wire and validators.
  factory MatchController.sandbox(KPack pack, MatchState startingPosition) =>
      MatchController._(
        pack,
        null,
        startingPosition,
        LocalLoopbackTransport(),
        [],
      );

  final ({String hash, int count})? legacy;
  final KPack _pack;
  KPack get pack => _pack;
  final String? _oldLineupHash;
  final int? _cappedThrough;
  final int _pk36Through;
  final Lineup? _lineup;
  final GameEngine _engine;
  final MatchTransport _wire;
  final List<ActionEnvelope> _history;
  final _recentCards = <String>[];
  List<String> get recentCards => List.unmodifiable(_recentCards);

  // Small, cosmetic summary of published cards, isolated from replay hashes.
  void _remember(Iterable<GameEvent> events) {
    for (final e in events) {
      if (e.cardId == null || _pack.rules.resolve(e.cardId!) == null) {
        continue;
      }
      if (e.type == EventType.order ||
          e.type == EventType.deploy ||
          e.type == EventType.reveal ||
          e.type == EventType.unmask) {
        _recentCards.add(e.cardId!);
        if (_recentCards.length > 5) _recentCards.removeAt(0);
      }
    }
  }

  final List<GameEvent> restoredEvents;
  final _changes = StreamController<MatchUpdate>.broadcast();
  late final StreamSubscription<ActionEnvelope> _subscription;
  MatchState _state;
  ({String payload, Completer<MatchUpdate> result})? _waiting;
  bool _closed = false, _ended = false;

  String get matchId => _lineup?.matchId ?? 'sandbox';
  Stream<MatchUpdate> get changes => _changes.stream;
  Phase get phase => _state.phase;
  Side get active => _state.active;
  Side? get winner => _state.winner;
  int get revision => _state.revision;
  String get stateHash => _state.hash;
  PlayerView view(Side seat, {bool? simultaneousOpening}) => _engine.view(
    _state,
    seat,
    simultaneousOpening: simultaneousOpening ?? _online,
  );
  MatchHello get hello => MatchHello(
    matchId: matchId,
    rulesHash: _pack.networkRulesHash,
    cosmeticHash: _pack.cosmeticHash,
    stateHash: stateHash,
  );

  ReplayTimeline review() {
    if (winner == null || _lineup == null) {
      throw StateError('No finished replay');
    }
    return ReplayTimeline.verify(_pack, log);
  }

  MatchLog get log {
    final lineup = _lineup;
    if (lineup == null) throw StateError('Sandbox has no persistent history');
    return MatchLog(
      setup: lineup,
      rulesHash: _oldLineupHash ?? _pack.rulesHash,
      rulesRevision: _oldLineupHash == null ? battleRulesRevision : 3,
      actions: _history,
      legacy: legacy,
      cappedThrough: _cappedThrough,
      pk36Through: _pk36Through,
      finalHash: stateHash,
    );
  }

  MatchUpdate _reject(String code) =>
      MatchUpdate(revision, [GameEvent(EventType.error, code: code)]);

  Future<MatchUpdate> dispatch(Side player, GameAction action) async {
    if (_closed || _ended) return _reject('closed');
    if (_waiting != null) return _reject('busy');
    final envelope = ActionEnvelope(
      matchId: matchId,
      sequence: revision + 1,
      playerId: player,
      beforeHash: stateHash,
      action: action,
    );
    final result = Completer<MatchUpdate>();
    _waiting = (payload: canonicalJson(envelope.toJson()), result: result);
    // 只有有序回送才能确认操作。适配器的写入即使迟迟未返回，
    // 关闭对局或断开连接也必须立即解除等待。
    unawaited(_send(envelope, result));
    try {
      return await result.future;
    } finally {
      if (_waiting?.result == result) _waiting = null;
    }
  }

  Future<void> _send(
    ActionEnvelope envelope,
    Completer<MatchUpdate> result,
  ) async {
    try {
      await _wire.send(envelope);
    } catch (_) {
      // A late write error must never fail the next pending action.
      if (!result.isCompleted) result.complete(_reject('transport'));
    }
  }

  void _abort(String code) {
    final pending = _waiting?.result;
    if (pending != null && !pending.isCompleted) {
      pending.complete(_reject(code));
    }
  }

  bool get _online => _lineup?.mode == MatchMode.online;

  /// Validate without publishing events, advancing the RNG or changing history.
  /// Both peers do this before the room can release an ordered echo.
  ({String hash, Side active, Side? winner})? preview(ActionEnvelope envelope) {
    if (_closed ||
        _ended ||
        _envelopeError(envelope, matchId, _state, online: _online) != null) {
      return null;
    }
    final result = _resolve(envelope);
    if (!result.accepted) return null;
    final next = result.state;
    return (hash: next.hash, active: next.active, winner: next.winner);
  }

  Transition _resolve(ActionEnvelope envelope) => _engine.apply(
    _state,
    envelope.playerId,
    envelope.action,
    allowOffTurnResign: _online,
  );

  void _receive(ActionEnvelope envelope) {
    if (_closed) return;
    final error = _envelopeError(envelope, matchId, _state, online: _online);
    final MatchUpdate update;
    if (error != null) {
      update = _reject(error);
    } else {
      final result = _resolve(envelope);
      if (result.accepted) {
        _state = result.state;
        _history.add(envelope);
        _remember(result.events);
      }
      update = MatchUpdate(revision, result.events);
    }
    _changes.add(update);
    final waiting = _waiting;
    if (waiting == null || waiting.result.isCompleted) return;
    if (waiting.payload == canonicalJson(envelope.toJson())) {
      waiting.result.complete(update);
    } else if (update.accepted) {
      // A remote authoritative command consumed the pending local sequence.
      _abort('superseded');
    }
  }

  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    _abort('closed');
    await _subscription.cancel();
    await _wire.close();
    await _changes.close();
  }
}
