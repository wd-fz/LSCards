part of 'hub.dart';

class FriendRecords extends StatefulWidget {
  const FriendRecords({super.key, required this.desk, required this.vault});
  final Desk desk;
  final FriendVault vault;
  @override
  State<FriendRecords> createState() => FriendRecordsState();
}

class FriendRecordsState extends State<FriendRecords> {
  late final _sheet = widget.vault.stats();
  String _match(FriendRecord item) {
    final pack = widget.desk.pack;
    try {
      final old = item.a == null || item.b == null
          ? MatchLog.decode(item.code).setup
          : null;
      return '${pack.name(item.a ?? old!.a.faction)} / ${pack.name(item.b ?? old!.b.faction)}';
    } on FormatException {
      return '';
    }
  }

  void _watch(FriendRecord item) {
    try {
      final pack = widget.desk.pack;
      final replay = ReplayTimeline.verify(pack, MatchLog.decode(item.code));
      if (replay.winner == null || replay.winner != item.winner) {
        throw const FormatException('result');
      }
      push<void>(
        context,
        ReplayScreen(pack: pack, timeline: replay, initialSide: item.seat),
      );
    } catch (_) {
      notice(context, context.tr('history.invalid'));
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<FriendStats>(
    future: _sheet,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return Center(child: Text(context.tr('history.invalid')));
      }
      final stats = snapshot.data;
      if (stats == null) {
        return const Center(child: CircularProgressIndicator());
      }
      return _Body(
        width: 740,
        children: [
          Text(
            context.tr('room.score', stats.wins, stats.losses),
            style: heading(23, color: Tone.gold),
          ),
          _Section(context.tr('room.history')),
          if (stats.recent.isEmpty)
            Text(context.tr('room.empty'), style: _copy),
          for (final (i, record) in stats.recent.indexed)
            _RowCard(
              icon: record.won
                  ? Icons.military_tech_outlined
                  : Icons.flag_outlined,
              tint: record.won ? Tone.mint : Tone.red,
              title: context.tr(
                record.won ? 'battle.victory' : 'battle.defeat',
              ),
              detail:
                  '${_match(record)}  ${record.date ?? ''}  ${context.tr(record.local ? 'room.lan' : 'room.net')} · ${context.tr('turn', record.turns)}',
              cards: CardTrail(
                pack: widget.desk.pack,
                ids: record.cards,
                factions: [?record.a, ?record.b],
              ),
              onTap: () => _watch(record),
              action: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: context.tr('history.export'),
                    icon: const Icon(Icons.ios_share),
                    onPressed: () => shareText(
                      context,
                      context.tr('history.export'),
                      context.tr('deck.manualCopy'),
                      record.code,
                    ),
                  ),
                  IconButton(
                    key: ValueKey('friend-replay-$i'),
                    tooltip: context.tr('replays'),
                    icon: const Icon(Icons.play_circle_outline_rounded),
                    onPressed: () => _watch(record),
                  ),
                ],
              ),
            ),
        ],
      );
    },
  );
}
