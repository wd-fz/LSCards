part of 'rule_lab.dart';

extension _LabReports on _LabState {
  Widget _panel(List<Widget> children) => Container(
    padding: const EdgeInsets.all(12),
    decoration: const BoxDecoration(color: Tone.ground, borderRadius: corners),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    ),
  );

  Widget _line(String value, {Color color = Tone.secondary}) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 2),
    child: Text(
      value,
      style: TextStyle(fontSize: 13, height: 1.45, color: color),
    ),
  );

  Widget _reports() {
    final step = lab.last;
    if (step == null) {
      return _panel([
        Text(
          lab.pack.name(widget.testId),
          style: heading(17, color: Tone.gold),
        ),
        const SizedBox(height: 5),
        _line(context.tr('lab.hint')),
        _line(context.tr('lab.note')),
      ]);
    }
    final before = step.before;
    final detail = _detail(before, step.action);
    final seat = before.active;
    final lines = describeEvents(
      context,
      lab.pack,
      lab.engine.view(before, seat),
      lab.engine.view(step.result.state, seat),
      step.result.events,
      whoIs: side,
    );
    final words = RuleText(context.tr, lab.pack.name);
    return _panel([
      Text(
        context.tr('lab.last', before.revision + 1),
        style: heading(14, color: Tone.mint),
      ),
      const SizedBox(height: 4),
      Text(
        [
          side(seat),
          _action(before, step.action),
          if (detail.isNotEmpty) detail,
        ].join(' · '),
        key: const ValueKey('lab-recent'),
        style: heading(15),
      ),
      if (!step.result.accepted)
        _line(context.tr('lab.aborted'), color: Tone.red),
      const Divider(height: 18),
      Text(context.tr('lab.trace'), style: heading(14, color: Tone.gold)),
      if (step.trace.isEmpty) _line(context.tr('lab.idle')),
      _Pages<RuleTrace>(
        key: ObjectKey(step.trace),
        entries: step.trace,
        builder: (row) => _trace(row, words),
      ),
      if (lines.isNotEmpty) ...[
        const Divider(height: 18),
        Text(context.tr('lab.events'), style: heading(14, color: Tone.gold)),
        _Pages<String>(
          key: ObjectKey(step.result),
          entries: lines,
          builder: (s) => _line(s),
        ),
      ],
    ]);
  }

  Widget _trace(RuleTrace row, RuleText words) {
    final header = [
      lab.pack.name(row.card),
      if (row.script case final s?)
        '${s.event} · ${s.line}:${s.column}'
      else ...[
        context.tr('trigger.${row.trigger.name}'),
        context.tr('lab.ability', row.ability),
      ],
      if (row.skill.isNotEmpty) row.skill,
      if (row.step > 0) context.tr('lab.step', row.step),
      if (row.field != null) context.tr('lab.input.${row.field!.name}'),
    ].join(' · ');
    final code = row.script;
    final canLocate =
        widget.locate != null &&
        code != null &&
        code.keyword == widget.scriptKeyword &&
        (code.keyword.isNotEmpty ||
            RuleBook.printId(row.card) == widget.testId);
    final detail = switch (row.stage) {
      RuleStage.script when code?.operation == 'error' =>
        switch (code!.display) {
          'script.zero' => '运算失败，除数为 0',
          'script.loop' => '循环超过 64 次',
          'script.calls' => '函数调用层数超限',
          'budget.steps' => '本次操作超出执行步数',
          'budget.depth' => '连锁触发层数超限',
          _ => '执行中止 · ${code.display}',
        },
      RuleStage.script => '${row.script!.operation}  →  ${row.script!.display}',
      RuleStage.waiting => context.tr('lab.waiting'),
      RuleStage.limited => context.tr('lab.limited'),
      RuleStage.condition => context.tr('lab.condition'),
      RuleStage.checked =>
        '${context.tr(row.passed! ? 'lab.checked' : 'lab.unchecked')} · ${words.condition(row.check!)}',
      RuleStage.zero => context.tr('lab.zero'),
      RuleStage.measured =>
        '${words.formula(row.formula!)}  ·  ${context.tr('lab.values', row.input, row.value)}',
      RuleStage.resolved => words.effect(row.effect!),
    };
    final names = row.targets
        .map((t) => '${lab.pack.name(t.card)} #${t.uid}')
        .join('、');
    final empty =
        (row.stage == RuleStage.resolved &&
            row.effect!.type.boardEffect &&
            row.effect!.type != EffectType.convert) ||
        (row.stage == RuleStage.waiting && row.granted);
    return Container(
      margin: const EdgeInsets.only(top: 9),
      padding: const EdgeInsets.only(left: 9),
      decoration: const BoxDecoration(
        border: Border(left: BorderSide(color: Tone.stroke, width: 2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (canLocate)
            InkWell(
              onTap: () {
                widget.locate!(code.offset);
                Navigator.pop(context);
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    Flexible(
                      child: Text(
                        header,
                        style: const TextStyle(fontSize: 12, color: Tone.cyan),
                      ),
                    ),
                    const SizedBox(width: 5),
                    const Tooltip(
                      message: '跳到此行',
                      child: Icon(
                        Icons.open_in_new,
                        size: 14,
                        color: Tone.cyan,
                      ),
                    ),
                  ],
                ),
              ),
            )
          else
            Text(header, style: const TextStyle(fontSize: 12, color: Tone.dim)),
          _line(
            detail,
            color: switch (row.stage) {
              RuleStage.script =>
                row.script!.operation == 'error' ? Tone.red : Tone.mint,
              RuleStage.measured => Tone.mint,
              RuleStage.checked => row.passed! ? Tone.mint : Tone.gold,
              RuleStage.zero ||
              RuleStage.condition ||
              RuleStage.limited => Tone.gold,
              _ => Tone.paper,
            },
          ),
          if (names.isNotEmpty)
            _line('→ $names', color: Tone.cyan)
          else if (empty)
            _line(context.tr('lab.none'), color: Tone.gold),
        ],
      ),
    );
  }

  Widget _board() {
    final s = lab.state;
    final view = lab.engine.view(s, s.active);
    List<Widget> team(Side owner) {
      final player = s.player(owner);
      final units = s.pieces.where((p) => p.owner == owner).toList()
        ..sort(
          (a, b) => a.lane == b.lane
              ? a.slot.compareTo(b.slot)
              : a.lane.index.compareTo(b.lane.index),
        );
      final hq = units
          .where((u) => lab.pack.rules[u.cardId].kind == CardKind.headquarters)
          .firstOrNull;
      return [
        Text(
          side(owner),
          style: heading(15, color: owner == Side.a ? Tone.mint : Tone.red),
        ),
        _line(
          context.tr(
            'lab.summary',
            hq?.health ?? 0,
            player.credits,
            player.capacity,
          ),
          color: Tone.paper,
        ),
        _line(
          context.tr(
            'lab.piles',
            player.hand.length,
            player.deck.length,
            player.discard.length,
          ),
        ),
        if (player.count('casualties') > 0)
          _line("${context.tr('lab.lost')} · ${player.count('casualties')}"),
        for (final m in player.customMarks.entries)
          _line('${m.key} × ${m.value}', color: Tone.gold),
        for (final key in player.campaign.keys)
          if (lab.pack.rules.schedules[key] case final pair?)
            _line(
              '${context.tr('lab.pending')} · ${lab.pack.name(pair.$1.id)} · ${context.tr('trigger.${pair.$2.trigger.name}')} × ${player.count(key)}',
              color: Tone.gold,
            ),
        const SizedBox(height: 4),
        for (final (i, id) in player.hand.indexed) ...[
          _line(
            '${context.tr('lab.card', i + 1)} · ${lab.pack.name(id)}  ${owner == s.active && i < view.hand.length ? lab.pack.rules[view.hand[i]].cost : lab.pack.rules[id].cost}K',
          ),
          if (owner == s.active)
            if (explainCard(view, lab.pack.rules, i) case final reason?)
              _line(
                '  ↳ ${context.tr('ui.${reason.code}', reason.amount)}',
                color: Tone.gold,
              ),
        ],
        for (final card in player.secrets)
          _line('${context.tr('lab.armed')} · ${lab.pack.name(card)}'),
        for (final p in units)
          if (p != hq) ...[
            _line(
              '${context.tr('lane.${p.lane.name}')} ${p.slot + 1} · ${unit(s, p.uid)}   ${p.attack}/${p.health}',
              color: Tone.paper,
            ),
            for (final binding in p.keywordLevels.entries)
              if (lab.pack.rules.keywords[binding.key] case final k?)
                _line('  ↳ ${k.label(binding.value)}', color: Tone.mint),
            for (final m in p.marks.entries)
              if (m.key.startsWith('mod:'))
                _line(
                  '  ↳ ${m.key.substring(4)} × ${m.value}',
                  color: Tone.gold,
                )
              else if (lab.pack.rules.schedules[m.key] case final pair?)
                _line(
                  '  ↳ ${lab.pack.name(pair.$1.id)} × ${m.value}',
                  color: Tone.gold,
                ),
          ],
      ];
    }

    return _panel([
      Text(context.tr('lab.before'), style: heading(16)),
      const SizedBox(height: 10),
      ...team(s.active),
      const Divider(height: 20),
      ...team(s.active.other),
    ]);
  }
}

/// Keep even a long chain of repeated actions quick to inspect on the web.
class _Pages<T> extends StatefulWidget {
  const _Pages({super.key, required this.entries, required this.builder});
  final List<T> entries;
  final Widget Function(T entry) builder;
  @override
  State<_Pages<T>> createState() => _PageState<T>();
}

class _PageState<T> extends State<_Pages<T>> {
  var page = 0;
  static const length = 16;
  @override
  Widget build(BuildContext context) {
    final pages = (widget.entries.length / length).ceil();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final item in widget.entries.skip(page * length).take(length))
          widget.builder(item),
        if (pages > 1)
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconButton(
                onPressed: page > 0 ? () => setState(() => page--) : null,
                icon: const Icon(Icons.chevron_left),
              ),
              Text('${page + 1} / $pages'),
              IconButton(
                onPressed: page + 1 < pages
                    ? () => setState(() => page++)
                    : null,
                icon: const Icon(Icons.chevron_right),
              ),
            ],
          ),
      ],
    );
  }
}
