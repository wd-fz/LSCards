part of 'match_controller.dart';

/// Contains private information. Only persistence and a finished replay use it.
final class MatchLog {
  MatchLog({
    required this.setup,
    required this.rulesHash,
    required Iterable<ActionEnvelope> actions,
    required this.finalHash,
    this.rulesRevision = battleRulesRevision,
    this.legacy,
    this.cappedThrough,
    this.pk36Through = 0,
  }) : actions = List.unmodifiable(actions);
  final int rulesRevision;
  final ({String hash, int count})? legacy;
  // 1.9 之前的存档按当时的槽数限制核验。续局后只对已记录的前缀生效。
  final int? cappedThrough;
  // Only the recorded actions of a pre-1.13.1 game use the old PK36 copy
  // minimum. New actions after resuming always use the corrected death rule.
  final int pk36Through;
  int get cappedCount =>
      cappedThrough ??
      (rulesRevision == 3 || rulesRevision == 4 ? actions.length : 0);
  final Lineup setup;
  final String rulesHash, finalHash;
  final List<ActionEnvelope> actions;

  // v2 全局回放在续局时转成只读前缀，后续操作一律按当前规则校验。
  ({String hash, int count})? get prefix =>
      rulesRevision == 2 ? (hash: rulesHash, count: actions.length) : legacy;

