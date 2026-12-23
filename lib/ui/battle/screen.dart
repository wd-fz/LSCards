import 'dart:async';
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
import 'audio.dart';
import 'board.dart';
import 'hand.dart';
import 'handoff.dart';
import 'selection.dart';
import 'status.dart';

class BattleScreen extends ConsumerStatefulWidget {
  const BattleScreen({super.key, required this.session, required this.pack});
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
  final _logs = <String>[];
  final _focus = ValueNotifier<String?>(null);
  PlayerView? _shown;
  bool _busy = false, _paused = false, _skip = false;
  PlaySession get game => widget.session;
  bool get _sandbox => game.mode == MatchMode.sandbox;
  bool get _rehearsal => game.mode == MatchMode.rehearsal;
  late final int _startedAt;
  String get _returnLabel => _rehearsal
      ? 'history.back'
      : _sandbox
      ? 'battle.restore'
      : 'exit';

  @override
  void initState() {
    super.initState();
    _shown = game.view;
    _startedAt = _shown?.revision ?? 0;
    _director = AnimationDirector(this);
    _input = BattleInput(
      _command,
      (id, unit) => inspectCard(context, widget.pack, id, piece: unit),
    );
    _sound = TableAudio(widget.pack)..enable(ref.read(deskProvider).sound);
    if (game.botTurn) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _run();
      });
    }
  }

  @override
  void dispose() {
    _director.dispose();
    _input.dispose();
    _focus.dispose();
    unawaited(_sound.close());
    unawaited(game.close());
    super.dispose();
  }

  void _command(GameAction action) {
    if (_busy || !game.canInput || _paused) return;
    _input.stop();
    _input.choose(null);
    _focus.value = null;
    unawaited(_run(action));
  }

  Future<void> _run([GameAction? action]) async {
    if (_busy || _paused || game.covered) return;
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
        _logs.addAll(
          describeEvents(context, widget.pack, before, after, result.events),
        );
        if (game.saveFailed) notice(context, context.tr('battle.savingFailed'));
        if (after == null) {
          // 热座直接替换整棵牌桌，交接确认前不绘制任何一方手牌。
          setState(() => _shown = null);
          break;
        }
        await _director.play(
          result.events,
          after,
          instant: fast || _skip,
          onCue: _sound.cue,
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
        title: Text(ctx.tr(_rehearsal ? 'history.training' : 'paused')),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              PlayOptions(onSound: _sound.enable),
              const Divider(),
              if (_rehearsal)
                TextButton.icon(
                  key: const ValueKey('rehearsal-retry'),
                  onPressed: () => Navigator.pop(ctx, 'retry'),
                  icon: const Icon(Icons.replay_rounded),
                  label: Text(ctx.tr('history.retry')),
                ),
              if (!game.mode.temporary && game.canInput)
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
                    game.mode.temporary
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
                  child: v.phase == Phase.finished ? _result(v) : _table(v),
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
      final locked = _busy || game.botTurn;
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
                      child: TurnBanner(
                        view: v,
                        short: narrow,
                        bot: game.botTurn,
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
                    key: ValueKey(v.side),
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
                          absorbing: locked,
                          child: BattleBoard(
                            pack: widget.pack,
                            view: v,
                            input: _input,
                            director: _director,
                            interactive: !locked,
                            onFocus: rail ? (id) => _focus.value = id : null,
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
                                focus: hover ?? _selectedId(v),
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
                                absorbing: locked,
                                child: HandFan(
                                  pack: widget.pack,
                                  view: v,
                                  input: _input,
                                  interactive: !locked,
                                  onFocus: rail
                                      ? (id) => _focus.value = id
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
    final untargeted = choice?.untargeted(v) ?? false;
    final cp = v.legal.any((a) => a is CallReserve);
    final hint = locked
        ? 'battle.wait'
        : choice == null
        ? (v.legal.any((a) => a is Play || a is Advance || a is Attack)
              ? 'battle.hint'
              : 'battle.noLegal')
        : choice.unit != null
        ? 'battle.move'
        : choice.slot != null
        ? 'battle.aim'
        : choice.options(v).whereType<Play>().firstOrNull?.slot != null
        ? 'battle.deploy'
        : 'battle.aim';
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
                short: compact,
                showPiles: !locked,
              ),
            ),
          if (!compact || choice != null)
            Expanded(
              flex: 6,
              child: Center(
                child: untargeted
                    ? FilledButton.icon(
                        key: const ValueKey('confirm-order'),
                        onPressed: () => _input.confirm(v),
                        icon: const Icon(Icons.check, size: 17),
                        label: Text(context.tr('battle.play')),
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
          if (choice != null) ...[
            IconButton(
              tooltip: context.tr('battle.inspectCard'),
              padding: EdgeInsets.zero,
              onPressed: () => _input.inspect(
                _selectedId(v)!,
                choice.unit == null ? null : v.piece(choice.unit!),
              ),
              icon: const Icon(Icons.zoom_in),
            ),
            IconButton(
              tooltip: context.tr('battle.clear'),
              padding: EdgeInsets.zero,
              onPressed: () => _input.choose(null),
              icon: const Icon(Icons.close),
            ),
          ],
          if (cp && !locked && choice == null)
            Tooltip(
              message: context.tr('battle.reserve'),
              child: TextButton(
                key: const ValueKey('reserve'),
                onPressed: () => _command(const CallReserve()),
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
    final eligible = v.legal.any((a) => a is EndTurn);
    return Padding(
      padding: EdgeInsets.only(left: compact ? 4 : 0),
      child: FilledButton(
        key: ValueKey(locked ? 'skip' : 'end-turn'),
        style: FilledButton.styleFrom(
          minimumSize: Size(compact ? 74 : 120, compact ? 32 : 54),
          padding: EdgeInsets.symmetric(horizontal: compact ? 10 : 13),
          backgroundColor: locked ? Tone.high : Tone.gold,
          foregroundColor: locked ? Tone.paper : Tone.deep,
        ),
        onPressed: locked
            ? _skipQueue
            : eligible
            ? () => _command(const EndTurn())
            : null,
        child: Text(
          context.tr(locked ? 'skip' : 'endTurn'),
          style: TextStyle(fontSize: compact ? 13 : 16),
        ),
      ),
    );
  }

  Widget _result(PlayerView v) {
    final won = v.winner == (_rehearsal ? v.side : Side.a);
    final label = game.mode == MatchMode.hotseat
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
              _rehearsal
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
                OutlinedButton(
                  key: const ValueKey('return-home'),
                  onPressed: () => Navigator.pop(context, false),
                  child: Text(context.tr(_returnLabel)),
                ),
                if (!_sandbox)
                  FilledButton(
                    onPressed: () => Navigator.pop(context, true),
                    child: Text(
                      context.tr(_rehearsal ? 'history.retry' : 'playAgain'),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
