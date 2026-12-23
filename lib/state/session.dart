import '../ai/opponent.dart';
import '../core/core.dart';
import '../pack/kpack.dart';
import 'match_controller.dart';
import 'vault.dart';

/// Sole live-game facade for widgets. A seat handoff exposes no snapshot until
/// the receiving player explicitly opens it. The bot also sees just one view.
final class PlaySession {
  PlaySession._(this._game, this.mode, this._bot, this._vault, this._covered);
  final MatchController _game;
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
        Opponent(pack.rules, level: log.setup.difficulty),
        vault,
        log.setup.mode == MatchMode.hotseat,
      );

  factory PlaySession.sandbox(KPack pack, MatchState position) => PlaySession._(
    MatchController.sandbox(pack, position),
    MatchMode.sandbox,
    Opponent(pack.rules),
    null,
    false,
  );

  Side get active => _game.active;
  bool get covered => _covered;
  bool get saveFailed => _saveFailed;
  bool get finished => _game.phase == Phase.finished;
  bool get botTurn =>
      !finished && mode != MatchMode.hotseat && active == Side.b;
  bool get canInput => !_covered && !_busy && !botTurn && !finished;
  PlayerView? get view =>
      _covered ? null : _game.view(mode == MatchMode.hotseat ? active : Side.a);

  void uncover() {
    _covered = false;
  }

  Future<void> checkpoint() async {
    try {
      await _vault?.save(_game);
      _saveFailed = false;
    } catch (_) {
      // A full browser storage quota must not make a completed move unplayable.
      _saveFailed = true;
    }
  }

  Future<MatchUpdate> submit(GameAction action) async {
    if (!canInput) throw StateError('Seat locked');
    return _send(action);
  }

  Future<MatchUpdate> stepBot() async {
    if (!botTurn || _busy) throw StateError('Bot inactive');
    final action = _botActions >= 96
        ? const EndTurn()
        : _bot.choose(_game.view(active), exclude: _failed);
    _botActions++;
    final result = await _send(action);
    if (!result.accepted) _failed.add(canonicalJson(action.toJson()));
    return result;
  }

  Future<MatchUpdate> _send(GameAction action) async {
    _busy = true;
    try {
      final seat = active;
      final update = await _game.dispatch(seat, action);
      if (!update.accepted) return update;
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

  Future<void> close() => _game.close();
}
