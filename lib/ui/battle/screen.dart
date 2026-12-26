import 'dart:async';
import 'dart:collection';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/core.dart';
import '../../pack/kpack.dart';
import '../../state/animation_director.dart';
import '../../state/desk.dart';
import '../../state/match_controller.dart';
import '../../state/session.dart';
import '../cards/inspect.dart';
import '../settings.dart';
import '../style.dart';
import '../words.dart';
import 'aim_fallback.dart' if (dart.library.js_interop) 'aim_web.dart';
import 'audio.dart';
import 'board.dart';
import 'hand.dart';
import 'handoff.dart';
import 'report.dart';
import 'selection.dart';
import 'status.dart';

class BattleScreen extends ConsumerStatefulWidget {
  const BattleScreen({
    super.key,
    required this.session,
    required this.pack,
    this.openReplay,
    this.rematch,
    this.connected = true,
    this.localHost = false,
    this.friendLan = false,
  });
  final Widget? rematch;
  final bool connected, localHost, friendLan;
  final void Function(ReplayTimeline, int)? openReplay;
  final PlaySession session;
  final KPack pack;

  @override
  ConsumerState<BattleScreen> createState() => _BattleScreenState();
}

class _BattleScreenState extends ConsumerState<BattleScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationDirector _director;
  late final BattleInput _input;
  late final TableAudio _sound;
  // 延迟到首个可见视角，避免热座交接时显示记录。部署事件会补齐已离场单位的名称。
  late final _logs = describeEvents(
    context,
    widget.pack,
    _shown!,
    null,
    game.restoredEvents,
  );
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
    _input = BattleInput(_command, (id, unit) {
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
    }, guide: browserAim);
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
    _director.dispose();
    _input.dispose();
    _focus.dispose();
    unawaited(_sound.close());
    if (!game.online) unawaited(game.close());
    super.dispose();
  }

  void _command(GameAction action) {
    final surrender = game.online && action is Resign && !game.finished;
    if (_sending ||
        _paused ||
        !widget.connected ||
        !surrender && (_busy || !game.canInput)) {
      return;
    }
    _input.stop();
    _input.choose(null);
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
        _input.stop();
        _input.choose(null);
        _focus.value = null;
        _logs.addAll(
          describeEvents(context, widget.pack, before, after, update.events),
        );
        await _director.play(
          update.events,
          after,
          from: before,
          rules: widget.pack.rules,
          instant:
              _skip ||
              _paused ||
              _frames.length > 2 ||
              MediaQuery.disableAnimationsOf(context) ||
              ref.read(deskProvider).fast,
          onEffect: _skip || _paused || _frames.length > 2 ? null : _sound.play,
        );
        if (mounted) setState(() => _shown = after);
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
        logs.addAll(
          describeEvents(context, widget.pack, before, after, result.events),
        );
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
          instant: fast || _skip || MediaQuery.disableAnimationsOf(context),
          onEffect: _skip || _paused ? null : _sound.play,
        );
        if (!mounted) return;
        setState(() => _shown = after);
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
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          ctx.tr(switch (game.mode) {
            MatchMode.training => '$_lesson.title',
            MatchMode.rehearsal => 'history.training',
            MatchMode.online => 'room.onlineMenu',
            _ => 'paused',
          }),
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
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
              PlayOptions(
                onSound: _sound.enable,
                onVolume: (v) => _sound.volume = v,
              ),
              const Divider(),
              if (_rehearsal)
                TextButton.icon(
                  key: const ValueKey('rehearsal-retry'),
                  onPressed: () => Navigator.pop(ctx, 'retry'),
                  icon: const Icon(Icons.replay_rounded),
                  label: Text(ctx.tr('history.retry')),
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
              const SizedBox(height: 12),
              FilledButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text(ctx.tr('continue')),
              ),
            ],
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
            Text(ctx.tr('$_lesson.hint'), style: const TextStyle(height: 1.6)),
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

  Future<void> _showLog() => showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(ctx.tr('battle.transcript')),
      content: SizedBox(
        width: 410,
        height: 390,
        child: LogList(logs: List.of(_logs)),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: Text(ctx.tr('close')),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final v = _shown;
    return PopScope<bool>(
      canPop: game.finished || _sandbox || v == null,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) _pause();
      },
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

  Widget _table(PlayerView v) => LayoutBuilder(
    builder: (context, c) {
      final short = c.maxHeight < 520;
      final narrow = c.maxWidth < 720;
      final rail = c.maxWidth >= 1080 && c.maxHeight >= 605;
      final blockGestures =
          _busy || _sending || game.botTurn || game.online && !widget.connected;
      // A waiting player can inspect cards. The inactive seat has no legal
      // drag sources and the command controls remain locked.
      final locked = blockGestures || game.online && v.active != v.side;
      final handHeight = short
          ? c.maxHeight * .234
          : math.min(c.maxHeight * .215, 199.0);
      final top = short
          ? 36.0
          : narrow
          ? 46.0
          : 54.0;
      return Stack(
        key: _input.overlay,
        fit: StackFit.expand,
        children: [
          Column(
            children: [
              Container(
                height: top,
                padding: EdgeInsets.only(left: narrow ? 8 : 16, right: 4),
                color: const Color(0xc9091819),
                child: Row(
                  children: [
                    Expanded(
                      flex: narrow ? 6 : 8,
                      child: FieldStats(
                        view: v,
                        pack: widget.pack,
                        short: narrow || short,
                        showPiles: !locked,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      flex: 4,
                      child: _training
                          ? _lessonTitle(narrow, locked)
                          : TurnBanner(
                              view: v,
                              short: narrow,
                              bot: game.botTurn,
                              online: game.online,
                            ),
                    ),
                    if (!narrow) const Spacer(flex: 2),
                    if (_rehearsal && !narrow)
                      Padding(
                        padding: const EdgeInsets.only(right: 10),
                        child: Text(
                          context.tr('history.training'),
                          style: heading(14, color: Tone.mint),
                        ),
                      ),
                    IconButton(
                      key: const ValueKey('battle-log'),
                      tooltip: context.tr('battle.log'),
                      icon: const Icon(Icons.receipt_long_outlined),
                      iconSize: 20,
                      padding: EdgeInsets.zero,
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
                      padding: EdgeInsets.zero,
                      onPressed: _sandbox
                          ? () => Navigator.pop(context)
                          : _pause,
                    ),
                  ],
                ),
              ),
              if (v.phase == Phase.mulligan)
                Expanded(
                  child: OpeningHand(
                    key: game.online ? ValueKey(v.revision) : ValueKey(v.side),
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
                        child: AbsorbPointer(
                          absorbing: blockGestures,
                          child: BattleBoard(
                            pack: widget.pack,
                            view: v,
                            input: _input,
                            director: _director,
                            interactive: !blockGestures,
                            onFocus: rail
                                ? (p) => _focus.value = p == null
                                      ? null
                                      : (id: p.cardId, uid: p.uid)
                                : null,
                          ),
                        ),
                      ),
                      if (rail)
                        SizedBox(
                          width: 218,
                          child: ValueListenableBuilder(
                            valueListenable: _focus,
                            builder: (_, hover, _) => ListenableBuilder(
                              listenable: _input,
                              builder: (_, _) => BattleRail(
                                view: v,
                                pack: widget.pack,
                                logs: _logs,
                                focus: hover?.id ?? _selectedId(v),
                                uid: hover == null
                                    ? _input.selection?.unit
                                    : hover.uid,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                ListenableBuilder(
                  listenable: _input,
                  builder: (context, _) => Column(
                    children: [
                      _toolbar(v, narrow, short, locked),
                      SizedBox(
                        height: handHeight,
                        child: Row(
                          children: [
                            if (!narrow && !short)
                              SizedBox(width: 155, child: _indicators(v)),
                            Expanded(
                              child: AbsorbPointer(
                                absorbing: blockGestures,
                                child: _training && v.hand.isEmpty
                                    ? _emptyBrief(v)
                                    : HandFan(
                                        pack: widget.pack,
                                        view: v,
                                        input: _input,
                                        interactive: !blockGestures,
                                        onFocus: rail
                                            ? (id) => _focus.value = id == null
                                                  ? null
                                                  : (id: id, uid: null)
                                            : null,
                                      ),
                              ),
                            ),
                            if (!narrow && !short)
                              SizedBox(
                                width: 155,
                                child: Center(
                                  child: _endButton(v, locked, false),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
          Positioned.fill(
            child: IgnorePointer(
              child: RepaintBoundary(
                child: CustomPaint(painter: AimPainter(_input.sight)),
              ),
            ),
          ),
        ],
      );
    },
  );

  bool _hasAction(PlayerView v) =>
      v.legal.any((a) => a is! EndTurn && a is! Resign);

  Widget _emptyBrief(PlayerView v) {
    final stuck = !_hasAction(v);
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

  String? _selectedId(PlayerView v) {
    final s = _input.selection;
    if (s == null) return null;
    return s.hand != null ? v.hand[s.hand!] : v.piece(s.unit!)?.cardId;
  }

  Widget _indicators(PlayerView v) => Padding(
    padding: const EdgeInsets.only(left: 13),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          context.tr('battle.credits'),
          style: const TextStyle(color: Tone.secondary, fontSize: 12),
        ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            const Icon(Icons.hexagon_rounded, color: Tone.gold, size: 25),
            const SizedBox(width: 5),
            Text('${v.me.credits}', style: figures(34, color: Tone.gold)),
            Text(
              ' / ${v.me.capacity}',
              style: figures(17, color: Tone.secondary),
            ),
          ],
        ),
        if (!_sandbox)
          Wrap(
            spacing: 3,
            runSpacing: 3,
            children: [
              for (var i = 0; i < creditLimit; i++)
                Container(
                  width: 8,
                  height: 7,
                  color: i < v.me.credits
                      ? Tone.gold
                      : i < v.me.capacity
                      ? Tone.stroke
                      : const Color(0x35384d48),
                ),
            ],
          ),
      ],
    ),
  );

  Widget _toolbar(PlayerView v, bool narrow, bool short, bool locked) {
    final compact = narrow || short;
    final choice = _input.selection;
    final optional =
        choice?.slot != null && choice?.unselectedTarget(v) != null;
    final cp = v.legal.any((a) => a is CallReserve);
    final hint = switch (choice) {
      _ when _sending => 'room.sending',
      _ when game.online && !_busy && v.active != v.side => 'room.theirTurn',
      _ when locked => 'battle.wait',
      null when _training && v.hand.isEmpty => 'training.units',
      null when _training => _hasAction(v) ? 'training.goal' : 'training.stuck',
      null => _hasAction(v) ? 'battle.hint' : 'battle.noLegal',
      _ when choice.untargeted(v) => 'battle.dropOrder',
      _ when choice.unit != null && choice.options(v).any((a) => a is Attack) =>
        compact ? 'battle.shortExchange' : 'battle.exchangeHint',
      _ when choice.unit != null => 'battle.move',
      _ when choice.slot != null => 'battle.aim',
      _ when choice.options(v).whereType<Play>().firstOrNull?.slot != null =>
        'battle.deploy',
      _ => 'battle.dragTarget',
    };
    return Container(
      height: short ? 39 : 50,
      padding: EdgeInsets.symmetric(horizontal: narrow ? 6 : 14),
      margin: EdgeInsets.only(top: short ? 2 : 6, bottom: short ? 4 : 13),
      decoration: const BoxDecoration(
        color: Color(0xdd0c1c1c),
        border: Border.symmetric(horizontal: thin),
      ),
      child: Row(
        children: [
          if (!narrow || choice == null)
            Expanded(
              flex: compact ? 5 : 6,
              child: FieldStats(
                view: v,
                pack: widget.pack,
                mine: true,
                onDisarm: (index) => _command(Disarm(index)),
                short: compact,
                showPiles: !locked,
              ),
            ),
          if (!compact ||
              choice != null ||
              (_training && !narrow) ||
              hint == 'training.stuck')
            Expanded(
              flex: 6,
              child: Center(
                child: optional
                    ? FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              context.tr(
                                compact
                                    ? 'battle.linkShort'
                                    : 'battle.linkPrompt',
                              ),
                              style: heading(
                                compact ? 13 : 15,
                                color: Tone.mint,
                              ),
                            ),
                            const SizedBox(width: 8),
                            OutlinedButton(
                              key: const ValueKey('confirm-solo'),
                              onPressed: () => _input.confirmSolo(v),
                              style: OutlinedButton.styleFrom(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 9,
                                ),
                                minimumSize: const Size(64, 32),
                              ),
                              child: Text(context.tr('battle.solo')),
                            ),
                          ],
                        ),
                      )
                    : Text(
                        context.tr(hint),
                        textAlign: TextAlign.center,
                        overflow: TextOverflow.ellipsis,
                        maxLines: 2,
                        style: TextStyle(
                          color: choice == null ? Tone.secondary : Tone.gold,
                          fontSize: short ? 11 : 13,
                        ),
                      ),
              ),
            ),
          if (choice?.slot != null) ...[
            IconButton(
              tooltip: context.tr('battle.inspectCard'),
              padding: EdgeInsets.zero,
              onPressed: () => _input.inspect(_selectedId(v)!, null),
              icon: const Icon(Icons.zoom_in),
            ),
            IconButton(
              tooltip: context.tr('battle.clear'),
              padding: EdgeInsets.zero,
              onPressed: () => _input.choose(null),
              icon: const Icon(Icons.close),
            ),
          ],
          if (v.me.reserve && !locked && choice == null)
            Tooltip(
              message: context.tr(cp ? 'battle.reserve' : 'battle.reserveFull'),
              child: TextButton(
                key: const ValueKey('reserve'),
                onPressed: cp ? () => _command(const CallReserve()) : null,
                style: TextButton.styleFrom(
                  minimumSize: const Size(40, 36),
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                ),
                child: Text(compact ? '+1' : context.tr('battle.supply')),
              ),
            ),
          if (compact) _endButton(v, locked, true),
        ],
      ),
    );
  }

  Widget _endButton(PlayerView v, bool locked, bool compact) {
    final (key, label, VoidCallback? action) = switch ((locked, _training)) {
      (true, _) when game.online && !_busy => (
        'friend-wait',
        _sending ? 'room.sending' : 'room.theirTurn',
        null,
      ),
      (true, _) => ('skip', 'skip', _skipQueue),
      (_, true) => (
        'training-reset',
        'training.again',
        () => Navigator.pop(context, true),
      ),
      _ => (
        'end-turn',
        'endTurn',
        v.legal.any((a) => a is EndTurn)
            ? () => _command(const EndTurn())
            : null,
      ),
    };
    return Padding(
      padding: EdgeInsets.only(left: compact ? 4 : 0),
      child: FilledButton(
        key: ValueKey(key),
        style: FilledButton.styleFrom(
          minimumSize: Size(compact ? 74 : 120, compact ? 32 : 54),
          padding: EdgeInsets.symmetric(horizontal: compact ? 10 : 13),
          backgroundColor: locked ? Tone.high : Tone.gold,
          foregroundColor: locked ? Tone.paper : Tone.deep,
        ),
        onPressed: action,
        child: Text(
          context.tr(label),
          style: TextStyle(fontSize: compact ? 13 : 16),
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
            const SizedBox(height: 26),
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
