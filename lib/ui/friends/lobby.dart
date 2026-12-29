part of 'hub.dart';

class _Room extends StatefulWidget {
  const _Room({required this.room, required this.desk, this.server});
  final RoomClient room;
  final Desk desk;
  final LanHost? server;
  @override
  State<_Room> createState() => _RoomState();
}

class _RoomState extends State<_Room> {
  RoomClient get room => widget.room;
  Desk get desk => widget.desk;
  late final StreamSubscription<void> _subscription;
  late final _decks = desk.playable;
  late Deck? _chosen = _decks.firstOrNull;
  int? _seenRound;
  bool _wasFinished = false;
  PlaySession? _animating;
  bool get _post => room.betweenRounds;
  bool get _voted => room.votes.contains(room.seat);
  bool get _canPick =>
      _decks.isNotEmpty && (!_post || room.live && room.canSwap);
  bool get _host => room.seat == Side.a;
  bool get _local => room.ticket.local;
  String get _mode => context.tr(_local ? 'room.lanTitle' : 'room.netTitle');

  @override
  void initState() {
    super.initState();
    _subscription = room.changes.listen((_) {
      if (!mounted) return;
      final newRound = room.session != null && room.round != _seenRound;
      if (newRound || _wasFinished != _post) {
        // A remote resignation or a new round may arrive while inspecting a
        // card, reading the report or choosing a deck. Keep the room route.
        final route = ModalRoute.of(context);
        if (route != null && route.isActive && !route.isCurrent) {
          Navigator.of(context).popUntil((r) => r == route);
        }
      }
      _wasFinished = _post;
      if (newRound) _seenRound = room.round;
      final selected = room.selected ?? (newRound ? room.roundDeck : null);
      if (selected != null) {
        _chosen =
            _decks
                .where(
                  (d) =>
                      canonicalJson(d.toJson()) ==
                      canonicalJson(selected.toJson()),
                )
                .firstOrNull ??
            selected;
      }
      setState(() {});
    });
    unawaited(room.connect());
  }

  @override
  void dispose() {
    unawaited(_subscription.cancel());
    super.dispose();
  }

  Future<void> _leave() async {
    final closing =
        !_post && _host && (_local || room.status == RoomStatus.lobby);
    if (closing &&
        room.status != RoomStatus.failed &&
        !await ask(
          context,
          context.tr('room.close'),
          context.tr('room.closeBody'),
          confirm: context.tr('room.close'),
        )) {
      return;
    }
    if (mounted) {
      Navigator.pop(context, _post || room.status == RoomStatus.lobby);
    }
  }

  String _error(String? problem) => context.tr(switch (problem) {
    'protocol' => 'room.version',
    'rules' => 'ui.conflict',
    'expired' || 'missing' => 'room.missing',
    'auth' => 'room.auth',
    'pack' => 'room.pack',
    'replaced' => 'room.replaced',
    'full' => 'room.full',
    'deck' => 'room.badDeck',
    'closed' => 'room.closed',
    'rate' => 'room.rate',
    'limit' => 'room.limit',
    'desync' || 'hash' => 'room.desync',
    'network' || 'timeout' => _local ? 'room.noNetwork' : 'room.unavailable',
    _ => 'room.error',
  });

