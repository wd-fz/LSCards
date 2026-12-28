import 'package:material_ui/material_ui.dart';

import '../../core/core.dart';
import '../../pack/description.dart';
import '../../pack/linter.dart';
import '../style.dart';
import '../words.dart';
import 'controls.dart';
import 'effect_dialog.dart';

Future<Check?> _check(BuildContext context, [Check? check]) =>
    showDialog<Check>(
      context: context,
      builder: (_) => _CheckDialog(
        check:
            check ?? const Check(Predicate.frontline, side: Allegiance.enemy),
      ),
    );

class _CheckDialog extends StatefulWidget {
  const _CheckDialog({required this.check});
  final Check check;
  @override
  State<_CheckDialog> createState() => _CheckDialogState();
}

class _CheckDialogState extends State<_CheckDialog> {
  late Predicate _test = widget.check.test;
  late Compare _compare = widget.check.compare;
  late Allegiance _side = widget.check.side;
  late CardKind _kind = widget.check.kind ?? CardKind.infantry;
  late Trait _trait = widget.check.trait ?? Trait.guard;
  late int _value = widget.check.value;
  late String _key = widget.check.key;
  bool get _named => _test == Predicate.marks || _test == Predicate.namedUnits;
  bool get _oneSide =>
      _named ||
      _test == Predicate.capacity ||
      _test == Predicate.handSize ||
      _test == Predicate.hqHealth;
  bool get _number =>
      _test == Predicate.unitCount ||
      _oneSide ||
      _test == Predicate.knownCards ||
      _test == Predicate.health;
  bool get _team =>
      _test == Predicate.unitCount || _oneSide || _test == Predicate.frontline;
  @override
  Widget build(BuildContext context) => BlockDialog(
    title: context.tr('editor.check'),
    onApply: _named && !CardLinter.validLabel(_key.trim())
        ? null
        : () => Navigator.pop(
            context,
            Check(
              _test,
              key: _named ? _key.trim() : '',
              side: _team ? _side : Allegiance.ally,
              compare: _number ? _compare : Compare.atLeast,
              value: _number ? _value : 1,
              kind: _test == Predicate.kind ? _kind : null,
              trait: _test == Predicate.trait ? _trait : null,
            ),
          ),
    fields: [
      PickField<Predicate>(
        id: 'predicate',
        label: context.tr('editor.condition'),
        value: _test,
        options: Predicate.values,
        name: (t) => context.tr('predicate.${t.name}'),
        onChanged: (t) => setState(() {
          _test = t;
          if (t == Predicate.knownCards) _value = _value.clamp(0, handLimit);
          if (_oneSide && _side == Allegiance.any) {
            _side = Allegiance.ally;
          }
        }),
      ),
      if (_named)
        BoundText(
          id: 'check-key',
          label: context.tr(
            _test == Predicate.marks ? 'advanced.mark' : 'advanced.skill',
          ),
          value: _key,
          maxLength: 20,
          onChanged: (v) => setState(() => _key = v),
        ),
      if (_team)
        PickField<Allegiance>(
          id: 'check-side',
          label: context.tr('editor.side'),
          value: _side,
          options: _oneSide
              ? [Allegiance.ally, Allegiance.enemy]
              : Allegiance.values,
          name: (s) => context.tr(
            s == Allegiance.any && _test == Predicate.frontline
                ? 'side.free'
                : 'side.${s.name}',
          ),
          onChanged: (s) => setState(() => _side = s),
        ),
      if (_number)
        Pair(
          PickField<Compare>(
            id: 'check-compare',
            label: context.tr('editor.compare'),
            value: _compare,
            options: Compare.values,
            name: (v) => context.tr('compare.${v.name}'),
            onChanged: (v) => setState(() => _compare = v),
          ),
          _test == Predicate.knownCards
              ? PickField<int>(
                  id: 'check-value',
                  label: context.tr('editor.value'),
                  options: [for (var n = 0; n <= handLimit; n++) n],
                  value: _value,
                  name: (n) => '$n',
                  onChanged: (v) => setState(() => _value = v),
                )
              : StatField(
                  id: 'check-value',
                  label: context.tr('editor.value'),
                  value: _value,
                  onChanged: (v) => setState(() => _value = v),
                ),
        ),
      if (_test == Predicate.kind)
        PickField<CardKind>(
          id: 'check-kind',
          label: context.tr('editor.kind'),
          value: _kind,
          options: CardKind.values,
          name: (k) => context.tr('kind.${k.name}'),
          onChanged: (k) => setState(() => _kind = k),
        ),
      if (_test == Predicate.trait)
        PickField<Trait>(
          id: 'check-trait',
          label: context.tr('editor.trait'),
          value: _trait,
          options: Trait.values,
          name: (t) => context.tr('trait.${t.name}'),
          onChanged: (t) => setState(() => _trait = t),
        ),
    ],
  );
}

class ConditionTree extends StatelessWidget {
  const ConditionTree({
    super.key,
    required this.path,
    required this.condition,
    required this.words,
    required this.onChanged,
    this.depth = 0,
  });
  final String path;
  final Condition? condition;
  final RuleText words;
  final ValueChanged<Condition?> onChanged;
  final int depth;

