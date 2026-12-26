import 'dart:async';
import 'dart:collection';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/core.dart';
import '../../pack/kpack.dart';
import '../../state/animation_director.dart';
import '../../state/desk.dart';
import '../../state/match_controller.dart';
import '../../state/session.dart';
import '../cards/battle_card.dart';
import '../cards/card_back.dart';
import '../cards/inspect.dart';
import '../manual.dart';
import '../settings.dart';
import '../style.dart';
import '../words.dart';
import 'aim_fallback.dart' if (dart.library.js_interop) 'aim_web.dart';
import 'audio.dart';
import 'board.dart';
import 'dock.dart';
import 'hand.dart';
import 'handoff.dart';
import 'intel.dart';
import 'report.dart';
import 'selection.dart';
import 'status.dart';

class BattleScreen extends ConsumerStatefulWidget {
  const BattleScreen({
    super.key,
    required this.session,
    required this.pack,
    this.openReplay,
    this.onNewDeck,
    this.tutorial = false,
    this.rematch,
    this.connected = true,
    this.connectionBanner,
    this.localHost = false,
    this.friendLan = false,
  });
  final Widget? rematch, connectionBanner;
  final bool tutorial;
  final VoidCallback? onNewDeck;
  final bool connected, localHost, friendLan;
  final void Function(ReplayTimeline, int)? openReplay;
  final PlaySession session;
  final KPack pack;

  @override
  ConsumerState<BattleScreen> createState() => _BattleScreenState();
}

