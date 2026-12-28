import 'package:material_ui/material_ui.dart';

import '../../core/core.dart';
import '../../pack/description.dart';
import '../../pack/kpack.dart';
import '../../state/rule_lab.dart';
import '../../state/sandbox.dart';
import '../../state/session.dart';
import '../battle/screen.dart';
import '../battle/status.dart';
import '../style.dart';
import '../words.dart';
import 'controls.dart';
import 'conversion_picker.dart';
import 'program_fields.dart';

part 'lab_setup.dart';
part 'lab_reports.dart';

class RuleLabDialog extends StatefulWidget {
  const RuleLabDialog({
    super.key,
    required this.source,
    required this.testId,
    required this.board,
    required this.fallback,
    this.onConfigure,
    this.locate,
    this.scriptKeyword = '',
  });
  final KPack source, fallback;
  final ValueChanged<TrialSetup>? onConfigure;
  final String testId, scriptKeyword;
  final ValueChanged<int>? locate;
  final TrialBoard board;
  @override
  State<RuleLabDialog> createState() => _LabState();
}

class _LabState extends State<RuleLabDialog> {
  late RuleLab lab = RuleLab(widget.board);
  late List<List<GameAction>> choices = lab.choices;
  var group = 0, index = 0;
  final scroll = ScrollController();
  final notebook = ScrollController();
  @override
  void dispose() {
    scroll.dispose();
    notebook.dispose();
    super.dispose();
  }

  void _update(VoidCallback change) {
    setState(() {
      change();
      choices = lab.choices;
      group = 0;
      index = 0;
    });
    for (final c in [scroll, notebook]) {
      if (c.hasClients) c.jumpTo(0);
    }
  }

  Future<void> _configure() async {
    final next = await _editSetup(
      context,
      widget.source,
      widget.testId,
      lab.board.state,
      lab.board.setup,
    );
    if (next == null || !mounted) return;
    try {
      final board = trialBoard(
        widget.source,
        widget.testId,
        widget.fallback,
        setup: next,
      );
      _update(() => lab = RuleLab(board));
      widget.onConfigure?.call(next);
    } on FormatException {
      notice(context, context.tr('lab.failed'));
    }
  }

  String side(Side seat) =>
      context.tr(seat == Side.a ? 'side.ally' : 'side.enemy');
  String unit(MatchState state, int uid) =>
      '${lab.pack.name(state.piece(uid)!.cardId)} #$uid';

  String _action(MatchState state, GameAction a) {
    final player = state.player(state.active);
    return switch (a) {
      Play(:final index) => context.tr(
        'lab.play',
        '${index + 1} · ${lab.pack.name(player.hand[index])}',
      ),
      Advance(:final unit) => context.tr('lab.move', this.unit(state, unit)),
      Attack(:final unit) => context.tr('lab.attack', this.unit(state, unit)),
      CallReserve() => context.tr('battle.reserve'),
      _ => context.tr('endTurn'),
    };
  }

  String _detail(MatchState state, GameAction action) {
    final hand = state.player(state.active).hand;
    final parts = <String>[];
    switch (action) {
      case Play(:final slot, :final target, :final option, :final handTarget):
        if (slot != null) parts.add(context.tr('lab.face', slot + 1));
        if (target != null) {
          parts.add(context.tr('lab.hit', unit(state, target)));
        }
        if (handTarget != null) {
          parts.add(
            context.tr(
              'lab.card',
              '${handTarget + 1} · ${lab.pack.name(hand[handTarget])}',
            ),
          );
        }
        if (option != null) {
          final def = lab.pack.rules[hand[action.index]];
          final choice = def.options[option];
          final label = choice == null
              ? (def.maneuver == Maneuver.sabreChoice
                    ? context.tr('play.$option')
                    : lab.pack.name(option))
              : choice.skill.isNotEmpty
              ? choice.skill
              : context.tr(
                  'advanced.option',
                  def.options.keys.toList().indexOf(option) + 1,
                );
          parts.add(context.tr('lab.cardChoice', label));
        }
      case Advance(:final slot):
        parts.add(context.tr('lab.face', slot + 1));
      case Attack(:final target):
        parts.add(context.tr('lab.hit', unit(state, target)));
      default:
        break;
    }
    return parts.join(' · ');
  }