  @override
  Widget build(BuildContext context) {
    final node = condition;
    if (node == null) {
      return Wrap(
        spacing: 6,
        runSpacing: 4,
        children: [
          TextButton.icon(
            key: ValueKey('add-check-$path'),
            onPressed: () async {
              final value = await _check(context);
              if (value != null && context.mounted) {
                onChanged(Group(Junction.all, [value]));
              }
            },
            icon: const Icon(Icons.add, size: 17),
            label: Text(context.tr('editor.addCheck')),
          ),
          TextButton.icon(
            key: ValueKey('add-group-$path'),
            icon: const Icon(Icons.account_tree_outlined, size: 17),
            onPressed: () => onChanged(
              Group(Junction.all, [
                const Check(Predicate.frontline, side: Allegiance.enemy),
              ]),
            ),
            label: Text(context.tr('editor.addGroup')),
          ),
        ],
      );
    }
    if (node is Check) {
      return Material(
        borderRadius: corners,
        color: Tone.high,
        child: Row(
          children: [
            Expanded(
              child: InkWell(
                key: ValueKey('check-$path'),
                onTap: () async {
                  final value = await _check(context, node);
                  if (value != null && context.mounted) onChanged(value);
                },
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(8, 10, 4, 10),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.edit_outlined,
                        size: 14,
                        color: Tone.secondary,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          words.condition(node),
                          style: const TextStyle(fontSize: 13),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (depth == 0)
              _icon(
                context,
                'add-group',
                Icons.account_tree_outlined,
                'editor.group',
                () => onChanged(Group(Junction.all, [node])),
              ),
            if (depth < 9)
              _icon(
                context,
                'not',
                Icons.not_interested_outlined,
                'editor.invert',
                () => onChanged(Group(Junction.not, [node])),
              ),
            _icon(
              context,
              'remove',
              Icons.close,
              'editor.delete',
              () => onChanged(null),
            ),
          ],
        ),
      );
    }
    final group = node as Group;
    final children = group.children;
    final canAdd =
        depth < 9 &&
        children.length < 16 &&
        (group.join != Junction.not || children.isEmpty);
    void append(Condition item) =>
        onChanged(Group(group.join, [...children, item]));
    final ink = switch (group.join) {
      Junction.all => Tone.mint,
      Junction.any => Tone.cyan,
      Junction.not => Tone.red,
    };
    return Container(
      padding: EdgeInsets.only(left: depth > 3 ? 2 : 7, top: 6, bottom: 4),
      decoration: BoxDecoration(
        border: Border(left: BorderSide(width: 2, color: ink)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: PickField<Junction>(
                  id: 'join-$path',
                  label: context.tr('editor.group'),
                  value: group.join,
                  options: Junction.values,
                  name: (j) => context.tr('join.${j.name}'),
                  onChanged: (j) {
                    if (j == group.join) return;
                    if (j == Junction.not && children.length > 1) {
                      onChanged(Group(j, [group]));
                    } else {
                      onChanged(Group(j, children));
                    }
                  },
                ),
              ),
              if (group.join == Junction.not && children.length == 1)
                _icon(
                  context,
                  'unnot',
                  Icons.undo,
                  'editor.notFilter',
                  () => onChanged(children.first),
                ),
              _icon(
                context,
                'remove',
                Icons.close,
                'editor.delete',
                () => onChanged(null),
              ),
            ],
          ),
          for (final (i, child) in children.indexed)
            Padding(
              padding: const EdgeInsets.only(top: 7),
              child: ConditionTree(
                path: '$path-$i',
                condition: child,
                words: words,
                depth: depth + 1,
                onChanged: (value) {
                  final next = children.toList();
                  if (value == null) {
                    next.removeAt(i);
                  } else {
                    next[i] = value;
                  }
                  onChanged(next.isEmpty ? null : Group(group.join, next));
                },
              ),
            ),
          if (canAdd)
            Wrap(
              spacing: 3,
              children: [
                TextButton.icon(
                  key: ValueKey('add-check-$path'),
                  onPressed: () async {
                    final value = await _check(context);
                    if (value != null && context.mounted) append(value);
                  },
                  icon: const Icon(Icons.add, size: 16),
                  label: Text(
                    context.tr('editor.check'),
                    style: const TextStyle(fontSize: 13),
                  ),
                ),
                if (depth < 8)
                  TextButton.icon(
                    key: ValueKey('add-subgroup-$path'),
                    onPressed: () => append(
                      Group(Junction.any, [const Check(Predicate.unitCount)]),
                    ),
                    icon: const Icon(Icons.account_tree_outlined, size: 16),
                    label: Text(
                      context.tr('editor.group'),
                      style: const TextStyle(fontSize: 13),
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _icon(
    BuildContext context,
    String id,
    IconData icon,
    String title,
    VoidCallback tap,
  ) => IconButton(
    key: ValueKey('$id-$path'),
    tooltip: context.tr(title),
    padding: EdgeInsets.zero,
    constraints: const BoxConstraints.tightFor(width: 32, height: 38),
    style: IconButton.styleFrom(
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    ),
    onPressed: tap,
    icon: Icon(icon, size: 17),
  );
}
