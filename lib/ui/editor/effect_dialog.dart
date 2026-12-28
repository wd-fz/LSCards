import 'package:material_ui/material_ui.dart';

import '../../core/core.dart';
import '../../pack/kpack.dart';
import '../style.dart';
import '../words.dart';
import '../../pack/description.dart';
import 'program_fields.dart';
import 'controls.dart';
import 'rule_names.dart';
import 'conversion_picker.dart';

part 'program_effect.dart';

Future<Effect?> editEffect(
  BuildContext context,
  KPack pack, {
  Effect? effect,
  required CardDef card,
  required Trigger trigger,
  bool previous = false,
  bool granted = false,
}) => showDialog<Effect>(
  context: context,
  builder: (_) => _EffectDialog(
    pack: pack,
    card: card,
    trigger: trigger,
    initial: effect,
    previous: previous,
    granted: granted,
  ),
);

class _EffectDialog extends StatefulWidget {
  const _EffectDialog({
    required this.initial,
    required this.pack,
    required this.card,
    required this.trigger,
    required this.previous,
    required this.granted,
  });
  final Effect? initial;
  final bool previous, granted;
  final KPack pack;
  final CardDef card;
  final Trigger trigger;
  @override
  State<_EffectDialog> createState() => _EffectDialogState();
}

class _EffectDialogState extends State<_EffectDialog> {
  late final _tokens = {
    for (final c in widget.pack.rules.cards.values)
      if (c.token && c.kind.isUnit && c.id != widget.card.id) c.id,
    if (widget.card.token && widget.card.kind.isUnit) widget.card.id,
  }.toList();
  late EffectType _type =
      widget.initial?.type ??
      switch (widget.trigger) {
        Trigger.passive => EffectType.passive,
        Trigger.beforeHqHurt => EffectType.redirect,
        _ => EffectType.damage,
      };
  late Formula? _amountFrom = widget.initial?.amountFrom,
      _defenseFrom = widget.initial?.defenseFrom,
      _repeat = widget.initial?.repeat;
  late CardFilter? _match = widget.initial?.match;
  late Adjustment? _adjust = widget.initial?.adjust;
  late Zone _zone = widget.initial?.zone ?? Zone.hand;
  late Destination _destination =
      widget.initial?.destination ?? Destination.support;
  late CopySource _origin = widget.initial?.origin ?? CopySource.specified;
  late Farewell _farewell = widget.initial?.farewell ?? Farewell.none;
  late List<String> _extra = [...?widget.initial?.extra];
  late List<Trait> _traits = [...?widget.initial?.traits];
  late Selector _advanced = widget.initial?.selector ?? Selector(_target);
  late Passive _passive =
      widget.initial?.passive ??
      (widget.card.kind.isUnit
          ? Passive.incomingLimit
          : widget.card.kind == CardKind.headquarters
          ? Passive.incomingLimit
          : Passive.visible);
  bool get _isPassive => _type == EffectType.passive;
  bool get _isRedirect => _type == EffectType.redirect;
  bool get _copy => _type.copyOrigin;
  bool get _needsCard =>
      _convert ||
      _copy && _origin == CopySource.specified ||
      _type == EffectType.redeploy;
  bool get _piece =>
      widget.granted ||
      widget.card.kind.isUnit ||
      widget.card.kind == CardKind.headquarters;
  bool get _repeatable =>
      !_isPassive &&
      !_isRedirect &&
      !_convert &&
      !const {
        EffectType.link,
        EffectType.cancel,
        EffectType.intel,
        EffectType.discover,
        EffectType.victory,
      }.contains(_type);
  late Target _target =
      widget.initial?.selector.target ??
      (_isPassive || _isRedirect ? Target.self : Target.enemyHq);
  late Allegiance _side = widget.initial?.selector.side ?? Allegiance.any;
  late CardKind? _kind = widget.initial?.selector.kind;
  late Lane? _lane = widget.initial?.selector.lane;
  late int? _cap = widget.initial?.selector.maxAttack;
  bool get _sweep => const {
    EffectType.barrage,
    EffectType.destroy,
    EffectType.erase,
    EffectType.topDeck,
    EffectType.redeploy,
  }.contains(_type);
  bool get _promote => _type == EffectType.promote;
  late Trait? _filter = widget.initial?.selector.trait;
  late bool _hq = widget.initial?.selector.includeHq ?? false;
  late Trait _trait = widget.initial?.trait ?? Trait.blitz;
  late int _amount = widget.initial?.amount ?? 1;
  late int _defense = widget.initial?.defense ?? 0;
  late String? _token = widget.initial?.type == EffectType.summon
      ? widget.initial?.token
      : _tokens.firstOrNull;
  late ConvertScope _scope = widget.initial?.scope ?? ConvertScope.unit;
  late String _key = widget.initial?.key ?? '';
  late String? _into = widget.initial?.type != EffectType.summon
      ? widget.initial?.token
      : null;
  bool get _convert => _type == EffectType.convert;