  Widget _toolbar() {
    final s = lab.state;
    final selected = choices.isEmpty ? null : choices[group][index];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  s.winner == null
                      ? context.tr('lab.running', s.turn, side(s.active))
                      : context.tr('lab.finish', side(s.winner!)),
                  style: heading(16, color: Tone.mint),
                ),
              ),
            ),
            IconButton(
              key: const ValueKey('lab-undo'),
              tooltip: context.tr('lab.undo'),
              icon: const Icon(Icons.undo),
              onPressed: lab.canUndo ? () => _update(lab.undo) : null,
            ),
            IconButton(
              key: const ValueKey('lab-redo'),
              tooltip: context.tr('editor.redo'),
              icon: const Icon(Icons.redo),
              onPressed: lab.canRedo ? () => _update(lab.redo) : null,
            ),
            IconButton(
              key: const ValueKey('lab-reset'),
              tooltip: context.tr('lab.reset'),
              icon: const Icon(Icons.restart_alt),
              onPressed: lab.canReset ? () => _update(lab.reset) : null,
            ),
          ],
        ),
        if (selected != null) ...[
          const SizedBox(height: 6),
          PickField<int>(
            id: 'lab-action',
            label: context.tr('lab.select'),
            value: group,
            options: List.generate(choices.length, (i) => i),
            name: (n) => _action(s, choices[n].first),
            onChanged: (v) => setState(() {
              group = v;
              index = 0;
            }),
          ),
          if (choices[group].length > 1) ...[
            gutter,
            PickField<int>(
              id: 'lab-variant',
              label: context.tr('lab.variant'),
              value: index,
              options: List.generate(choices[group].length, (i) => i),
              name: (n) => _detail(s, choices[group][n]),
              onChanged: (v) => setState(() => index = v),
            ),
          ] else if (_detail(s, selected).isNotEmpty)
            Text(_detail(s, selected)),
        ],
        if (s.phase != Phase.finished) ...[
          const SizedBox(height: 10),
          Row(
            children: [
              if (selected != null) ...[
                Expanded(
                  child: FilledButton(
                    key: const ValueKey('lab-run'),
                    onPressed: () => _update(() => lab.perform(selected)),
                    child: Text(context.tr('lab.run')),
                  ),
                ),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: OutlinedButton(
                  key: const ValueKey('lab-end'),
                  onPressed: () => _update(() => lab.perform(const EndTurn())),
                  child: Text(context.tr('endTurn')),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) => Dialog(
    insetPadding: const EdgeInsets.all(10),
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 980, maxHeight: 740),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 4, 4, 4),
            child: Row(
              children: [
                const Icon(Icons.science_outlined, color: Tone.gold, size: 20),
                const SizedBox(width: 7),
                Expanded(
                  child: Text(
                    context.tr('lab.title'),
                    style: heading(17),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                IconButton(
                  key: const ValueKey('lab-settings'),
                  onPressed: _configure,
                  tooltip: context.tr('lab.setup'),
                  icon: const Icon(Icons.tune),
                ),
                IconButton(
                  key: const ValueKey('lab-close'),
                  onPressed: () => Navigator.pop(context),
                  tooltip: context.tr('cancel'),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: LayoutBuilder(
              builder: (c, box) {
                final wide = box.maxWidth >= 710;
                final report = _reports();
                final left = ListView(
                  key: const ValueKey('lab-column'),
                  controller: scroll,
                  padding: const EdgeInsets.fromLTRB(14, 4, 14, 14),
                  children: [
                    _toolbar(),
                    gutter,
                    if (!wide) ...[report, gutter],
                    _board(),
                    if (lab.state.phase != Phase.finished) ...[
                      gutter,
                      OutlinedButton.icon(
                        key: const ValueKey('lab-play'),
                        icon: const Icon(Icons.sports_esports),
                        onPressed: () => push<bool>(
                          context,
                          BattleScreen(
                            session: PlaySession.sandbox(lab.pack, lab.state),
                            pack: lab.pack,
                          ),
                        ),
                        label: Text(context.tr('lab.battle')),
                      ),
                    ],
                  ],
                );
                if (!wide) return left;
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(flex: 5, child: left),
                    const VerticalDivider(width: 1),
                    Expanded(
                      flex: 6,
                      child: SingleChildScrollView(
                        controller: notebook,
                        padding: const EdgeInsets.all(16),
                        child: report,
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