  Json toJson() => {
    'protocol': protocolVersion,
    'rulesRevision': rulesRevision,
    'cappedThrough': ?cappedThrough,
    if (rulesRevision == 5) 'pk36Through': pk36Through,
    if (legacy != null)
      'legacy': {'hash': legacy!.hash, 'count': legacy!.count},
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
    final edition = j['rulesRevision'] ?? 2;
    final prior = j['legacy'] == null ? null : asJson(j['legacy']);
    final capped = j['cappedThrough'];
    final count = (j['actions'] as List).length;
    final pk36 = j['pk36Through'] ?? (edition == 5 ? count : 0);
    if (!const {2, 3, 4, battleRulesRevision}.contains(edition) ||
        pk36 is! int ||
        pk36 < 0 ||
        pk36 > count ||
        edition != 5 && pk36 != 0 ||
        capped != null && (capped is! int || edition == 2 || edition == 4) ||
        prior != null &&
            (edition == 2 ||
                prior['hash'] is! String ||
                prior['count'] is! int)) {
      throw const FormatException('Unsupported battle rules');
    }
    return MatchLog(
      rulesRevision: edition as int,
      cappedThrough: capped as int?,
      pk36Through: pk36,
      legacy: prior == null
          ? null
          : (hash: prior['hash'] as String, count: prior['count'] as int),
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
  ReplayTimeline._(
    this._engine,
    this._states,
    this._events,
    this._rulesHash,
    this._counterEdition,
    this._previous,
    this._firstCurrentFrame,
    this._firstOverflowFrame,
  );
  final String _rulesHash;
  final KPack? _counterEdition;
  final GameEngine _engine;
  final KPack? _previous;
  final int _firstCurrentFrame, _firstOverflowFrame;
  late final _cappedEngine = GameEngine.replayV4(_engine.rules);
  late final _oldEngine = GameEngine.replayV2(_previous!.rules);

  bool historical(int frame) => frame < _firstCurrentFrame;
  KPack? historicalPack(int frame) =>
      historical(frame) ? _previous : _counterEdition;
  MatchState _playable(int frame) =>
      historical(frame) ? _engine.resumeV2(_states[frame]) : _states[frame];

  final List<MatchState> _states;
  final List<List<GameEvent>> _events;
  int get length => _states.length;
  Side? get winner => _states.last.winner;
  int get turns => _states.last.turn;
  late final BattleReport report = BattleReport._from(this);
  PlayerView view(int frame, Side side) {
    final engine = historical(frame)
        ? _oldEngine
        : frame < _firstOverflowFrame
        ? _cappedEngine
        : _engine;
    return engine.view(_states[frame], side);
  }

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
    return MatchController.sandbox(_counterEdition ?? pack, _playable(frame));
  }

  factory ReplayTimeline.verify(KPack pack, MatchLog log) {
    final oldOnly = log.rulesRevision == 2;
    final cappedCount = log.cappedCount;
    final preAlly = log.rulesRevision == 3;
    // 1.4 在 1.3.1 基础上只增加卡牌。旧开局必须先按当时的牌表校验，
    // 后续动作仍逐步核对局面摘要。任意改动过的模组不能借此绕过校验。
    final effective = pack.rulesForLog(log.rulesHash);
    final recorded = log.rulesHash == effective.rulesHash
        ? effective
        : preAlly
        ? pack.beforeAllyRule
        : pack.beforeSignals;
    final prefix = log.prefix;
    final count = prefix?.count ?? 0;
    if ((!oldOnly &&
            ((log.rulesRevision != battleRulesRevision &&
                    log.rulesRevision != 4 &&
                    !preAlly) ||
                log.rulesHash != recorded?.rulesHash)) ||
        log.pk36Through < 0 ||
        log.pk36Through > log.actions.length ||
        log.rulesRevision != 5 && log.pk36Through != 0 ||
        cappedCount < 0 ||
        cappedCount > log.actions.length ||
        log.cappedThrough != null &&
            (oldOnly || log.rulesRevision == 4 || cappedCount < count) ||
        count < 0 ||
        count > log.actions.length ||
        oldOnly && log.legacy != null) {
      throw const FormatException('Wrong replay rules');
    }
    final engine = GameEngine(effective.rules);
    final capped = GameEngine.replayV4(effective.rules);
    KPack? previous;
    GameEngine? original;
    if (prefix != null) {
      previous = prefix.hash == pack.rulesHash
          ? pack
          : pack.historicPacks
                .where((p) => p.rulesHash == prefix.hash)
                .firstOrNull;
      if (previous == null || previous.rulesHash != prefix.hash) {
        throw const FormatException('Unknown legacy rules');
      }
      original = GameEngine.replayV2(previous.rules);
    }
    var state = log.setup._initial(
      original ??
          (preAlly
              ? GameEngine.replayV3(recorded!.rules)
              : GameEngine(recorded!.rules)),
      archived: original != null || preAlly,
    );
    if (!oldOnly && count == 0 && previous != null) {
      state = engine.resumeV2(state);
    }
    final states = [state];
    final events = <List<GameEvent>>[const []];
    for (final envelope in log.actions) {
      final online = log.setup.mode == MatchMode.online;
      final error = _envelopeError(
        envelope,
        log.setup.matchId,
        state,
        online: online,
      );
      if (error != null) {
        throw FormatException('Replay ${envelope.sequence}: $error');
      }
      final resolving = state.revision < count
          ? original!
          : state.revision < cappedCount
          ? capped
          : engine;
      final result = resolving.apply(
        state,
        envelope.playerId,
        envelope.action,
        allowOffTurnResign: online,
        replayOldPk36: state.revision < log.pk36Through,
      );
      if (!result.accepted) {
        throw FormatException('Illegal action ${envelope.sequence}');
      }
      state = result.state;
      if (!oldOnly && state.revision == count) {
        // 在唯一的切换边界归一化旧状态。下一条操作仍须验证 beforeHash。
        state = engine.resumeV2(state);
      }
      states.add(state);
      events.add(result.events);
    }
    if (state.hash != log.finalHash) {
      throw const FormatException('Replay final hash mismatch');
    }
    return ReplayTimeline._(
      engine,
      states,
      events,
      pack.rulesHash,
      identical(effective, pack) ? null : effective,
      previous,
      oldOnly ? states.length : count,
      log.cappedThrough == null && (preAlly || log.rulesRevision == 4)
          ? states.length
          : cappedCount,
    );
  }
}
