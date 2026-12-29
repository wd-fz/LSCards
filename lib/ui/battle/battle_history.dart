part of 'status.dart';

/// Cards are the identities visible at the time each journal line was made.
/// A subsequent reveal or conversion never rewrites an older portrait.
class BattleTrace {
  BattleTrace(this.turn, this.friendly, this.actor, this.start);
  final int turn;
  final bool friendly;
  final String actor;
  final JournalEntry start;
  final effects = <JournalEntry>[];
  int? fallenHq;

  static bool starts(JournalEntry line, BattleTrace group) =>
      switch (line.type) {
        EventType.retaliate =>
          group.start.type != EventType.attack ||
              group.start.event.source != line.event.target,
        EventType.attack ||
        EventType.order ||
        EventType.deploy ||
        EventType.reveal ||
        EventType.advance ||
        EventType.unmask ||
        EventType.fatigue => true,
        _ => false,
      };

  IconData get icon => switch (start.type) {
    EventType.attack || EventType.retaliate => Icons.gps_fixed,
    EventType.order => Icons.priority_high_rounded,
    EventType.reveal => Icons.question_mark_rounded,
    EventType.deploy => Icons.add_rounded,
    EventType.advance => Icons.keyboard_double_arrow_up,
    EventType.death => Icons.close_rounded,
    EventType.heal || EventType.buff => Icons.shield_outlined,
    EventType.unmask => Icons.visibility,
    _ => Icons.bolt,
  };

  String? get portrait => start.cards.firstOrNull;
  int? get sourceUid => switch (start.type) {
    EventType.order || EventType.reveal => null,
    EventType.damage ||
    EventType.heal ||
    EventType.buff ||
    EventType.trait ||
    EventType.pin ||
    EventType.immunity ||
    EventType.suppress => start.event.target,
    _ => start.event.source,
  };

  bool killed(int? uid) =>
      uid != null &&
      (uid == fallenHq ||
          effects.any(
            (line) => line.type == EventType.death && line.event.source == uid,
          ));

  /// A UID, rather than a print ID, distinguishes identical units hit by
  /// the same salvo. Return fire points back to the source portrait.
  Map<int, String> get targets {
    final ids = <int, String>{};
    for (final row in [start, ...effects]) {
      final id = row.type == EventType.death
          ? row.event.source
          : row.event.target;
      if (id == null || id == sourceUid || row.cards.isEmpty) continue;
      if (row == start && row.cards.length < 2) continue;
      if (row.type == EventType.reveal || row.type == EventType.convert) {
        continue;
      }
      ids.putIfAbsent(id, () => row.cards.last);
    }
    return ids;
  }

  int? loss(int? uid) {
    if (uid == null) return null;
    int? total;
    for (final row in [start, ...effects]) {
      if (row.type == EventType.damage && row.event.target == uid) {
        total = (total ?? 0) + (row.event.value ?? 0);
      }
    }
    return total;
  }
}

Future<void> showBattleHistory(BuildContext context, BattleJournal journal) =>
    showGeneralDialog<void>(
      context: context,
      barrierLabel: context.tr('close'),
      barrierDismissible: true,
      barrierColor: const Color(0x57000000),
      transitionDuration: const Duration(milliseconds: 170),
      transitionBuilder: (_, animation, _, child) => SlideTransition(
        position: Tween(
          begin: const Offset(-.3, 0),
          end: Offset.zero,
        ).animate(CurvedAnimation(parent: animation, curve: Curves.easeOut)),
        child: FadeTransition(opacity: animation, child: child),
      ),
      pageBuilder: (_, _, _) => SafeArea(
        child: Align(
          alignment: Alignment.centerLeft,
          child: _HistoryPanel(journal),
        ),
      ),
    );

class _HistoryPanel extends StatefulWidget {
  const _HistoryPanel(this.journal);
  final BattleJournal journal;

  @override
  State<_HistoryPanel> createState() => _HistoryPanelState();
}

class _HistoryPanelState extends State<_HistoryPanel> {
  BattleTrace? selected;

