import '../ai/opponent.dart';
import '../core/core.dart';
import '../pack/kpack.dart';
import 'match_controller.dart';
import 'store.dart';
import 'vault.dart';

part 'training.dart';

/// Sole live-game facade for widgets. A seat handoff exposes no snapshot until
/// the receiving player explicitly opens it. The bot also sees just one view.
final class PlaySession {
  PlaySession._(
    this._game,
    this.mode,
    this._bot,
    this._vault,
    this._covered, {
    this._human = Side.a,
    this.lesson,
  });
  final TrainingLesson? lesson;
  final Side _human;
  MatchController _game;
  KPack get pack => _game.pack;
  final _lessonSteps = <GameAction>[];
  bool get canUndoLesson => lesson != null && !_busy && _lessonSteps.isNotEmpty;
  Future<List<GameEvent>> undoLesson() async {
    if (!canUndoLesson) return const [];
    _busy = true;
    final previous = _game;
    final restored = MatchController.sandbox(lesson!._pack, lesson!._start);
    final events = <GameEvent>[];
    try {
      for (final step in _lessonSteps.take(_lessonSteps.length - 1)) {
        final result = await restored.dispatch(_human, step);
        if (!result.accepted) throw StateError('Invalid training replay');
        events.addAll(result.events);
      }
      _game = restored;
      _lessonSteps.removeLast();
      await previous.close();
      return events;
    } finally {
      if (!identical(restored, _game)) await restored.close();
      _busy = false;
    }
  }

  final MatchMode mode;
  final Opponent _bot;
  final BattleVault? _vault;
  bool _covered;
  bool _busy = false;
  bool _saveFailed = false;
  int _botActions = 0;
  final _failed = <String>{};

  factory PlaySession.start(KPack pack, Lineup setup, {BattleVault? vault}) =>
      PlaySession._(
        MatchController.start(pack, setup),
        setup.mode,
        Opponent(pack.rules, level: setup.difficulty),
        vault,
        false,
      );

  factory PlaySession.resume(KPack pack, MatchLog log, BattleVault vault) =>
      PlaySession._(
        MatchController.resume(pack, log),
        log.setup.mode,
        Opponent(
          pack.rulesForLog(log.rulesHash).rules,
          level: log.setup.difficulty,
        ),
        vault,
        log.setup.mode == MatchMode.hotseat,
      );

  factory PlaySession.online(KPack pack, MatchController game, Side seat) =>
      PlaySession._(
        game,
        MatchMode.online,
        Opponent(pack.rules),
        null,
        false,
        human: seat,
      );

  bool get online => mode == MatchMode.online;
  Stream<MatchUpdate> get changes => _game.changes;
  Side get seat => _human;

  factory PlaySession.sandbox(KPack pack, MatchState position) => PlaySession._(
    MatchController.sandbox(pack, position),
    MatchMode.sandbox,
    Opponent(pack.rules),
    null,
    false,
  );

  /// The human takes the acting seat even when viewing a replay from the
  /// other perspective. Nothing in the subsequent history is reused.
  factory PlaySession.rehearse(KPack pack, ReplayTimeline timeline, int frame) {
    final game = timeline.rehearse(pack, frame);
    return PlaySession._(
      game,
      MatchMode.rehearsal,
      Opponent(game.pack.rules),
      null,
      false,
      human: game.active,
    );
  }

  Side get active => _game.active;
  bool get covered => _covered;
  bool get saveFailed => _saveFailed;
  bool get finished =>
      _game.phase == Phase.finished || (lesson != null && active != _human);
  bool get solved =>
      lesson != null && active == _human && _game.winner == _human;
  bool get botTurn =>
      !finished && !online && mode != MatchMode.hotseat && active != _human;
  bool get canInput =>
      !_covered &&
      !_busy &&
      !botTurn &&
      !finished &&
      (!online || active == _human);

  /// Verified events at the time of resume. New actions come via MatchUpdate.
  List<GameEvent> get restoredEvents =>
      _covered ? const [] : _game.restoredEvents;
  PlayerView? get view =>
      _covered ? null : _game.view(mode == MatchMode.hotseat ? active : _human);

  void uncover() {
    _covered = false;
  }

  Future<void> checkpoint() async {
    try {
      if (solved) await lesson!._record(_game.revision);
      await _vault?.save(_game);
      _saveFailed = false;
    } catch (_) {
      // A full browser storage quota must not make a completed move unplayable.
      _saveFailed = true;
    }
  }

  Future<MatchUpdate> submit(GameAction action) async {
    if (!canInput && !(online && !_busy && !finished && action is Resign)) {
      throw StateError('Seat locked');
    }
    return _send(action);
  }

  Future<MatchUpdate> stepBot() async {
    if (!botTurn || _busy) throw StateError('Bot inactive');
    final seat = _game.view(active);
    bool available(GameAction a) =>
        a is! Resign && !_failed.contains(canonicalJson(a.toJson()));
    final canEnd = seat.legal.whereType<EndTurn>().any(available);
    // 自定义连锁可能让合法动作在执行时熔断。换招仍无解时先尝试结束回合。
    // 若连结束回合也无法结算，使用标准认输操作，让日志仍可重放。
    final GameAction action;
    if (_botActions >= 96 || _failed.length >= 8) {
      action = canEnd ? const EndTurn() : const Resign();
    } else if (!seat.legal.any(available)) {
      action = const Resign();
    } else {
      action = _bot.choose(seat, exclude: _failed);
    }
    _botActions++;
    final result = await _send(action);
    if (result.accepted) {
      _failed.clear();
    } else {
      _failed.add(canonicalJson(action.toJson()));
    }
    return result;
  }

  Future<MatchUpdate> _send(GameAction action) async {
    _busy = true;
    try {
      final seat = online ? _human : active;
      final update = await _game.dispatch(seat, action);
      if (!update.accepted) return update;
      if (lesson != null) _lessonSteps.add(action);
      if (seat != active) {
        _covered = mode == MatchMode.hotseat && !finished;
        _botActions = 0;
        _failed.clear();
      }
      await checkpoint();
      return update;
    } finally {
      _busy = false;
    }
  }

  ReplayTimeline review() => _game.review();

  Future<PlaySession> rematch(KPack pack, int seed) async {
    if (!finished || mode.temporary || online) throw StateError('No rematch');
    final previous = _game.log.setup;
    final next = PlaySession.start(
      pack,
      Lineup(
        a: previous.a,
        b: previous.b,
        seed: seed,
        mode: mode,
        difficulty: previous.difficulty,
        first: previous.first,
      ),
      vault: _vault,
    );
    await next.checkpoint();
    return next;
  }

  Future<void> close() => _game.close();
}
