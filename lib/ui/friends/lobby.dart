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
  bool get _host => room.seat == Side.a;
  bool get _local => room.ticket.local;
  String get _mode => context.tr(_local ? 'room.lanTitle' : 'room.netTitle');

  @override
  void initState() {
    super.initState();
    _subscription = room.changes.listen((_) {
      if (!mounted) return;
      final selected = room.selected;
      if (room.status == RoomStatus.lobby && selected != null) {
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
    final closing = _host && (_local || room.status == RoomStatus.lobby);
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
    if (mounted) Navigator.pop(context, room.status == RoomStatus.lobby);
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
    if (game != null) {
      final done = game.finished;
      final mine = room.votes.contains(room.seat);
      final their = room.votes.contains(room.seat!.other);
      return Stack(
        fit: StackFit.expand,
        children: [
          BattleScreen(
            key: ObjectKey(game),
            session: game,
            pack: desk.pack,
            localHost: widget.server != null,
            friendLan: _local,
            connected: room.live && room.problem != 'desync',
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
            rematch: FilledButton.icon(
              key: const ValueKey('friend-rematch'),
              icon: Icon(mine ? Icons.close_rounded : Icons.replay_rounded),
              onPressed: room.live ? () => room.again(!mine) : null,
              label: Text(
                context.tr(
                  !room.live
                      ? 'room.finished'
                      : mine
                      ? 'room.vote'
                      : their
                      ? 'room.accept'
                      : 'room.repeat',
                ),
              ),
            ),
          ),
          if (done && room.saveFailed)
            Positioned(
              top: 12,
              left: 12,
              right: 12,
              child: SafeArea(
                child: Material(
                  color: Tone.deep,
                  child: Text(
                    context.tr('room.noStorage'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Tone.red),
                  ),
                ),
              ),
            ),
          if (!done && (room.problem == 'desync' || room.problem == 'hash'))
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
          if (room.status == RoomStatus.lobby)
            TextButton(
              onPressed: _leave,
              child: Text(context.tr(_host ? 'room.close' : 'room.leave')),
            ),
        ],
        body: room.status == RoomStatus.lobby ? _lobby() : _status(),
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
        const SizedBox(height: 16),
        _Columns(left: _seat(room.seat!), right: _seat(room.seat!.other)),
        const SizedBox(height: 18),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 12,
          runSpacing: 9,
          children: [
            if (!ready)
              OutlinedButton.icon(
                key: const ValueKey('friend-deck'),
                onPressed: _decks.isEmpty ? null : _pick,
                icon: const Icon(Icons.style_outlined),
                label: Text(context.tr('room.pick')),
              ),
            if (ready)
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
            if (_host && ready)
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
    final selected = await pickDeck(context, desk, _decks, _chosen!);
    if (mounted && selected != null) setState(() => _chosen = selected);
  }

  Widget _seat(Side side) {
    final mine = side == room.seat;
    final ready = room.ready[side] != null;
    final linked = room.connected.contains(side);
    final faction = mine ? _chosen?.faction : room.ready[side];
    final tint = faction == null
        ? Tone.stroke
        : factionColor(desk.pack, faction);
    final title = context.tr(side == Side.a ? 'room.host' : 'room.guest');
    final selectable = mine && !ready && _decks.isNotEmpty;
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