  @override
  Widget build(BuildContext context) {
    final game = room.session;
    if (game != null && (!game.finished || identical(game, _animating))) {
      return Stack(
        fit: StackFit.expand,
        children: [
          BattleScreen(
            key: ObjectKey(game),
            session: game,
            onFinalAnimation: (playing) {
              if (mounted && identical(game, room.session)) {
                setState(() => _animating = playing ? game : null);
              }
            },
            pack: desk.pack,
            localHost: widget.server != null,
            friendLan: _local,
            // The server may already be back in the lobby. This is a local
            // finishing animation, so don't cover it with a reconnect banner.
            connected:
                identical(game, _animating) ||
                (room.live && room.problem != 'desync'),
            connectionBanner: Material(
              color: Tone.high,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        room.status == RoomStatus.failed || room.saveFailed
                            ? _error(room.problem)
                            : context.tr('ui.disconnected'),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Tone.paper, fontSize: 14),
                      ),
                    ),
                    if (room.status == RoomStatus.offline ||
                        room.status == RoomStatus.failed &&
                            room.problem == 'rate')
                      TextButton(
                        key: const ValueKey('friend-reconnect'),
                        onPressed: room.connect,
                        child: Text(context.tr('room.reconnect')),
                      ),
                    IconButton(
                      key: const ValueKey('friend-back'),
                      tooltip: context.tr('room.back'),
                      onPressed: _leave,
                      icon: const Icon(Icons.exit_to_app),
                    ),
                  ],
                ),
              ),
            ),
            openReplay: (timeline, frame) => push<void>(
              context,
              ReplayScreen(pack: desk.pack, timeline: timeline, startAt: frame),
            ),
          ),
          if (room.problem == 'desync' || room.problem == 'hash')
            Positioned.fill(
              child: Material(color: const Color(0xc70a1415), child: _status()),
            ),
        ],
      );
    }
    return PopScope<bool>(
      canPop: false,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) unawaited(_leave());
      },
      child: FieldPage(
        title: _mode,
        subtitle: 'FRIEND MATCH',
        onBack: _leave,
        actions: [
          if (_post || room.status == RoomStatus.lobby)
            TextButton(
              key: const ValueKey('friend-back'),
              onPressed: _leave,
              child: Text(
                context.tr(
                  _post
                      ? 'room.back'
                      : _host
                      ? 'room.close'
                      : 'room.leave',
                ),
              ),
            ),
        ],
        body: _post || room.status == RoomStatus.lobby ? _lobby() : _status(),
      ),
    );
  }

  Widget _status() {
    final status = room.status;
    final waiting = status == RoomStatus.waiting;
    final retry = status == RoomStatus.offline;
    final failed = status == RoomStatus.failed;
    final conflict = room.problem == 'desync';
    final progress = !failed && !conflict;
    final label = conflict
        ? 'room.checking'
        : retry || failed
        ? 'room.lost'
        : waiting && room.connected.length < 2
        ? 'room.peerGone'
        : status == RoomStatus.connecting
        ? 'room.connecting'
        : 'room.checking';
    return SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(18),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: _Panel(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (progress)
                    const SizedBox(
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  else
                    const Icon(
                      Icons.link_off_rounded,
                      color: Tone.red,
                      size: 32,
                    ),
                  const SizedBox(height: 16),
                  Text(
                    context.tr(label),
                    style: heading(21),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    failed || retry || conflict
                        ? _error(room.problem)
                        : waiting
                        ? context.tr('room.catchingUp')
                        : displayCode(room.ticket.code),
                    textAlign: TextAlign.center,
                    style: _copy,
                  ),
                  if (retry && room.seat != null)
                    Text(context.tr('room.recover'), style: _copy),
                  const SizedBox(height: 20),
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 12,
                    runSpacing: 8,
                    children: [
                      OutlinedButton(
                        key: const ValueKey('friend-back'),
                        onPressed: _leave,
                        child: Text(context.tr('room.back')),
                      ),
                      if (retry || conflict || failed && room.problem == 'rate')
                        FilledButton(
                          key: const ValueKey('friend-reconnect'),
                          onPressed: room.live ? room.resync : room.connect,
                          child: Text(
                            context.tr(
                              room.live ? 'room.sync' : 'room.reconnect',
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _report() async {
    final replay = room.session!.review();
    final frame = await showBattleReport(
      context,
      desk.pack,
      replay,
      replay.length - 1,
    );
    if (mounted && frame != null && _post) {
      await push<void>(
        context,
        ReplayScreen(pack: desk.pack, timeline: replay, startAt: frame),
      );
    }
  }

  void _journal() {
    final replay = room.session!.review();
    final side = room.seat!;
    final journal = BattleJournal()
      ..append(
        context,
        desk.pack,
        replay.view(0, side),
        replay.view(replay.length - 1, side),
        [for (var i = 1; i < replay.length; i++) ...replay.events(i)],
        (s) => context.tr('player.${s.name}'),
      );
    showJournal(context, journal);
  }

  Widget _result(String code) {
    final view = room.session!.view!;
    final won = view.winner == room.seat;
    return _Panel(
      child: Column(
        children: [
          Row(
            children: [
              CommandMark(size: 40, color: won ? Tone.gold : Tone.red),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.tr(won ? 'battle.victory' : 'battle.defeat'),
                      key: const ValueKey('final-result'),
                      style: heading(26),
                    ),
                    Text(
                      context.tr('battle.final', view.turn, view.revision),
                      style: _copy,
                    ),
                  ],
                ),
              ),
              Text(
                code,
                key: const ValueKey('friend-invitation'),
                style: figures(18, color: Tone.gold, spacing: 1),
              ),
            ],
          ),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 12,
            children: [
              TextButton.icon(
                onPressed: _journal,
                icon: const Icon(Icons.receipt_long_outlined),
                label: Text(context.tr('battle.log')),
              ),
              TextButton.icon(
                key: const ValueKey('result-report'),
                onPressed: _report,
                icon: const Icon(Icons.show_chart_rounded),
                label: Text(context.tr('report.title')),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _again() {
    final theirs = room.votes.contains(room.seat!.other);
    return FilledButton.icon(
      key: const ValueKey('friend-rematch'),
      icon: Icon(_voted ? Icons.close_rounded : Icons.replay_rounded),
      onPressed: !room.live || _chosen == null
          ? null
          : () => room.again(
              !_voted,
              deck: !_voted && room.canSwap ? _chosen : null,
            ),
      label: Text(
        context.tr(
          _voted
              ? 'room.vote'
              : theirs
              ? 'room.accept'
              : 'room.repeat',
        ),
      ),
    );
  }

  Widget _lobby() {
    final ready = room.selected != null;
    final code = displayCode(room.ticket.code);
    final host = widget.server;
    final both =
        room.ready.values.whereType<String>().length == 2 &&
        room.connected.length == 2;
    return _Body(
      width: 820,
      children: [
        if (_post) ...[
          _result(code),
          if (!room.live)
            _Note(
              context.tr(switch (room.status) {
                RoomStatus.waiting => 'room.peerGone',
                RoomStatus.checking => 'room.checking',
                RoomStatus.failed => 'room.finished',
                _ => 'ui.disconnected',
              }),
            ),
          if (room.status == RoomStatus.offline ||
              room.status == RoomStatus.failed && room.problem == 'rate')
            TextButton(
              key: const ValueKey('friend-reconnect'),
              onPressed: room.connect,
              child: Text(context.tr('room.reconnect')),
            ),
        ] else ...[
          Text(
            context.tr('ui.roomSteps'),
            textAlign: TextAlign.center,
            style: heading(18, color: Tone.gold),
          ),
          const SizedBox(height: 4),
          Text(
            context.tr(
              !ready
                  ? 'ui.roomChoose'
                  : both
                  ? 'ui.roomStart'
                  : 'ui.roomReady',
            ),
            textAlign: TextAlign.center,
          ),
          if (room.connected.length == 2)
            Text(
              context.tr('ui.consistent'),
              textAlign: TextAlign.center,
              style: const TextStyle(color: Tone.mint),
            ),
          const SizedBox(height: 12),
          _Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            context.tr(_host ? 'room.invite' : 'room.code'),
                            style: _copy,
                          ),
                          const SizedBox(height: 5),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              code,
                              key: const ValueKey('friend-invitation'),
                              style: figures(35, color: Tone.gold, spacing: 4),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (_host)
                      FilledButton(
                        key: const ValueKey('friend-copy'),
                        onPressed: () => copyText(
                          context,
                          _local
                              ? '$code  ${host?.addresses.firstOrNull ?? ''}'
                              : 'https://cards.wd-fz.org/#join=$code',
                        ),
                        child: Text(context.tr('ui.copyInvite')),
                      )
                    else
                      IconButton(
                        key: const ValueKey('friend-copy'),
                        tooltip: context.tr('room.shareCode'),
                        onPressed: () => copyText(context, code),
                        icon: const Icon(Icons.copy_rounded),
                      ),
                  ],
                ),
                if (host != null) ...[
                  const Divider(height: 22),
                  if (host.addresses.isEmpty)
                    Text(context.tr('room.noIp'), style: _copy),
                  for (final address in host.addresses)
                    Row(
                      children: [
                        Expanded(
                          child: SelectableText(
                            address,
                            style: figures(21, color: Tone.mint),
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.copy_rounded, size: 18),
                          tooltip: context.tr('copy'),
                          onPressed: () => copyText(context, address),
                        ),
                      ],
                    ),
                  if (!host.discoverable)
                    Text(context.tr('room.manualOnly'), style: _copy),
                ],
              ],
            ),
          ),
        ],
        const SizedBox(height: 16),
        _Columns(left: _seat(room.seat!), right: _seat(room.seat!.other)),
        const SizedBox(height: 18),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 12,
          runSpacing: 9,
          children: [
            if (!_post || room.canSwap)
              OutlinedButton.icon(
                key: const ValueKey('friend-deck'),
                onPressed: _canPick ? _pick : null,
                icon: const Icon(Icons.style_outlined),
                label: Text(context.tr('room.pick')),
              ),
            if (_post)
              _again()
            else if (ready)
              OutlinedButton(
                key: const ValueKey('friend-unready'),
                onPressed: () => room.setReady(null),
                child: Text(context.tr('room.unready')),
              )
            else
              FilledButton.icon(
                key: const ValueKey('friend-ready'),
                onPressed: _chosen == null
                    ? null
                    : () => room.setReady(_chosen),
                icon: const Icon(Icons.check_rounded),
                label: Text(context.tr('room.ready')),
              ),
            if (!_post && _host && ready)
              FilledButton.icon(
                key: const ValueKey('friend-start'),
                onPressed: room.canStart ? room.start : null,
                icon: const Icon(Icons.flight_takeoff_rounded),
                label: Text(context.tr('battle.enter')),
              ),
          ],
        ),
        const SizedBox(height: 14),
        Text(
          context.tr(
            _chosen == null
                ? 'noDeck'
                : _post
                ? (room.canSwap ? 'room.nextRound' : 'room.sameDeck')
                : both && !_host
                ? 'room.waitHost'
                : 'room.both',
          ),
          style: _copy,
          textAlign: TextAlign.center,
        ),
        if (room.different)
          _Note(
            context.tr('room.different'),
            icon: Icons.palette_outlined,
            color: Tone.mint,
          ),
        if (room.saveFailed)
          _Note(context.tr('room.noStorage'), color: Tone.red),
        if (room.problem != null) _Note(_error(room.problem), color: Tone.red),
      ],
    );
  }

  Future<void> _pick() async {
    if (!_canPick) return;
    final round = room.round;
    if (_post && _voted) {
      room.again(false);
    } else if (!_post && room.selected != null) {
      room.setReady(null);
    }
    final selected = await pickDeck(context, desk, _decks, _chosen!);
    if (mounted && selected != null && round == room.round) {
      setState(() => _chosen = selected);
    }
  }

  Widget _seat(Side side) {
    final mine = side == room.seat;
    final ready = _post ? room.votes.contains(side) : room.ready[side] != null;
    final linked = room.connected.contains(side);
    final faction = mine ? _chosen?.faction : room.ready[side];
    final tint = faction == null
        ? Tone.stroke
        : factionColor(desk.pack, faction);
    final title = context.tr(side == Side.a ? 'room.host' : 'room.guest');
    final selectable = mine && _canPick;
    return ClipRRect(
      borderRadius: corners,
      child: SizedBox(
        height: MediaQuery.sizeOf(context).width < 670 ? 126 : 178,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (faction != null)
              CardArt(
                bytes: desk.pack.artwork(faction),
                look: desk.pack.style(faction),
                kind: CardKind.headquarters,
                tint: tint,
              )
            else
              const ColoredBox(
                color: Tone.panel,
                child: Center(
                  child: Icon(
                    Icons.person_outline_rounded,
                    size: 46,
                    color: Tone.stroke,
                  ),
                ),
              ),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    Color(0x9d071617),
                    Color(0x35071617),
                    Color(0xf9081719),
                  ],
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                ),
              ),
            ),
            Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: selectable ? _pick : null,
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    borderRadius: corners,
                    border: Border.all(color: tint),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              mine
                                  ? '$title · ${context.tr('room.own')}'
                                  : title,
                              style: heading(14),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 5,
                            ),
                            decoration: const BoxDecoration(
                              color: Tone.deep,
                              borderRadius: corners,
                            ),
                            child: Text(
                              context.tr(
                                !linked
                                    ? 'room.offline'
                                    : ready
                                    ? 'room.isReady'
                                    : 'room.waiting',
                              ),
                              style: heading(
                                13,
                                color: !linked
                                    ? Tone.dim
                                    : ready
                                    ? Tone.mint
                                    : Tone.gold,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const Spacer(),
                      Text(
                        faction == null
                            ? context.tr(linked ? 'room.select' : 'room.open')
                            : mine && _chosen != null
                            ? coalition(context, desk, _chosen!)
                            : desk.pack.name(faction),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: heading(19),
                      ),
                      if (mine && _chosen != null) ...[
                        const SizedBox(height: 3),
                        Text(
                          deckTitle(context, desk, _chosen!),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Tone.paper,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