class _BattleScreenState extends ConsumerState<BattleScreen>
    with TickerProviderStateMixin {
  late final AnimationDirector _director;
  late final BattleInput _input;
  late final TableAudio _sound;
  // 延迟到首个可见视角，避免热座交接时显示记录。部署事件会补齐已离场单位的名称。
  final _journal = BattleJournal();
  late final _logs = _describe(_shown!, null, game.restoredEvents);
  List<String> _describe(
    PlayerView before,
    PlayerView? after,
    List<GameEvent> events,
  ) => _journal.append(
    context,
    widget.pack,
    before,
    after,
    events,
    (seat) => _who(before, seat),
  );
  final _opening = GlobalKey<OpeningHandState>();
  late final _guard = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 500),
    animationBehavior: AnimationBehavior.preserve,
  );
  void _present(PlayerView before, PlayerView after) {
    if (before.active != before.side &&
        after.active == after.side &&
        before.phase != Phase.mulligan &&
        !game.finished) {
      _guard.forward(from: 0);
    }
    if (_input.hasFocus) {
      _input.refresh(before, after);
    }
    setState(() => _shown = after);
  }

  final _focus = ValueNotifier<({String id, int? uid})?>(null);
  PlayerView? _shown;
  bool _busy = false, _paused = false, _skip = false;
  bool _sending = false;
  StreamSubscription<MatchUpdate>? _updates;
  final _frames = Queue<(MatchUpdate, PlayerView)>();
  PlaySession get game => widget.session;
  bool get _sandbox => game.mode == MatchMode.sandbox;
  bool get _training => game.lesson != null;
  String get _lesson => 'training.${game.lesson!.id}';
  bool get _rehearsal => game.mode == MatchMode.rehearsal;
  late final int _startedAt;
  String get _returnLabel => switch (game.mode) {
    MatchMode.training => 'training.back',
    MatchMode.rehearsal => 'history.back',
    MatchMode.sandbox => 'battle.restore',
    MatchMode.online => 'room.back',
    _ => 'exit',
  };
  String get _nextLabel => switch (game.mode) {
    MatchMode.training when game.solved && game.lesson!.hasNext =>
      'training.next',
    MatchMode.training => 'training.again',
    MatchMode.rehearsal => 'history.retry',
    _ => 'playAgain',
  };

  @override
  void initState() {
    super.initState();
    _shown = game.view;
    _startedAt = _shown?.revision ?? 0;
    _director = AnimationDirector(this);
    _input = BattleInput(
      _command,
      (id, unit) {
        final v = _shown;
        final rules = widget.pack.rules;
        inspectCard(
          context,
          widget.pack,
          id,
          piece: unit,
          shielded: v?.homeImmune ?? false,
          morale: unit == null && v != null && v.hand.contains(id)
              ? v.moraleCost(rules[id])
              : null,
          mountain: unit == null && v != null && id != Piece.hiddenId
              ? mountainBonus(rules, v.pieces, v.side, rules[id])
              : 0,
        );
      },
      guide: browserAim,
      docked: true,
      onMiss: () {
        if (!mounted) return;
        final why = _input.hint.value;
        _miss.value = why.isEmpty ? context.tr('ui.cancel') : why;
        _dismiss?.cancel();
        _dismiss = Timer(
          const Duration(milliseconds: 2500),
          () => _miss.value = '',
        );
      },
    );
    _input.guideLabel = browserLabel;
    if (widget.tutorial) _input.addListener(_trackLesson);
    final options = ref.read(deskProvider);
    _sound = TableAudio(widget.pack)
      ..volume = options.volume
      ..enable(options.sound);
    if (game.online) _updates = game.changes.listen(_enqueue);
    if (game.botTurn) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _run();
      });
    }
  }

  @override
  void dispose() {
    unawaited(_updates?.cancel());
    _frames.clear();
    _dismiss?.cancel();
    _miss.dispose();
    _guard.dispose();
    _director.dispose();
    _input.dispose();
    _focus.dispose();
    unawaited(_sound.close());
    if (!game.online) unawaited(game.close());
    super.dispose();
  }

  final _miss = ValueNotifier<String>('');
  Timer? _dismiss;
  late int _coach = widget.tutorial ? 0 : 3;
  Widget _guide(bool short, double height) => Positioned(
    left: short ? null : 8,
    right: 8,
    width: short ? 192 : null,
    bottom: short ? 102 : (_coach == 0 ? height + 68 : height + 6),
    child: ListenableBuilder(
      listenable: _input,
      builder: (_, child) =>
          IgnorePointer(ignoring: _input.dragging, child: child),
      child: Material(
        color: Tone.high,
        borderRadius: corners,
        child: Padding(
          padding: const EdgeInsets.only(left: 8),
          child: Row(
            children: [
              Icon(
                _coach == 2 ? Icons.arrow_upward : Icons.arrow_downward,
                size: 18,
                color: Tone.gold,
              ),
              Expanded(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 86),
                  child: SingleChildScrollView(
                    child: Text(
                      context.tr('ui.coach$_coach'),
                      style: const TextStyle(fontSize: 14),
                    ),
                  ),
                ),
              ),
              if (_coach == 0)
                TextButton(
                  key: const ValueKey('coach-next'),
                  onPressed: () => setState(() => _coach = 1),
                  child: Text(context.tr('ui.understand')),
                ),
              IconButton(
                key: const ValueKey('coach-skip'),
                tooltip: context.tr('skip'),
                onPressed: () => setState(() => _coach = 3),
                icon: const Icon(Icons.close),
              ),
            ],
          ),
        ),
      ),
    ),
  );
  void _trackLesson() {
    if (_coach < 2 &&
        _input.dragging &&
        _input.selection?.hand == 0 &&
        mounted) {
      setState(() => _coach = 2);
    }
  }

  void _command(GameAction action) {
    final surrender = game.online && action is Resign && !game.finished;
    if (_sending ||
        _paused ||
        !widget.connected ||
        !surrender && (_busy || !game.canInput)) {
      return;
    }
    _coach = 3;
    _input.clear();
    _focus.value = null;
    unawaited(game.online ? _sendOnline(action) : _run(action));
  }

  Future<void> _sendOnline(GameAction action) async {
    setState(() => _sending = true);
    try {
      final result = await game.submit(action);
      if (mounted && !result.accepted && widget.connected) {
        notice(context, context.tr('room.error'));
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  // Local and remote commits enter the same presentation queue. A second
  // command may reach the network while the first animation is still playing.
  void _enqueue(MatchUpdate update) {
    if (!mounted || !update.accepted) return;
    final after = game.view!;
    if (after.revision <= _shown!.revision ||
        _frames.isNotEmpty && after.revision <= _frames.last.$2.revision) {
      return;
    }
    _frames.add((update, after));
    if (!_busy) unawaited(_animateOnline());
  }

  Future<void> _animateOnline() async {
    setState(() => _busy = true);
    _skip = false;
    try {
      while (_frames.isNotEmpty) {
        if (!mounted) return;
        final (update, after) = _frames.removeFirst();
        final before = _shown!;
        _input.refresh(before, after);
        _focus.value = null;
        _logs.addAll(_describe(before, after, update.events));
        await _director.play(
          update.events,
          after,
          from: before,
          rules: widget.pack.rules,
          instant:
              _skip ||
              _paused ||
              _frames.length > 2 ||
              ref.read(deskProvider).fast,
          quick: ref.read(deskProvider).display.speed == Motion.quick,
          reduce: MediaQuery.disableAnimationsOf(context),
          onEffect: _skip || _paused || _frames.length > 2 ? null : _sound.play,
        );
        if (mounted) _present(before, after);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _run([GameAction? action]) async {
    if (_busy || _paused || game.covered) return;
    // On narrow screens the log may not have been opened before a handoff.
    final logs = _logs;
    setState(() => _busy = true);
    _skip = false;
    try {
      while (mounted &&
          !_paused &&
          !game.finished &&
          (action != null || game.botTurn)) {
        final before = _shown!;
        final fast = ref.read(deskProvider).fast || _skip;
        if (action == null && !fast) {
          await Future<void>.delayed(const Duration(milliseconds: 270));
          if (!mounted || _paused) break;
        }
        final result = await (action == null
            ? game.stepBot()
            : game.submit(action));
        action = null;
        if (!mounted) return;
        if (!result.accepted) {
          notice(
            context,
            context.tr(
              result.error!.startsWith('budget')
                  ? 'battle.budget'
                  : 'battle.error',
            ),
          );
          if (!game.botTurn) break;
          continue;
        }
        final after = game.view;
        logs.addAll(_describe(before, after, result.events));
        if (game.saveFailed) {
          notice(
            context,
            context.tr(_training ? 'training.error' : 'battle.savingFailed'),
          );
        }
        if (after == null) {
          // 热座直接替换整棵牌桌，交接确认前不绘制任何一方手牌。
          setState(() => _shown = null);
          break;
        }
        await _director.play(
          result.events,
          after,
          from: before,
          rules: widget.pack.rules,
          instant: fast || _skip,
          quick: ref.read(deskProvider).display.speed == Motion.quick,
          reduce: MediaQuery.disableAnimationsOf(context),
          onEffect: _skip || _paused ? null : _sound.play,
        );
        if (!mounted) return;
        _present(before, after);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _skipQueue() {
    _skip = true;
    _sound.hush();
    _director.skip();
  }

  void _takeSeat() {
    game.uncover();
    setState(() => _shown = game.view);
  }

  Future<void> _pause() async {
    if (_paused) return;
    _paused = true;
    _skipQueue();
    _input.clear();
    final reduce = MediaQuery.disableAnimationsOf(context);
    final result = await showGeneralDialog<String>(
      context: context,
      barrierDismissible: true,
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
      transitionDuration: Duration(
        milliseconds: reduce
            ? 0
            : ref.read(deskProvider).display.speed == Motion.quick
            ? 80
            : 160,
      ),
      transitionBuilder: (_, a, _, child) => SlideTransition(
        position: Tween(begin: const Offset(1, 0), end: Offset.zero).animate(a),
        child: child,
      ),
      pageBuilder: (ctx, _, _) => Align(
        alignment: Alignment.centerRight,
        child: SizedBox(
          width: 360,
          height: double.infinity,
          child: Material(
            color: Tone.panel,
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: ListView(
                        padding: EdgeInsets.zero,
                        children: [
                          DefaultTextStyle(
                            style: heading(20),
                            child: Text(
                              ctx.tr(switch (game.mode) {
                                MatchMode.training => '$_lesson.title',
                                MatchMode.rehearsal => 'history.training',
                                MatchMode.online => 'room.onlineMenu',
                                _ => 'paused',
                              }),
                            ),
                          ),
                          const SizedBox(height: 8),
                          TextButton.icon(
                            onPressed: () => push<void>(
                              ctx,
                              const FieldManual(inBattle: true),
                            ),
                            icon: const Icon(Icons.menu_book),
                            label: Text(ctx.tr('manual')),
                          ),
                          TextButton.icon(
                            onPressed: () => push<void>(
                              ctx,
                              const GameSettings(inBattle: true),
                            ),
                            icon: const Icon(Icons.settings_outlined),
                            label: Text(ctx.tr('settings')),
                          ),
                          const Divider(),
                          if (game.online) ...[
                            Text(
                              ctx.tr('room.menuHint'),
                              style: const TextStyle(color: Tone.secondary),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              ctx.tr(
                                widget.localHost
                                    ? 'room.closedMenu'
                                    : widget.friendLan
                                    ? 'room.disconnectLan'
                                    : 'room.disconnect',
                              ),
                              style: const TextStyle(color: Tone.secondary),
                            ),
                          ],
                          if (_rehearsal)
                            TextButton.icon(
                              key: const ValueKey('rehearsal-retry'),
                              onPressed: () => Navigator.pop(ctx, 'retry'),
                              icon: const Icon(Icons.replay_rounded),
                              label: Text(ctx.tr('history.retry')),
                            ),
                          OutlinedButton(
                            onPressed: () => Navigator.pop(ctx, 'leave'),
                            child: Text(
                              ctx.tr(
                                game.online
                                    ? widget.localHost
                                          ? 'room.closeHost'
                                          : 'room.saveExit'
                                    : game.mode.temporary
                                    ? _returnLabel
                                    : game.saveFailed
                                    ? 'leave.noSave'
                                    : 'leave',
                              ),
                            ),
                          ),
                          if (!game.mode.temporary &&
                              widget.connected &&
                              !_sending &&
                              (game.canInput || game.online && !game.finished))
                            TextButton(
                              onPressed: () => Navigator.pop(ctx, 'resign'),
                              child: Text(
                                ctx.tr('withdraw'),
                                style: const TextStyle(color: Tone.red),
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    FilledButton(
                      key: const ValueKey('battle-continue'),
                      onPressed: () => Navigator.pop(ctx),
                      child: Text(ctx.tr('continue')),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
    if (!mounted) return;
    if (result == 'leave' || result == 'retry') {
      if (widget.localHost &&
          !await ask(
            context,
            context.tr('room.closeHost'),
            context.tr('room.closeBody'),
          )) {
        _paused = false;
        return;
      }
      if (!mounted) return;
      Navigator.pop(context, result == 'retry' ? true : null);
      return;
    }
    if (result == 'resign' &&
        await ask(
          context,
          context.tr('withdraw.title'),
          context.tr('withdraw.body'),
        )) {
      if (!mounted) return;
      _paused = false;
      _command(const Resign());
      return;
    }
    _paused = false;
    if (mounted && game.botTurn && !_busy) unawaited(_run());
  }

  Future<void> _showHint() => showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(ctx.tr('$_lesson.title')),
      content: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(ctx.tr('training.goal'), style: heading(16, color: Tone.gold)),
            const SizedBox(height: 12),
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: Text(ctx.tr('ui.approach')),
              children: [
                Text(
                  ctx.tr('$_lesson.hint'),
                  style: const TextStyle(height: 1.6),
                ),
              ],
            ),
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: Text(ctx.tr('ui.walkthrough')),
              children: [
                Text(
                  ctx.tr('ui.steps.${game.lesson!.id}'),
                  style: const TextStyle(height: 1.6),
                ),
              ],
            ),
          ],
        ),
      ),
      actions: [
        FilledButton(
          onPressed: () => Navigator.pop(ctx),
          child: Text(ctx.tr('training.close')),
        ),
      ],
    ),
  );

  Widget _lessonTitle(bool narrow, bool locked) => Tooltip(
    message: context.tr('training.hint'),
    child: TextButton(
      key: const ValueKey('training-hint'),
      onPressed: locked ? null : _showHint,
      style: TextButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 3),
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.lightbulb_outline_rounded,
              size: 19,
              color: Tone.gold,
            ),
            const SizedBox(width: 5),
            Text(
              context.tr('$_lesson.title'),
              style: heading(15, color: Tone.gold),
            ),
            if (!narrow) ...[
              const SizedBox(width: 9),
              Text(
                context.tr('training.hint'),
                style: const TextStyle(color: Tone.secondary, fontSize: 12),
              ),
            ],
          ],
        ),
      ),
    ),
  );

  Future<void> _showLog() {
    return showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.tr('battle.transcript')),
        content: SizedBox(
          width: 410,
          height: 390,
          child: _logs.isEmpty ? LogList(logs: _logs) : _journal.panel(context),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(ctx.tr('close')),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final v = _shown;
    final desk = ref.watch(deskProvider);
    _sound.volume = desk.volume;
    _sound.enable(desk.sound);
    return ListenableBuilder(
      listenable: _input,
      builder: (_, child) => PopScope<bool>(
        canPop: !_input.hasFocus && (game.finished || _sandbox || v == null),
        onPopInvokedWithResult: (popped, _) {
          if (!popped) {
            if (_input.hasFocus) {
              _input.back();
            } else {
              _pause();
            }
          }
        },
        child: child!,
      ),
      child: Scaffold(
        body: v == null
            ? Handoff(
                seat: context.tr('player.${game.active.name}'),
                title: context.tr(
                  'handoff.title',
                  context.tr('player.${game.active.name}'),
                ),
                explanation: context.tr('handoff.explain'),
                confirm: context.tr('handoff.ready'),
                onReady: _takeSeat,
              )
            : MapSurface(
                child: SafeArea(
                  child:
                      v.phase == Phase.finished ||
                          (_training && v.active != v.side)
                      ? _result(v)
                      : _table(v),
                ),
              ),
      ),
    );
  }

  String _who(PlayerView v, Side seat) =>
      game.mode == MatchMode.hotseat || _sandbox
      ? context.tr('player.${seat.name}')
      : context.tr(
          seat == v.side
              ? 'ui.you'
              : game.online
              ? 'ui.friend'
              : 'ui.other',
        );

  void _end(PlayerView v) {
    if (!_training && !_guard.isAnimating && v.legal.any((a) => a is EndTurn)) {
      _command(const EndTurn());
    }
  }

  KeyEventResult _key(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent ||
        _paused ||
        ModalRoute.of(context)?.isCurrent != true ||
        FocusManager.instance.primaryFocus?.context
                ?.findAncestorWidgetOfExactType<EditableText>() !=
            null) {
      return KeyEventResult.ignored;
    }
    final v = _shown!;
    final k = event.logicalKey;
    final n = k.keyId - LogicalKeyboardKey.digit1.keyId;
    final enter =
        k == LogicalKeyboardKey.enter || k == LogicalKeyboardKey.numpadEnter;
    if (k == LogicalKeyboardKey.escape) {
      if (_input.hasFocus) {
        _input.back();
      } else if (_sandbox) {
        Navigator.pop(context);
      } else {
        _pause();
      }
    } else if (k == LogicalKeyboardKey.space && _busy) {
      _skipQueue();
    } else if (k == LogicalKeyboardKey.keyL) {
      _showLog();
    } else if (k == LogicalKeyboardKey.keyI) {
      showDialog<void>(
        context: context,
        builder: (_) => IntelSheet(pack: widget.pack, view: v),
      );
    } else if (k == LogicalKeyboardKey.slash ||
        k == LogicalKeyboardKey.question) {
      showDialog<void>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(c.tr('ui.keys')),
          content: SingleChildScrollView(child: Text(c.tr('ui.keyHelp'))),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c),
              child: Text(c.tr('close')),
            ),
          ],
        ),
      );
    } else if (_input.locked || _input.dragging) {
      return KeyEventResult.ignored;
    } else if (v.phase == Phase.mulligan) {
      if (enter) {
        _opening.currentState?.confirm();
      } else if (n >= 0 && n < v.hand.length) {
        _opening.currentState?.toggle(n);
      } else {
        return KeyEventResult.ignored;
      }
    } else if (n >= 0 && n < 9 && n < v.hand.length) {
      _input.keys(v, Selection.hand(n));
    } else if (k == LogicalKeyboardKey.arrowLeft ||
        k == LogicalKeyboardKey.arrowUp) {
      _input.cycle(v, -1);
    } else if (k == LogicalKeyboardKey.arrowRight ||
        k == LogicalKeyboardKey.arrowDown) {
      _input.cycle(v, 1);
    } else if (enter && _input.reading != null) {
      _input.confirmKey(v);
    } else if (k == LogicalKeyboardKey.keyE) {
      _end(v);
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  Widget _table(PlayerView v) => LayoutBuilder(
    builder: (context, c) {
      final size = ScreenSize.of(c.biggest);
      final short = size == ScreenSize.short && c.maxWidth >= 560;
      final narrow = size == ScreenSize.narrow;
      final rail = size == ScreenSize.wide || short;
      final locked =
          _busy ||
          _sending ||
          game.botTurn ||
          !widget.connected ||
          game.online && v.active != v.side;
      _input.locked = locked;
      final height = short
          ? c.maxHeight * .22
          : narrow
          ? (c.maxHeight * .25).clamp(180.0, 224.0)
          : math.min(200.0, c.maxHeight * .23);
      final opening = v.phase == Phase.mulligan;
      final label = opening
          ? context.tr('phase.mulligan')
          : [
              if (_rehearsal && !narrow) context.tr('history.training'),
              if (v.active == v.side &&
                  !_sandbox &&
                  game.mode != MatchMode.hotseat)
                context.tr('ui.yourTurn')
              else
                context.tr('acting', _who(v, v.active)),
              context.tr('turn', v.turn),
            ].join(' · ');
      final prev = _journal.summary(v.turn);
      final summary = prev.isEmpty ? '' : '${context.tr('ui.last')} · $prev';
      final board = BattleBoard(
        pack: widget.pack,
        view: v,
        input: _input,
        director: _director,
        interactive: !locked,
        onFocus: rail
            ? (p) =>
                  _focus.value = p == null ? null : (id: p.cardId, uid: p.uid)
            : null,
      );
      final hand = SizedBox(
        height: height,
        child: ListenableBuilder(
          listenable: _input,
          builder: (context, _) {
            if (!rail && _input.reading != null) {
              return _dock(v, _input.reading!, false, true);
            }
            return _training && v.hand.isEmpty
                ? _emptyBrief(v)
                : HandFan(
                    pack: widget.pack,
                    view: v,
                    input: _input,
                    interactive: !locked,
                    onFocus: rail
                        ? (id) => _focus.value = id == null
                              ? null
                              : (id: id, uid: null)
                        : null,
                  );
          },
        ),
      );
      return Focus(
        autofocus: true,
        onKeyEvent: _key,
        child: Stack(
          key: _input.overlay,
          fit: StackFit.expand,
          children: [
            Column(
              children: [
                Container(
                  height: 48,
                  padding: const EdgeInsets.only(left: 8),
                  color: Tone.panel,
                  child: Row(
                    children: [
                      Expanded(
                        flex: 6,
                        child: FieldStats(
                          view: v,
                          pack: widget.pack,
                          short: narrow || short,
                          caption: _who(v, v.side.other),
                        ),
                      ),
                      Expanded(
                        flex: 5,
                        child: _training
                            ? _lessonTitle(narrow, locked)
                            : Semantics(
                                liveRegion: true,
                                label: '$label $summary',
                                excludeSemantics: true,
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    label,
                                    style: heading(
                                      15,
                                      color: v.active == v.side
                                          ? Tone.gold
                                          : Tone.paper,
                                    ),
                                  ),
                                ),
                              ),
                      ),
                      if (_busy)
                        TextButton(
                          key: const ValueKey('skip'),
                          onPressed: _skipQueue,
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                            minimumSize: const Size(48, 44),
                          ),
                          child: FittedBox(child: Text(context.tr('skip'))),
                        ),
                      IconButton(
                        key: const ValueKey('battle-log'),
                        tooltip: context.tr('battle.log'),
                        icon: const Icon(Icons.receipt_long_outlined),
                        onPressed: _showLog,
                      ),
                      IconButton(
                        key: const ValueKey('battle-menu'),
                        tooltip: context.tr(
                          _sandbox ? 'battle.restore' : 'battle.menu',
                        ),
                        icon: Icon(
                          _sandbox
                              ? Icons.arrow_back_rounded
                              : Icons.menu_rounded,
                        ),
                        onPressed: _sandbox
                            ? () => Navigator.pop(context)
                            : _pause,
                      ),
                    ],
                  ),
                ),
                if (!widget.connected)
                  widget.connectionBanner ??
                      Material(
                        color: Tone.high,
                        child: Text(context.tr('ui.disconnected')),
                      ),
                if (!rail && summary.isNotEmpty && !opening)
                  InkWell(
                    onTap: _showLog,
                    child: Container(
                      height: 26,
                      width: double.infinity,
                      color: Tone.high,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          summary,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 13),
                        ),
                      ),
                    ),
                  ),
                if (opening)
                  Expanded(
                    child: OpeningHand(
                      key: _opening,
                      view: v,
                      pack: widget.pack,
                      submit: _command,
                      busy: locked,
                    ),
                  )
                else ...[
                  Expanded(
                    child: Row(
                      children: [
                        Expanded(
                          child: short
                              ? Column(
                                  children: [
                                    Expanded(child: board),
                                    hand,
                                  ],
                                )
                              : board,
                        ),
                        if (rail)
                          SizedBox(
                            width: short ? 208 : 280,
                            child: ColoredBox(
                              color: Tone.panel,
                              child: Column(
                                children: [
                                  Expanded(child: _rail(v, short, summary)),
                                  if (short) _toolbar(v, locked, narrow, short),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (!short) ...[
                    _toolbar(v, locked, narrow, short),
                    const SizedBox(height: 12),
                    hand,
                  ],
                ],
              ],
            ),
            if (_coach < 3) _guide(short, height),
            Positioned(
              bottom: short ? 100 : height + 66,
              right: 8,
              left: short ? null : 8,
              width: short ? 192 : null,
              child: IgnorePointer(
                child: ValueListenableBuilder(
                  valueListenable: _miss,
                  builder: (_, message, _) => message.isEmpty
                      ? const SizedBox.shrink()
                      : Center(
                          child: Material(
                            color: Tone.high,
                            borderRadius: corners,
                            child: Padding(
                              padding: const EdgeInsets.all(6),
                              child: Text(
                                message,
                                style: const TextStyle(
                                  color: Tone.gold,
                                  fontSize: 14,
                                ),
                              ),
                            ),
                          ),
                        ),
                ),
              ),
            ),

            if (_training && v.hand.isNotEmpty && actionCount(v) == 0)
              Positioned(
                left: 12,
                right: short ? 220 : 12,
                bottom: height,
                child: IgnorePointer(
                  child: Center(
                    child: ColoredBox(
                      color: Tone.panel,
                      child: Text(
                        context.tr('training.stuck'),
                        style: const TextStyle(color: Tone.gold, fontSize: 13),
                      ),
                    ),
                  ),
                ),
              ),
            IgnorePointer(
              child: RepaintBoundary(
                child: CustomPaint(painter: AimPainter(_input.sight)),
              ),
            ),
            ListenableBuilder(
              listenable: _director,
              builder: (_, _) {
                final e = _director.event;
                if (e == null || e.side != v.side.other) {
                  return const SizedBox.shrink();
                }
                final secret = e.type == EventType.secretSet;
                if (!secret &&
                    ((e.type != EventType.order &&
                            e.type != EventType.reveal) ||
                        e.cardId == null)) {
                  return const SizedBox.shrink();
                }
                return Align(
                  alignment: const Alignment(0, -.35),
                  child: GestureDetector(
                    onTap: _director.next,
                    child: SizedBox(
                      height: math.min(330, c.maxHeight * .57),
                      child: AspectRatio(
                        aspectRatio: BattleCardWidget.ratio,
                        child: secret
                            ? const CardBack()
                            : BattleCardWidget(
                                pack: widget.pack,
                                card: widget.pack.rules[e.cardId!],
                                tilt: false,
                              ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ],
        ),
      );
    },
  );

  Widget _rail(PlayerView v, bool short, String summary) =>
      ValueListenableBuilder(
        valueListenable: _focus,
        builder: (_, hover, _) => ListenableBuilder(
          listenable: _input,
          builder: (_, _) {
            final i = hover == null ? -1 : v.hand.indexOf(hover.id);
            final source =
                _input.reading ??
                _input.selection ??
                (hover?.uid != null
                    ? Selection.unit(hover!.uid!)
                    : i >= 0
                    ? Selection.hand(i)
                    : null);
            if (source != null) {
              return _dock(v, source, true, _input.reading != null);
            }
            return Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (summary.isNotEmpty)
                    InkWell(
                      onTap: _showLog,
                      child: Text(
                        summary,
                        maxLines: short ? 1 : 3,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Tone.gold, fontSize: 14),
                      ),
                    ),
                  const Divider(),
                  Expanded(child: LogList(logs: _logs)),
                ],
              ),
            );
          },
        ),
      );

  Widget _dock(PlayerView v, Selection item, bool wide, bool pinned) =>
      FocusDock(
        pack: widget.pack,
        view: v,
        input: _input,
        source: item,
        wide: wide,
        pinned: pinned,
      );

  Future<void> _undo() async {
    if (!game.canUndoLesson || _busy) return;
    setState(() => _busy = true);
    _input.clear();
    _focus.value = null;
    try {
      final events = await game.undoLesson();
      if (!mounted) return;
      final v = game.view!;
      _journal.clear();
      _logs
        ..clear()
        ..addAll(_describe(v, null, events));
      _shown = v;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _toolbar(PlayerView v, bool locked, bool narrow, bool short) =>
      ListenableBuilder(
        listenable: _input,
        builder: (_, _) {
          final choice = _input.selection;
          final optional =
              choice?.slot != null && choice?.unselectedTarget(v) != null;
          final count = actionCount(v);
          final cp = v.legal.any((a) => a is CallReserve);
          final resources = Row(
            children: [
              Expanded(
                child: FieldStats(
                  view: v,
                  pack: widget.pack,
                  caption: _who(v, v.side),
                  mine: true,
                  short: short || narrow,
                  onDisarm: locked ? null : (i) => _command(Disarm(i)),
                ),
              ),
              if (v.me.reserve && !locked)
                Tooltip(
                  message: context.tr(
                    cp ? 'battle.reserve' : 'battle.reserveFull',
                  ),
                  child: TextButton(
                    key: const ValueKey('reserve'),
                    onPressed: cp ? () => _command(const CallReserve()) : null,
                    style: TextButton.styleFrom(
                      minimumSize: const Size(42, 40),
                      padding: EdgeInsets.zero,
                    ),
                    child: Text(
                      narrow || short ? '+1' : context.tr('battle.supply'),
                    ),
                  ),
                ),
              if (_training)
                IconButton(
                  tooltip: context.tr('ui.backStep'),
                  key: const ValueKey('training-undo'),
                  icon: const Icon(Icons.undo),
                  onPressed: !locked && game.canUndoLesson ? _undo : null,
                ),
            ],
          );
          final control = choice?.slot != null
              ? FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (optional)
                        OutlinedButton(
                          key: const ValueKey('confirm-solo'),
                          onPressed: () => _input.confirmSolo(v),
                          child: Text(context.tr('battle.solo')),
                        )
                      else
                        Text(context.tr('battle.aim')),
                      IconButton(
                        tooltip: context.tr('battle.clear'),
                        onPressed: _input.clear,
                        icon: const Icon(Icons.close),
                      ),
                    ],
                  ),
                )
              : _endButton(v, locked, count);
          return ColoredBox(
            color: Tone.panel,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              child: short
                  ? Column(
                      children: [
                        SizedBox(height: 38, child: resources),
                        SizedBox(
                          height: 48,
                          width: double.infinity,
                          child: control,
                        ),
                      ],
                    )
                  : SizedBox(
                      height: 48,
                      child: Row(
                        children: [
                          Expanded(child: resources),
                          const SizedBox(width: 4),
                          SizedBox(
                            width: narrow ? 114 : 166,
                            height: 48,
                            child: control,
                          ),
                        ],
                      ),
                    ),
            ),
          );
        },
      );

  Widget _endButton(PlayerView v, bool locked, int count) {
    if (locked) {
      return Center(
        key: ValueKey(game.online ? 'friend-wait' : 'waiting'),
        child: FittedBox(
          child: Text(
            _sending
                ? context.tr('room.sending')
                : v.active == v.side
                ? context.tr('battle.wait')
                : context.tr('ui.awayTurn', _who(v, v.active)),
          ),
        ),
      );
    }
    if (_training) {
      return OutlinedButton(
        key: const ValueKey('training-reset'),
        onPressed: () => Navigator.pop(context, true),
        child: FittedBox(child: Text(context.tr('training.again'))),
      );
    }
    final none = count == 0;
    final label = FittedBox(
      fit: BoxFit.scaleDown,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            context.tr('endTurn'),
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
          ),
          ExcludeSemantics(
            child: Text(
              context.tr(none ? 'ui.noMore' : 'ui.available', count),
              style: const TextStyle(fontSize: 12),
            ),
          ),
        ],
      ),
    );
    const key = ValueKey('end-turn');
    final valid = v.legal.any((a) => a is EndTurn);
    return AnimatedBuilder(
      animation: _guard,
      builder: (_, _) {
        final submit = valid && !_guard.isAnimating ? () => _end(v) : null;
        return none
            ? FilledButton(
                key: key,
                style: FilledButton.styleFrom(padding: EdgeInsets.zero),
                onPressed: submit,
                child: label,
              )
            : OutlinedButton(
                key: key,
                style: OutlinedButton.styleFrom(padding: EdgeInsets.zero),
                onPressed: submit,
                child: label,
              );
      },
    );
  }

  Widget _emptyBrief(PlayerView v) {
    final stuck = actionCount(v) == 0;
    return Center(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              context.tr(stuck ? 'training.stuck' : 'training.goal'),
              style: heading(16, color: Tone.paper),
            ),
            const SizedBox(height: 5),
            Text(
              context.tr('$_lesson.topic'),
              style: const TextStyle(color: Tone.secondary),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _report() async {
    final replay = game.review();
    final frame = await showBattleReport(
      context,
      widget.pack,
      replay,
      replay.length - 1,
    );
    if (mounted && frame != null) widget.openReplay?.call(replay, frame);
  }

  Widget _result(PlayerView v) {
    final won = v.winner == (_rehearsal || game.online ? v.side : Side.a);
    final label = _training
        ? context.tr(game.solved ? 'training.clear' : 'training.failed')
        : game.mode == MatchMode.hotseat
        ? context.tr('battle.winner', context.tr('player.${v.winner!.name}'))
        : context.tr(won ? 'battle.victory' : 'battle.defeat');
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CommandMark(size: 64, color: won ? Tone.gold : Tone.red),
            const SizedBox(height: 16),
            Text(
              label,
              key: const ValueKey('final-result'),
              style: heading(40),
            ),
            const SizedBox(height: 8),
            Text(
              _training
                  ? '${context.tr('$_lesson.title')} · ${context.tr('training.moves', v.revision)}'
                  : _rehearsal
                  ? context.tr(
                      'history.branchResult',
                      v.turn,
                      v.revision - _startedAt,
                    )
                  : context.tr('battle.final', v.turn, v.revision),
              style: const TextStyle(color: Tone.secondary),
            ),
            const SizedBox(height: 12),
            if (!game.mode.temporary)
              finalDefense(
                game.review().report,
                _who(v, Side.a),
                _who(v, Side.b),
              ),
            if (_training && game.lesson!.best != null)
              Text(context.tr('training.best', game.lesson!.best)),
            const SizedBox(height: 16),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 12,
              runSpacing: 10,
              children: [
                OutlinedButton(
                  onPressed: _showLog,
                  child: Text(context.tr('battle.log')),
                ),
                if (widget.openReplay != null && !game.mode.temporary)
                  OutlinedButton.icon(
                    key: const ValueKey('result-report'),
                    onPressed: _report,
                    icon: const Icon(Icons.show_chart_rounded),
                    label: Text(context.tr('report.title')),
                  ),
                OutlinedButton(
                  key: const ValueKey('return-home'),
                  onPressed: () => Navigator.pop(context, false),
                  child: Text(context.tr(_returnLabel)),
                ),
                if (widget.onNewDeck != null)
                  OutlinedButton(
                    onPressed: widget.onNewDeck,
                    child: Text(context.tr('ui.chooseDeck')),
                  ),
                if (widget.rematch != null)
                  widget.rematch!
                else if (!_sandbox && !game.online)
                  FilledButton(
                    onPressed: () => Navigator.pop(context, true),
                    child: Text(context.tr(_nextLabel)),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
