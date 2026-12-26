import 'package:material_ui/material_ui.dart';

import '../../core/core.dart';
import '../../pack/kpack.dart';
import '../style.dart';
import '../words.dart';
import 'controls.dart';

Future<Effect?> editEffect(
  BuildContext context,
  KPack pack, {
  Effect? effect,
  required CardDef card,
  required Trigger trigger,
}) => showDialog<Effect>(
  context: context,
  builder: (_) =>
      _EffectDialog(pack: pack, card: card, trigger: trigger, initial: effect),
);

class _EffectDialog extends StatefulWidget {
  const _EffectDialog({
    required this.initial,
    required this.pack,
    required this.card,
    required this.trigger,
  });
  final Effect? initial;
  final KPack pack;
  final CardDef card;
  final Trigger trigger;
  @override
  State<_EffectDialog> createState() => _EffectDialogState();
}

class _EffectDialogState extends State<_EffectDialog> {
  late final _tokens = {
    for (final c in widget.pack.rules.cards.values)
      if (c.token && c.id != widget.card.id) c.id,
    if (widget.card.token) widget.card.id,
  }.toList();
  late EffectType _type = widget.initial?.type ?? EffectType.damage;
  late Target _target = widget.initial?.selector.target ?? Target.enemyHq;
  late Allegiance _side = widget.initial?.selector.side ?? Allegiance.any;
  late CardKind? _kind = widget.initial?.selector.kind;
  late Trait? _filter = widget.initial?.selector.trait;
  late bool _hq = widget.initial?.selector.includeHq ?? false;
  late Trait _trait = widget.initial?.trait ?? Trait.blitz;
  late int _amount = widget.initial?.amount ?? 1;
  late int _defense = widget.initial?.defense ?? 0;
  late String? _token = widget.initial?.token ?? _tokens.firstOrNull;
  bool get _manual =>
      widget.trigger == Trigger.deploy &&
      !widget.card.token &&
      widget.card.kind != CardKind.headquarters;

  bool get _traitAction =>
      _type == EffectType.grant || _type == EffectType.remove;
  bool get _sideAction =>
      _type == EffectType.draw ||
      _type == EffectType.credits ||
      _type == EffectType.summon;
  bool get _selectGroup => const {
    Target.allAllies,
    Target.allEnemies,
    Target.adjacent,
    Target.randomAlly,
    Target.randomEnemy,
    Target.manual,
  }.contains(_target);

  void _choose(EffectType type) {
    if (_type == type) return;
    setState(() {
      _type = type;
      _target = switch (type) {
        EffectType.damage => Target.enemyHq,
        EffectType.heal => Target.ownHq,
        EffectType.link ||
        EffectType.immunity ||
        EffectType.buff ||
        EffectType.grant ||
        EffectType.remove ||
        EffectType.pin ||
        EffectType.retreat ||
        EffectType.suppress ||
        EffectType.control ||
        EffectType.recall => Target.manual,
        _ => Target.self,
      };
      _side = switch (type) {
        EffectType.link ||
        EffectType.immunity ||
        EffectType.grant ||
        EffectType.buff => Allegiance.ally,
        EffectType.pin ||
        EffectType.retreat ||
        EffectType.suppress ||
        EffectType.recall ||
        EffectType.control ||
        EffectType.remove => Allegiance.enemy,
        _ => Allegiance.any,
      };
      if (_target == Target.manual && !_manual) {
        _target = _side == Allegiance.ally
            ? Target.randomAlly
            : Target.randomEnemy;
      }
      _hq = false;
      _amount = 1;
      _defense = 0;
      _kind = null;
      _filter = null;
    });
  }