  Iterable<CardDef> get _candidates sync* {
    for (final card in [
      widget.card,
      ...widget.pack.rules.cards.values.where((c) => c.id != widget.card.id),
    ]) {
      if (card.kind == CardKind.headquarters ||
          (_convert && _scope.board ||
                  _type == EffectType.reinforce ||
                  _type == EffectType.redeploy) &&
              !card.kind.isUnit) {
        continue;
      }
      yield card;
    }
  }

  void _setScope(ConvertScope scope) {
    _scope = scope;
    _lane = null;
    _cap = null;
    _amount = 1;
    _kind = null;
    _filter = null;
    _hq = false;
    _target = !scope.board
        ? Target.self
        : _manual
        ? Target.manual
        : widget.card.kind.isUnit
        ? Target.self
        : Target.randomEnemy;
    _side = !scope.board
        ? Allegiance.ally
        : _target == Target.manual
        ? Allegiance.enemy
        : Allegiance.any;
    if (!_candidates.any((c) => c.id == _into)) _into = null;
  }

  Future<void> _pickResult() async {
    final choice = await pickConversionResult(
      context,
      widget.pack,
      _candidates,
      _into,
    );
    if (mounted && choice != null) setState(() => _into = choice);
  }

  bool get _manual =>
      widget.trigger == Trigger.deploy &&
      (!widget.card.token || widget.card.kind == CardKind.order) &&
      widget.card.kind != CardKind.headquarters;

