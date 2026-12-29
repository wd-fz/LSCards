import 'dart:async';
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
import '../cards/inspect.dart';
import '../style.dart';
import '../words.dart';
import 'audio.dart';
import 'showcase.dart';
import 'board.dart';
import 'card_zoom.dart';
import 'hand.dart';
import 'report.dart';
import 'screen.dart';
import 'selection.dart';
import 'status.dart';

class ReplayScreen extends ConsumerStatefulWidget {
  const ReplayScreen({
    super.key,
    required this.pack,
    required this.timeline,
    this.startAt = 0,
    this.initialSide = Side.a,
  });
  final int startAt;
  final Side initialSide;
  final KPack pack;
  final ReplayTimeline timeline;
  @override
  ConsumerState<ReplayScreen> createState() => _ReplayScreenState();
}

class _ReplayScreenState extends ConsumerState<ReplayScreen>
    with TickerProviderStateMixin {
  late final _sound = TableAudio(widget.pack);
  late final _director = AnimationDirector(this);
  late final _input = BattleInput((_) {}, onZoom: _stop, onRead: _details);
  late int _frame = widget.startAt;
  KPack get _displayPack =>
      widget.timeline.historicalPack(_frame) ?? widget.pack;
  late Side _side = widget.initialSide;
  Timer? _timer;
  int get _last => widget.timeline.length - 1;

  @override
  void dispose() {
    _timer?.cancel();
    unawaited(_sound.close());
    _director.dispose();
    _input.dispose();
    super.dispose();
  }

  void _stop({bool finished = false}) {
    if (!finished) _sound.hush();
    _timer?.cancel();
    _director.skip();
    setState(() => _timer = null);
  }

  void _details(Selection item) {
    _stop();
    final view = widget.timeline.view(_frame, _side);
    final unit = item.unit == null ? null : view.piece(item.unit!);
    if (unit == null && item.hand == null) return;
    final id = unit?.cardId ?? view.handCard(item.hand!);
    final pack = _displayPack;
    inspectCard(
      context,
      pack,
      id,
      piece: unit,
      shielded: view.homeImmune,
      morale: unit == null ? view.moraleCost(pack.rules[id]) : null,
      resistance: unit == null
          ? resistanceEntry(
              view.pieces,
              view.side,
              pack.rules[id],
              rules: pack.rules,
            )
          : null,
      mountain: unit == null
          ? mountainBonus(pack.rules, view.pieces, view.side, pack.rules[id])
          : 0,
    );
  }

  void _seek(int value) {
    _stop();
    _input.clear();
    setState(() => _frame = value);
  }

  void _toggle() {
    if (_timer != null) {
      _stop();
    } else {
      final settings = ref.read(deskProvider);
      _sound.volume = settings.volume;
      unawaited(_sound.enable(settings.sound));
      if (_frame == _last) _frame = 0;
      setState(
        () => _timer = Timer.periodic(
          Duration(
            milliseconds: settings.display.speed == Motion.quick ? 625 : 1250,
          ),
          (_) => _advance(),
        ),
      );
    }
  }

  Future<void> _advance() async {
    if (_director.locked || _frame >= _last) return;
    final playback = _timer;
    final next = _frame + 1;
    await _director.play(
      widget.timeline.events(next),
      widget.timeline.view(next, _side),
      from: widget.timeline.view(_frame, _side),
      rules: _displayPack.rules,
      instant: ref.read(deskProvider).fast,
      quick: ref.read(deskProvider).display.speed == Motion.quick,
      reduce: MediaQuery.disableAnimationsOf(context),
      onEffect: _sound.play,
    );
    if (!mounted || _timer != playback) return;
    if (_input.hasFocus) {
      _input.refresh(
        widget.timeline.view(_frame, _side),
        widget.timeline.view(next, _side),
      );
    }
    setState(() => _frame = next);
    if (_frame == _last) _stop(finished: true);
  }

  Future<void> _rehearse() async {
    _stop();
    final step = _frame;
    final seat = widget.timeline.view(step, _side).active;
    final mine = context.tr('player.${seat.name}');
    final go = await ask(
      context,
      context.tr('history.branchTitle', step),
      context.tr(
        'history.branchHint',
        mine,
        context.tr('player.${seat.other.name}'),
      ),
      confirm: context.tr('history.take', mine),
    );
    if (!go) return;
    while (true) {
      if (!mounted) return;
      final game = PlaySession.rehearse(widget.pack, widget.timeline, step);
      final retry = await push<bool>(
        context,
        BattleScreen(pack: game.pack, session: game),
      );
      if (retry != true) return;
    }
  }

  Future<void> _report() async {
    _stop();
    final step = await showBattleReport(
      context,
      _displayPack,
      widget.timeline,
      _frame,
    );
    if (mounted && step != null) _seek(step);
  }

  void _showJournal() {
    _stop();
    final journal = BattleJournal()
      ..append(
        context,
        _displayPack,
        widget.timeline.view(0, _side),
        widget.timeline.view(_frame, _side),
        [for (var i = 1; i <= _frame; i++) ...widget.timeline.events(i)],
        (side) => context.tr('player.${side.name}'),
      );
    showJournal(context, journal);
  }

  void _switchSide() {
    _stop();
    _input.clear();
    setState(() => _side = _side.other);
  }

  @override
  Widget build(BuildContext context) {
    final v = widget.timeline.view(_frame, _side);
    final logs = _frame == 0
        ? [context.tr('history.first')]
        : describeEvents(
            context,
            _displayPack,
            widget.timeline.view(_frame - 1, _side),
            v,
            widget.timeline.events(_frame),
          );
    final width = MediaQuery.sizeOf(context).width;
    final small = width < 650;
    final tiny = width < 365;
    final page = CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.arrowLeft): () =>
            _seek(math.max(0, _frame - 1)),
        const SingleActivator(LogicalKeyboardKey.arrowRight): () =>
            _seek(math.min(_last, _frame + 1)),
        const SingleActivator(LogicalKeyboardKey.space): _toggle,
      },
      child: Focus(
        autofocus: true,
        child: FieldPage(
          title: context.tr('replays'),
          subtitle: 'REPLAY',
          actions: [
            if (small)
              IconButton(
                key: const ValueKey('replay-report'),
                onPressed: _report,
                tooltip: context.tr('report.title'),
                icon: const Icon(Icons.show_chart_rounded),
              )
            else
              TextButton.icon(
                key: const ValueKey('replay-report'),
                onPressed: _report,
                icon: const Icon(Icons.show_chart_rounded),
                label: Text(context.tr('report.title')),
              ),
            if (small)
              IconButton(
                key: const ValueKey('replay-switch'),
                onPressed: _switchSide,
                tooltip: context.tr('history.perspective'),
                icon: const Icon(Icons.swap_vert),
              )
            else
              TextButton.icon(
                key: const ValueKey('replay-switch'),
                onPressed: _switchSide,
                icon: const Icon(Icons.swap_vert),
                label: Text(context.tr('history.perspective')),
              ),
            const SizedBox(width: 6),
            Tooltip(
              message: context.tr(
                _frame < _last ? 'history.training' : 'history.closed',
              ),
              child: FilledButton.icon(
                key: const ValueKey('replay-branch'),
                onPressed: _frame < _last ? _rehearse : null,
                style: FilledButton.styleFrom(
                  minimumSize: const Size(54, 36),
                  padding: EdgeInsets.symmetric(horizontal: small ? 9 : 15),
                ),
                icon: tiny
                    ? null
                    : const Icon(Icons.alt_route_rounded, size: 18),
                label: Text(
                  context.tr(tiny ? 'history.branchShort' : 'history.branch'),
                ),
              ),
            ),
          ],
          body: LayoutBuilder(
            builder: (context, c) {
              final short = c.maxHeight < 441;
              final tight = short || small;
              return Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Row(
                      children: [
                        Expanded(
                          flex: 4,
                          child: FieldStats(
                            view: v,
                            pack: _displayPack,
                            short: tight,
                            showPiles: _timer == null,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          flex: 3,
                          child: TurnBanner(view: v, short: small),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        BattleBoard(
                          pack: _displayPack,
                          view: v,
                          input: _input,
                          director: _director,
                          interactive: false,
                        ),
                        CardShowcase(
                          director: _director,
                          pack: _displayPack,
                          viewer: _side,
                        ),
                      ],
                    ),
                  ),
                  Container(
                    color: Tone.deep,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Row(
                      children: [
                        Expanded(
                          flex: 3,
                          child: FieldStats(
                            view: v,
                            pack: _displayPack,
                            short: tight,
                            mine: true,
                            showPiles: _timer == null,
                          ),
                        ),
                        const SizedBox(width: 12),
                        IconButton(
                          key: const ValueKey('replay-journal'),
                          tooltip: context.tr('battle.recordCards'),
                          onPressed: _showJournal,
                          icon: const Icon(Icons.history, size: 20),
                          visualDensity: VisualDensity.compact,
                        ),
                        Expanded(
                          flex: 3,
                          child: Text(
                            logs.join('  ·  '),
                            textAlign: TextAlign.end,
                            maxLines: short ? 1 : 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Tone.gold,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(
                    height: math.min(160, c.maxHeight * (short ? .20 : .24)),
                    child: ListenableBuilder(
                      listenable: _input,
                      builder: (context, _) => HandFan(
                        pack: _displayPack,
                        view: v,
                        input: _input,
                        interactive: false,
                      ),
                    ),
                  ),
                  _controls(small),
                ],
              );
            },
          ),
        ),
      ),
    );
    return ListenableBuilder(
      listenable: _input,
      builder: (_, child) => PopScope(
        canPop: _input.enlarged == null,
        onPopInvokedWithResult: (popped, _) {
          if (!popped) _input.back();
        },
        child: Stack(
          fit: StackFit.expand,
          children: [
            ExcludeFocus(excluding: _input.enlarged != null, child: child!),
            CardZoom(input: _input, pack: _displayPack, view: v),
          ],
        ),
      ),
      child: page,
    );
  }

  late final _markers = _events();
  List<(int, int, bool)> _events() {
    if (widget.timeline.winner == null) return [];
    final points = widget.timeline.report.points;
    return [
      for (var i = 1; i < points.length; i++)
        if (points[i].turn != points[i - 1].turn ||
            points[i].a.defense < points[i - 1].a.defense ||
            points[i].b.defense < points[i - 1].b.defense)
          (
            i,
            points[i].turn,
            points[i].a.defense < points[i - 1].a.defense ||
                points[i].b.defense < points[i - 1].b.defense,
          ),
    ];
  }

  Widget _controls(bool small) => Container(
    color: Tone.deep,
    padding: EdgeInsets.symmetric(horizontal: small ? 4 : 12),
    child: Row(
      children: [
        if (!small)
          IconButton(
            tooltip: context.tr('history.first'),
            onPressed: () => _seek(0),
            icon: const Icon(Icons.first_page),
          ),
        IconButton(
          key: const ValueKey('replay-prev'),
          tooltip: context.tr('history.previous'),
          onPressed: _frame > 0 ? () => _seek(_frame - 1) : null,
          icon: const Icon(Icons.skip_previous),
        ),
        IconButton(
          key: const ValueKey('replay-play'),
          tooltip: context.tr(
            _timer == null ? 'history.play' : 'history.pause',
          ),
          onPressed: _toggle,
          icon: Icon(
            _timer == null ? Icons.play_circle : Icons.pause_circle,
            size: 29,
            color: Tone.gold,
          ),
        ),
        IconButton(
          key: const ValueKey('replay-next'),
          tooltip: context.tr('history.next'),
          onPressed: _frame < _last ? () => _seek(_frame + 1) : null,
          icon: const Icon(Icons.skip_next),
        ),
        Expanded(
          child: LayoutBuilder(
            builder: (c, box) => Stack(
              children: [
                Slider(
                  key: const ValueKey('replay-slider'),
                  value: _frame.toDouble(),
                  max: _last.toDouble(),
                  onChanged: (v) => _seek(v.round()),
                ),
                if (box.maxWidth > 60)
                  for (final (step, turn, hit) in _markers)
                    Positioned(
                      top: 0,
                      left: 16 + (box.maxWidth - 48) * step / _last,
                      child: Tooltip(
                        message: '${context.tr('turn', turn)} · $step',
                        child: GestureDetector(
                          key: ValueKey('replay-mark-$step'),
                          behavior: HitTestBehavior.opaque,
                          onTap: () => _seek(step),
                          child: Icon(
                            hit ? Icons.local_fire_department : Icons.flag,
                            size: 16,
                            color: hit ? Tone.red : Tone.mint,
                          ),
                        ),
                      ),
                    ),
              ],
            ),
          ),
        ),
        Text('$_frame / $_last', style: figures(16)),
        if (!small)
          IconButton(
            tooltip: context.tr('history.last'),
            onPressed: () => _seek(_last),
            icon: const Icon(Icons.last_page),
          ),
      ],
    ),
  );
}