  @override
  Widget build(BuildContext context) => SizedBox(
    key: const ValueKey('history-panel'),
    width: 588,
    height: double.infinity,
    child: Material(
      elevation: 18,
      color: Stock.leather,
      child: Column(
        children: [
          Container(
            height: 48,
            padding: const EdgeInsets.only(left: 14),
            color: Stock.ink,
            child: Row(
              children: [
                const Icon(Icons.history, color: Stock.amber),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    context.tr('ui.battleHistory'),
                    style: heading(19),
                  ),
                ),
                IconButton(
                  key: const ValueKey('history-close'),
                  tooltip: context.tr('close'),
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: Tone.brass),
          Expanded(
            child: ListenableBuilder(
              listenable: widget.journal,
              builder: (context, _) {
                final history = widget.journal.history;
                if (history.isEmpty) {
                  return Center(child: Text(context.tr('battle.empty')));
                }
                final active = selected ?? history.last;
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(
                      width: MediaQuery.sizeOf(context).width < 400 ? 74 : 91,
                      child: ColoredBox(
                        color: Stock.black,
                        child: ListView.builder(
                          key: const ValueKey('history-strip'),
                          itemCount: history.length,
                          itemBuilder: (c, i) {
                            final index = history.length - 1 - i;
                            final group = history[index];
                            final current = group == active;
                            void select() {
                              if (mounted && selected != group) {
                                setState(() => selected = group);
                              }
                            }

                            final accent = group.friendly
                                ? Tone.mint
                                : Tone.red;
                            return Column(
                              children: [
                                if (i == 0 ||
                                    history[index + 1].turn != group.turn)
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 8,
                                    ),
                                    child: FittedBox(
                                      child: Text(
                                        c.tr('turn', group.turn),
                                        style: heading(12, color: Stock.trim),
                                      ),
                                    ),
                                  ),
                                Semantics(
                                  selected: current,
                                  label: '${group.actor}，${group.start.line}',
                                  child: InkWell(
                                    key: ValueKey('history-entry-$index'),
                                    onTap: select,
                                    onHover: (hover) {
                                      if (hover) select();
                                    },
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 7,
                                        vertical: 6,
                                      ),
                                      decoration: BoxDecoration(
                                        color: current
                                            ? const Color(0x443c8e74)
                                            : null,
                                        border: Border(
                                          left: BorderSide(
                                            width: 3,
                                            color: current
                                                ? Stock.amber
                                                : accent,
                                          ),
                                        ),
                                      ),
                                      child: AspectRatio(
                                        aspectRatio: 1.12,
                                        child: Stack(
                                          fit: StackFit.expand,
                                          children: [
                                            _HistoryArt(
                                              group.start.pack,
                                              group.portrait,
                                              back: group.start.hidden,
                                            ),
                                            Positioned.fill(
                                              child: DecoratedBox(
                                                decoration: BoxDecoration(
                                                  borderRadius: corners,
                                                  border: Border.all(
                                                    color: current
                                                        ? Stock.amber
                                                        : Stock.trim,
                                                    width: current ? 2 : 1,
                                                  ),
                                                ),
                                              ),
                                            ),
                                            Positioned(
                                              bottom: 1,
                                              right: 1,
                                              child: ColoredBox(
                                                color: Stock.black,
                                                child: Icon(
                                                  group.icon,
                                                  size: 20,
                                                  color: accent,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            );
                          },
                        ),
                      ),
                    ),
                    Expanded(
                      child: _TraceDetails(
                        key: ObjectKey(active),
                        trace: active,
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    ),
  );
}

class _HistoryArt extends StatelessWidget {
  const _HistoryArt(this.pack, this.id, {this.back = false});
  final KPack pack;
  final String? id;
  final bool back;

  @override
  Widget build(BuildContext context) {
    final key = id;
    if (key == null) {
      return back
          ? const CardBack(unit: true)
          : const Icon(Icons.bolt, color: Stock.trim);
    }
    final card = pack.rules[key];
    final look = pack.style(key);
    return ClipRRect(
      borderRadius: corners,
      child: CardArt(
        bytes: pack.files['assets/art/${look.art}'],
        look: look,
        kind: card.kind,
        printed: true,
        tint: factionColor(pack, card.faction),
      ),
    );
  }
}

class _TraceDetails extends StatelessWidget {
  const _TraceDetails({super.key, required this.trace});
  final BattleTrace trace;

  @override
  Widget build(BuildContext context) {
    final pack = trace.start.pack;
    final targets = trace.targets;
    Widget picture(String? id, int? uid, double w) {
      final loss = trace.loss(uid);
      return SizedBox(
        width: w,
        child: InkWell(
          onTap: id == null ? null : () => inspectCard(context, pack, id),
          child: Column(
            children: [
              SizedBox(
                height: w * .83,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    _HistoryArt(
                      pack,
                      id,
                      back: trace.start.hidden && id == null,
                    ),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: corners,
                        border: Border.all(color: Stock.trim, width: 1.5),
                      ),
                    ),
                    if (loss != null)
                      Center(
                        child: SizedBox(
                          width: w * .65,
                          height: w * .45,
                          child: DamageStamp(
                            hit: (
                              loss: loss,
                              lethal: trace.killed(uid),
                              uncertain: false,
                            ),
                            resolved: true,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              if (id != null)
                Padding(
                  padding: const EdgeInsets.only(top: 5),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(pack.name(id), style: heading(15)),
                  ),
                ),
            ],
          ),
        ),
      );
    }

    return ListView(
      key: const ValueKey('history-details'),
      padding: const EdgeInsets.all(12),
      children: [
        Text(
          '${context.tr('turn', trace.turn)}  ·  ${trace.actor}',
          style: heading(14, color: Tone.gold),
        ),
        const SizedBox(height: 8),
        Text(trace.start.line, style: heading(17)),
        const SizedBox(height: 14),
        LayoutBuilder(
          builder: (context, size) {
            final w = math.min(162.0, (size.maxWidth - 34) / 2);
            return Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                picture(trace.portrait, trace.sourceUid, w),
                if (targets.isNotEmpty) ...[
                  const SizedBox(
                    width: 34,
                    child: Icon(Icons.arrow_forward, color: Tone.gold),
                  ),
                  SizedBox(
                    width: w,
                    child: Wrap(
                      spacing: 5,
                      runSpacing: 6,
                      children: [
                        for (final e in targets.entries)
                          picture(
                            e.value,
                            e.key,
                            targets.length > 2 && w > 120 ? (w - 5) / 2 : w,
                          ),
                      ],
                    ),
                  ),
                ],
              ],
            );
          },
        ),
        if (trace.effects.isNotEmpty) ...[
          const SizedBox(height: 20),
          Text(
            context.tr('ui.historyEffects'),
            style: heading(14, color: Stock.trim),
          ),
          const Divider(color: Tone.brass),
          for (final e in trace.effects)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Text(
                e.line,
                style: TextStyle(
                  color: switch (e.type) {
                    EventType.damage || EventType.death => Tone.red,
                    EventType.heal || EventType.buff => Tone.mint,
                    _ => Stock.ivory,
                  },
                  fontSize: 15,
                  height: 1.3,
                ),
              ),
            ),
        ],
      ],
    );
  }
}
