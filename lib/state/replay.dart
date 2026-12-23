part of 'match_controller.dart';

/// Contains private information. Only persistence and a finished replay use it.
final class MatchLog {
  MatchLog({
    required this.setup,
    required this.rulesHash,
    required Iterable<ActionEnvelope> actions,
    required this.finalHash,
  }) : actions = List.unmodifiable(actions);
  final Lineup setup;
  final String rulesHash, finalHash;
  final List<ActionEnvelope> actions;

  Json toJson() => {
    'protocol': protocolVersion,
    'setup': setup.toJson(),
    'rulesHash': rulesHash,
    'actions': actions.map((a) => a.toJson()).toList(),
    'finalHash': finalHash,
  };
  factory MatchLog.fromJson(Json j) {
    if (j['protocol'] != protocolVersion ||
        (j['actions'] as List<Object?>).length > 4096) {
      throw const FormatException('Incompatible log');
    }
    return MatchLog(
      setup: Lineup.fromJson(asJson(j['setup'])),
      rulesHash: j['rulesHash'] as String,
      finalHash: j['finalHash'] as String,
      actions: readList(j['actions'], ActionEnvelope.fromJson),
    );
  }
  String get code => compressCode('LSR1', toJson());

  /// A manual JSON paste must obey the same limits as a compressed replay.
  factory MatchLog.decode(String input) {
    const limit = 1536 * 1024;
    if (input.length > limit * 2) {
      throw const FormatException('Replay size limit');
    }
    final code = input.trim();
    try {
      final json = code.startsWith('{')
          ? asJson(readJson(utf8.encode(code), limit: limit))
          : expandCode('LSR1', code, limit: limit);
      return MatchLog.fromJson(json);
    } on FormatException {
      rethrow;
    } catch (_) {
      throw const FormatException('Invalid replay');
    }
  }
}

/// Check every prefix before exposing even a single frame. Scrubbing uses
/// immutable snapshots so playback never generates a new random choice.
final class ReplayTimeline {
  ReplayTimeline._(this._engine, this._states, this._events, this._rulesHash);
  final String _rulesHash;
  final GameEngine _engine;
  final List<MatchState> _states;
  final List<List<GameEvent>> _events;
  int get length => _states.length;
  Side? get winner => _states.last.winner;
  int get turns => _states.last.turn;
  late final BattleReport report = BattleReport._from(this);
  PlayerView view(int frame, Side side) => _engine.view(_states[frame], side);
  List<GameEvent> events(int frame) => _events[frame];

  /// Only a verified and finished match may be forked. The immutable state
  /// contains the exact hands and RNG position. Keep it out of the UI, and
  /// give the rehearsal its own transport with no link back to the vault.
  MatchController rehearse(KPack pack, int frame) {
    if (winner == null || frame < 0 || frame >= length - 1) {
      throw StateError(
        'Only non-terminal frames of completed matches can be played',
      );
    }
    if (pack.rulesHash != _rulesHash) {
      throw const FormatException('Wrong rehearsal rules');
    }
    return MatchController.sandbox(pack, _states[frame]);
  }

  factory ReplayTimeline.verify(KPack pack, MatchLog log) {
    if (log.rulesHash != pack.rulesHash) {
      throw const FormatException('Wrong replay rules');
    }
    final engine = GameEngine(pack.rules);
    var state = log.setup._initial(engine);
    final states = [state];
    final events = <List<GameEvent>>[const []];
    for (final envelope in log.actions) {
      final error = _envelopeError(envelope, log.setup.matchId, state);
      if (error != null) {
        throw FormatException('Replay ${envelope.sequence}: $error');
      }
      final result = engine.apply(state, envelope.playerId, envelope.action);
      if (!result.accepted) {
        throw FormatException('Illegal action ${envelope.sequence}');
      }
      state = result.state;
      states.add(state);
      events.add(result.events);
    }
    if (state.hash != log.finalHash) {
      throw const FormatException('Replay final hash mismatch');
    }
    return ReplayTimeline._(engine, states, events, log.rulesHash);
  }
}