  void _save() {
    if (_type == EffectType.cancel) {
      Navigator.pop(context, const Effect(EffectType.cancel));
      return;
    }
    Navigator.pop(
      context,
      Effect(
        _type,
        selector: Selector(
          _target,
          side: _side,
          kind: _kind,
          trait: _filter,
          includeHq: _hq,
        ),
        amount: _amount,
        defense: _type == EffectType.buff ? _defense : 0,
        trait: _traitAction ? _trait : null,
        token: _type == EffectType.summon ? _token : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final amount =
        _sideAction ||
        _type == EffectType.link ||
        _type == EffectType.damage ||
        _type == EffectType.heal ||
        _type == EffectType.grant && _trait == Trait.armor;
    return BlockDialog(
      title: context.tr(
        widget.initial == null ? 'editor.addEffect' : 'editor.effect',
      ),
      onApply: _save,
      fields: [
        PickField<EffectType>(
          id: 'effect-type',
          label: context.tr('editor.effect'),
          options: EffectType.values,
          enabled: (type) => switch (type) {
            EffectType.cancel => widget.trigger.isReaction,
            EffectType.link => _manual && widget.card.kind.isUnit,
            EffectType.summon => _tokens.isNotEmpty,
            _ => true,
          },
          value: _type,
          name: (t) => context.tr('effect.${t.name}'),
          onChanged: _choose,
        ),
        if (_type != EffectType.cancel) ...[
          if (_type == EffectType.intel) ...[
            PickField<int>(
              id: 'effect-intel',
              label: context.tr('editor.value'),
              options: const [1, 2, 3],
              value: _amount,
              name: (n) => '$n',
              onChanged: (n) => setState(() => _amount = n),
            ),
            Note(context.tr('help.intel')),
          ] else if (_type == EffectType.link)
            Note(context.tr('editor.linkHelp'))
          else
            PickField<Target>(
              id: 'target-type',
              label: context.tr('editor.target'),
              options: _type == EffectType.control
                  ? const [
                      Target.manual,
                      Target.source,
                      Target.randomEnemy,
                      Target.allEnemies,
                    ]
                  : Target.values,
              value: _target,
              enabled: (target) => target != Target.manual || _manual,
              name: (t) => t == Target.self && _sideAction
                  ? context.tr('side.ally')
                  : context.tr('target.${t.name}'),
              onChanged: (v) => setState(() {
                _target = v;
                _side = _type == EffectType.control
                    ? Allegiance.enemy
                    : Allegiance.any;
                _filter = null;
                _kind = null;
                _hq = false;
              }),
            ),
          if (_target == Target.manual && _type != EffectType.link)
            Note(context.tr('editor.manualHelp')),
          if (_traitAction)
            PickField<Trait>(
              id: 'effect-trait',
              label: context.tr('editor.trait'),
              options: Trait.values
                  .where((t) => t != Trait.cooperation)
                  .toList(),
              value: _trait,
              name: (t) => context.tr('trait.${t.name}'),
              onChanged: (t) => setState(() => _trait = t),
            ),
          if (_type == EffectType.summon)
            PickField<String?>(
              id: 'effect-token',
              label: context.tr('editor.tokenName'),
              options: _tokens,
              value: _token,
              name: (t) => widget.pack.name(t!),
              placeholder: context.tr('editor.noToken'),
              onChanged: (v) => setState(() => _token = v),
            ),
          if (amount)
            StatField(
              id: 'effect-value',
              label: context.tr(
                _type == EffectType.credits
                    ? 'editor.delta'
                    : _type == EffectType.link
                    ? 'editor.attack'
                    : _type == EffectType.grant
                    ? 'editor.armor'
                    : 'editor.value',
              ),
              value: _amount,
              signed: _type == EffectType.credits,
              onChanged: (v) => setState(() => _amount = v),
            ),
          if (_type == EffectType.buff)
            Pair(
              StatField(
                id: 'effect-value',
                label: context.tr('editor.attackDelta'),
                signed: true,
                value: _amount,
                onChanged: (v) => setState(() => _amount = v),
              ),
              StatField(
                id: 'effect-defense',
                label: context.tr('editor.defenseDelta'),
                signed: true,
                value: _defense,
                onChanged: (v) => setState(() => _defense = v),
              ),
            ),
          if (_type != EffectType.link &&
              (_selectGroup ||
                  _target == Target.source ||
                  _filter != null ||
                  _kind != null ||
                  _side != Allegiance.any))
            ExpansionTile(
              key: ValueKey('target-filters-${_target.name}'),
              initiallyExpanded:
                  _target == Target.manual ||
                  _filter != null ||
                  _kind != null ||
                  _side != Allegiance.any ||
                  _hq,
              tilePadding: EdgeInsets.zero,
              childrenPadding: const EdgeInsets.fromLTRB(2, 5, 2, 8),
              title: Text(
                context.tr('editor.targetFilter'),
                style: heading(14),
              ),
              children: [
                if (_type != EffectType.control)
                  PickField<Allegiance>(
                    id: 'target-side',
                    label: context.tr('editor.side'),
                    value: _side,
                    options: Allegiance.values,
                    name: (s) => context.tr('side.${s.name}'),
                    onChanged: (s) => setState(() => _side = s),
                  ),
                gutter,
                Pair(
                  PickField<CardKind?>(
                    id: 'target-kind',
                    label: context.tr('editor.kind'),
                    value: _kind,
                    options: [
                      null,
                      if (_type != EffectType.control) CardKind.headquarters,
                      ...CardKind.values.where((k) => k.isUnit),
                    ],
                    name: (k) => context.tr(
                      k == null ? 'editor.optional' : 'kind.${k.name}',
                    ),
                    onChanged: (k) => setState(() {
                      _kind = k;
                      if (k == CardKind.headquarters) _hq = true;
                    }),
                  ),
                  PickField<Trait?>(
                    id: 'target-trait',
                    label: context.tr('editor.trait'),
                    value: _filter,
                    options: [null, ...Trait.values],
                    name: (t) => context.tr(
                      t == null ? 'editor.optional' : 'trait.${t.name}',
                    ),
                    onChanged: (t) => setState(() => _filter = t),
                  ),
                ),
                if (_selectGroup && _type != EffectType.control)
                  CheckboxListTile(
                    key: const ValueKey('include-hq'),
                    contentPadding: EdgeInsets.zero,
                    title: Text(context.tr('editor.includeHq')),
                    value: _hq,
                    onChanged: (v) => setState(() => _hq = v!),
                  ),
              ],
            ),
        ],
      ],
    );
  }
}

class BlockDialog extends StatelessWidget {
  const BlockDialog({
    super.key,
    required this.title,
    required this.fields,
    required this.onApply,
  });
  final String title;
  final List<Widget> fields;
  final VoidCallback onApply;
  @override
  Widget build(BuildContext context) => Dialog(
    insetPadding: const EdgeInsets.symmetric(vertical: 14, horizontal: 14),
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 475),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 4),
            child: Text(title, style: heading(18)),
          ),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(18, 16, 18, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final field in fields) ...[field, gutter],
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 12),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: Text(context.tr('cancel')),
                ),
                const SizedBox(width: 12),
                FilledButton(
                  key: const ValueKey('apply-block'),
                  onPressed: onApply,
                  child: Text(context.tr('editor.apply')),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}