  bool get _traitAction =>
      _type == EffectType.grant || _type == EffectType.remove;
  bool get _sideAction => _type.playerEffect;
  bool get _selectGroup => const {
    Target.all,
    Target.previous,
    Target.matching,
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
      _amountFrom = null;
      _defenseFrom = null;
      _repeat = null;
      _match = null;
      _adjust = null;
      _origin = CopySource.specified;
      _zone = Zone.hand;
      _destination = Destination.support;
      _extra = [];
      _traits = [];
      _farewell = Farewell.none;
      _into = null;
      _key = '';
      _advanced = const Selector(Target.self);
      _target = switch (type) {
        EffectType.damage ||
        EffectType.destroyCapacity ||
        EffectType.skipTurn => Target.enemyHq,
        EffectType.fight ||
        EffectType.remember => _manual ? Target.manual : Target.randomEnemy,
        EffectType.duplicate ||
        EffectType.erase ||
        EffectType.volley ||
        EffectType.split ||
        EffectType.distribute ||
        EffectType.redeploy ||
        EffectType.topDeck => Target.allEnemies,
        EffectType.triggerResistance ||
        EffectType.select ||
        EffectType.adjustUnit ||
        EffectType.scaleOperation ||
        EffectType.quickAction ||
        EffectType.randomReward => Target.allAllies,
        EffectType.setAttack ||
        EffectType.setDefense ||
        EffectType.setOperation ||
        EffectType.protect ||
        EffectType.pieceMark => _piece ? Target.self : Target.randomAlly,
        EffectType.barrage || EffectType.destroy => Target.allEnemies,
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
        EffectType.fight ||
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
      _lane = null;
      _cap = null;
      _defense = _promote ? 5 : 0;
      if (_promote) _amount = 4;
      if (type == EffectType.quickAction) _amount = 0;
      if (type == EffectType.discover) _amount = 3;
      if (type == EffectType.scaleOperation) _amount = 2;
      if (type == EffectType.randomReward) {
        _traits = [Trait.blitz, Trait.guard, Trait.ambush];
        _defense = 1;
      }
      if (type == EffectType.adjustUnit) _adjust = const Adjustment(attack: 1);
      if (type == EffectType.modifyCards) _adjust = const Adjustment(cost: -1);
      _kind = null;
      _filter = null;
      if (_convert) _setScope(ConvertScope.unit);
    });
  }

  Selector get _selector => Selector(
    _target,
    side: _side,
    kind: _kind,
    trait: _filter,
    includeHq: _hq,
    lane: _lane,
    maxAttack: _cap,
    where: _advanced.where,
    radius: _advanced.radius,
    allowEmpty: _advanced.allowEmpty,
    skip: _advanced.skip,
    take: _advanced.take,
    takeFrom: _advanced.takeFrom,
    shuffled: _advanced.shuffled,
    union: _advanced.union,
  );
  Effect get _result => Effect(
    _type,
    selector: _selector,
    amount: _amount,
    defense: _defense,
    trait: _traitAction ? _trait : null,
    key: _type.usesKey || _type == EffectType.discover ? _key.trim() : '',
    token: _type == EffectType.summon
        ? _token
        : _needsCard
        ? _into
        : null,
    scope: _convert ? _scope : ConvertScope.unit,
    amountFrom: _amountFrom,
    defenseFrom: _defenseFrom,
    repeat: _repeat,
    match: _match,
    adjust: _adjust,
    passive: _isPassive ? _passive : null,
    zone: _zone,
    destination: _destination,
    origin: _origin,
    farewell: _farewell,
    extra: List.unmodifiable(_extra),
    traits: List.unmodifiable(_traits),
  );

  void _save() => Navigator.pop(context, _result);

  @override
  Widget build(BuildContext context) {
    final amount =
        _convert && _scope.counted ||
        _type.hasFormula && _type != EffectType.buff ||
        _type == EffectType.grant && _trait.stacked ||
        _type == EffectType.discover ||
        _type == EffectType.quickAction;
    final words = RuleText(context.tr, widget.pack.name);
    final valid =
        !(_needsCard && !_candidates.any((c) => c.id == _into) ||
            _type.usesKey && !CardLinter.validLabel(_key.trim()) ||
            _type == EffectType.mark && _amount == 0 ||
            _type == EffectType.randomReward && _traits.isEmpty);
    return BlockDialog(
      title: context.tr(
        widget.initial == null ? 'editor.addEffect' : 'editor.effect',
      ),
      width: 540,
      summary: words.effect(_result),
      onApply: valid ? _save : null,
      fields: [
        if (!_isPassive && !_isRedirect)
          CatalogField<EffectType>(
            section: (t) => effectSection(context, t),
            id: 'effect-type',
            label: context.tr('editor.effect'),
            options: EffectType.values,
            enabled: (type) => switch (type) {
              EffectType.cancel => widget.trigger.isReaction,
              EffectType.redirect => widget.trigger == Trigger.beforeHqHurt,
              EffectType.passive => widget.trigger == Trigger.passive,
              EffectType.remember ||
              EffectType.eraseRemembered ||
              EffectType.fight => widget.card.kind.isUnit,
              EffectType.discover =>
                widget.card.kind == CardKind.order && _manual,
              EffectType.promote =>
                widget.card.kind.isUnit && widget.trigger != Trigger.death,
              EffectType.link => _manual && widget.card.kind.isUnit,
              EffectType.summon => _tokens.isNotEmpty,
              _ => true,
            },
            value: _type,
            name: (t) => context.tr('effect.${t.name}'),
            onChanged: _choose,
          ),
        if (_isPassive)
          ..._passiveFields(context)
        else if (_isRedirect)
          Note(context.tr('desc.effect.redirect'))
        else if (_type != EffectType.cancel) ...[
          ..._options(context),
          if (_convert) ...[
            PickField<ConvertScope>(
              id: 'convert-scope',
              label: context.tr('editor.convertScope'),
              options: ConvertScope.values,
              enabled: (s) => s != ConvertScope.chosenHand || _manual,
              value: _scope,
              name: (s) => context.tr('convert.${s.name}'),
              onChanged: (s) => setState(() => _setScope(s)),
            ),
          ],
          if (_type.usesKey) ...[
            RuleNameField(
              pack: widget.pack,
              kind: _type == EffectType.mark
                  ? RuleName.counter
                  : _type == EffectType.pieceMark
                  ? RuleName.unit
                  : RuleName.memory,
              id: 'effect-key',
              label: context.tr(
                _type == EffectType.mark
                    ? 'advanced.mark'
                    : _type == EffectType.pieceMark
                    ? 'names.unit'
                    : 'names.memory',
              ),
              value: _key,

              onChanged: (v) => setState(() => _key = v),
            ),
            Note(
              context.tr(
                _type == EffectType.mark
                    ? 'advanced.markHint'
                    : _type == EffectType.pieceMark
                    ? 'names.unitHint'
                    : 'names.memoryHint',
              ),
            ),
          ],
          if (_needsCard) ...[
            ListTile(
              key: const ValueKey('convert-into'),
              contentPadding: EdgeInsets.zero,
              title: Text(
                context.tr(!_convert ? 'advanced.into' : 'editor.convertInto'),
              ),
              subtitle: Text(
                _into == null
                    ? context.tr('editor.convertSearch')
                    : widget.pack.name(_into!),
              ),
              trailing: const Icon(Icons.search),
              onTap: _pickResult,
            ),
          ],
          ..._copyFields(context),
          if (_convert && !_scope.board) ...[
            if (_scope != ConvertScope.chosenHand)
              PickField<Allegiance>(
                id: 'convert-side',
                label: context.tr('editor.side'),
                options: const [Allegiance.ally, Allegiance.enemy],
                value: _side == Allegiance.enemy ? _side : Allegiance.ally,
                name: (s) => context.tr('side.${s.name}'),
                onChanged: (s) => setState(() => _side = s),
              ),
          ] else if (_type == EffectType.intel) ...[
            PickField<int>(
              id: 'effect-intel',
              label: context.tr('editor.value'),
              options: const [1, 2, 3],
              value: _amount,
              name: (n) => '$n',
              onChanged: (n) => setState(() => _amount = n),
            ),
            Note(context.tr('help.intel')),
          ] else if (_promote)
            Note(context.tr('help.veteran'))
          else if (_type == EffectType.link)
            Note(context.tr('editor.linkHelp'))
          else if (_type != EffectType.eraseRemembered)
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
              enabled: (target) =>
                  (target != Target.manual || _manual) &&
                  (target != Target.previous || widget.previous) &&
                  (target != Target.matching || _manual) &&
                  (!_type.singleTarget ||
                      const {
                        Target.manual,
                        Target.source,
                        Target.randomAlly,
                        Target.randomEnemy,
                        Target.ownHq,
                        Target.enemyHq,
                      }.contains(target)) &&
                  (!(_convert || _sweep) ||
                      (target != Target.enemyHq &&
                          target != Target.ownHq &&
                          (widget.card.kind.isUnit ||
                              target != Target.self &&
                                  target != Target.adjacent))),
              name: (t) => t == Target.self && _sideAction
                  ? context.tr('side.ally')
                  : context.tr('target.${t.name}'),
              onChanged: (v) => setState(() {
                _target = v;
                _advanced = Selector(v);
                _lane = null;
                _cap = null;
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
                  .where((t) => t != Trait.cooperation && !t.runtimeOnly)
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
          if (_type.addsSlots) Note(context.tr('editor.slotHelp')),
          if (_type == EffectType.destroyCapacity)
            Note(context.tr('editor.destroySlotHelp')),
          if (amount && _amountFrom == null)
            StatField(
              id: 'effect-value',
              label: context.tr(
                _type == EffectType.credits
                    ? 'editor.delta'
                    : _type == EffectType.link
                    ? 'editor.attack'
                    : _type == EffectType.grant
                    ? (_trait == Trait.resistance
                          ? 'editor.resistance'
                          : 'editor.armor')
                    : 'editor.value',
              ),
              value: _amount,
              signed: const {
                EffectType.credits,
                EffectType.mark,
                EffectType.pieceMark,
                EffectType.income,
                EffectType.nextCredits,
              }.contains(_type),
              onChanged: (v) => setState(() => _amount = v),
            ),
          if (_type == EffectType.buff ||
              _promote ||
              _type == EffectType.randomReward)
            Pair(
              _amountFrom != null
                  ? _formula('amount')
                  : StatField(
                      id: 'effect-value',
                      label: context.tr(
                        _promote ? 'editor.attack' : 'editor.attackDelta',
                      ),
                      signed: !_promote,
                      value: _amount,
                      onChanged: (v) => setState(() => _amount = v),
                    ),
              _defenseFrom != null
                  ? _formula('defense')
                  : StatField(
                      id: 'effect-defense',
                      label: context.tr(
                        _promote ? 'editor.health' : 'editor.defenseDelta',
                      ),
                      signed: !_promote,
                      value: _defense,
                      onChanged: (v) => setState(() => _defense = v),
                    ),
            ),
          if (_type.hasFormula && _amountFrom == null ||
              _type.hasFormula && _type != EffectType.buff)
            _formula('amount'),
          if (_type == EffectType.buff && _defenseFrom == null)
            _formula('defense'),
          if (_type == EffectType.scaleOperation)
            StatField(
              id: 'effect-defense',
              label: context.tr('program.minimum'),
              value: _defense,
              onChanged: (v) => setState(() => _defense = v),
            ),
          if (_type != EffectType.link &&
              (!_convert || _scope.board) &&
              (_selectGroup ||
                  _target == Target.source ||
                  _filter != null ||
                  _kind != null ||
                  _side != Allegiance.any))
            ExpansionTile(
              key: ValueKey('target-filters-${_target.name}'),
              initiallyExpanded:
                  _target == Target.manual ||
                  _sweep ||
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
                      if (_type != EffectType.control && !_convert && !_sweep)
                        CardKind.headquarters,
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
                if (_selectGroup) ...[
                  gutter,
                  Pair(
                    PickField<Lane?>(
                      id: 'target-lane',
                      label: context.tr('editor.lane'),
                      value: _lane,
                      options: [null, ...Lane.values],
                      name: (lane) => context.tr(
                        lane == null ? 'editor.optional' : 'lane.${lane.name}',
                      ),
                      onChanged: (v) => setState(() => _lane = v),
                    ),
                    PickField<int?>(
                      id: 'target-cap',
                      label: context.tr('editor.maxAttack'),
                      value: _cap,
                      options: [
                        null,
                        ...List.generate(31, (i) => i),
                        if ((_cap ?? 0) > 30) _cap,
                      ],
                      name: (n) =>
                          n == null ? context.tr('editor.optional') : '≤ $n',
                      onChanged: (v) => setState(() => _cap = v),
                    ),
                  ),
                ],
                if (_selectGroup &&
                    _type != EffectType.control &&
                    !_convert &&
                    !_sweep)
                  CheckboxListTile(
                    key: const ValueKey('include-hq'),
                    contentPadding: EdgeInsets.zero,
                    title: Text(context.tr('editor.includeHq')),
                    value: _hq,
                    onChanged: (v) => setState(() => _hq = v!),
                  ),
              ],
            ),
          if ((_selectGroup || _target == Target.source) &&
              (!_convert || _scope.board) &&
              _type != EffectType.link)
            ..._targetFields(context),
          if (_repeatable) _formula('repeat'),
        ],
      ],
    );
  }

  void _change(VoidCallback action) => setState(action);
}
