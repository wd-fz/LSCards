part of 'effect_dialog.dart';

extension _ProgramControls on _EffectDialogState {
  FormulaField _formula(String field) => FormulaField(
    id: 'formula-$field',
    pack: widget.pack,
    label: context.tr(
      field == 'amount' && _type == EffectType.buff
          ? 'program.attackFrom'
          : 'program.$field',
    ),
    self: _piece,
    previous: widget.previous,
    target:
        _manual ||
        widget.trigger == Trigger.beforeAttack ||
        widget.trigger == Trigger.afterAttack,
    value: switch (field) {
      'defense' => _defenseFrom,
      'amount' => _amountFrom,
      'repeat' => _repeat,
      _ => _advanced.takeFrom,
    },
    changed: (f) => _change(() {
      switch (field) {
        case 'defense':
          _defenseFrom = f;
        case 'amount':
          _amountFrom = f;
        case 'repeat':
          _repeat = f;
        default:
          _advanced = Selector.fromJson({
            ..._advanced.toJson(),
            'takeFrom': f?.toJson(),
            'take': 0,
          });
      }
    }),
  );

  List<Widget> _passiveFields(BuildContext c) {
    final unit = widget.card.kind.isUnit;
    return [
      CatalogField<Passive>(
        id: 'effect-passive',
        label: c.tr('effect.passive'),
        value: _passive,
        options: Passive.values,
        section: (p) =>
            c.tr(p.hand ? 'program.section.pile' : 'program.section.formation'),
        enabled: (p) {
          if (p == Passive.research) return widget.card.kind == CardKind.order;
          if (p == Passive.autoDeploy || p == Passive.deployOnDraw) return unit;
          return p.hand ? widget.card.kind != CardKind.headquarters : _piece;
        },
        name: (p) => c.tr('passive.${p.name}'),
        onChanged: (p) => _change(() {
          _passive = p;
          _match = null;
          _amount = p == Passive.holdUntil ? handLimit : 1;
          _defense = p == Passive.combatBonus ? 2 : 0;
        }),
      ),
      if (_passive.hasAmount)
        StatField(
          id: 'effect-value',
          label: c.tr('program.value.${_passive.name}'),
          value: _amount,
          onChanged: (n) => _change(() => _amount = n),
        ),
      if (_passive == Passive.combatBonus || _passive == Passive.discount)
        StatField(
          id: 'effect-defense',
          label: c.tr(
            _passive == Passive.combatBonus
                ? 'program.high'
                : 'program.required',
          ),
          value: _defense,
          onChanged: (n) => _change(() => _defense = n),
        ),
      if (_passive.filtered)
        FilterField(
          id: 'effect-match',
          pack: widget.pack,
          value: _match,
          board: true,
          self: !_passive.hand,
          changed: (f) => _change(() => _match = f),
        ),
      Note(RuleText(c.tr, widget.pack.name).passiveText(_result)),
    ];
  }

  List<Widget> _options(BuildContext c) => [
    if (_copy)
      PickField<CopySource>(
        id: 'copy-source',
        label: c.tr('program.origin'),
        value: _origin,
        options: CopySource.values,
        name: (o) => c.tr('origin.${o.name}'),
        enabled: (o) => switch (o) {
          CopySource.self =>
            widget.card.kind != CardKind.headquarters &&
                (_type != EffectType.reinforce || widget.card.kind.isUnit),
          CopySource.chosen => _manual,
          _ => true,
        },
        onChanged: (o) => _change(() {
          _origin = o;
          _extra = [];
          if (o == CopySource.chosen && _target == Target.self) {
            _target = Target.manual;
          }
        }),
      ),
    if (_type == EffectType.modifyCards || _type == EffectType.discard)
      PickField<Zone>(
        id: 'effect-zone',
        label: c.tr('program.zone'),
        value: _zone,
        options: _type == EffectType.discard
            ? const [Zone.hand, Zone.deck]
            : Zone.values,
        name: (z) => c.tr('zone.${z.name}'),
        onChanged: (z) => _change(() => _zone = z),
      ),
    if (_type == EffectType.redeploy)
      PickField<Farewell>(
        id: 'effect-farewell',
        label: c.tr('program.farewell'),
        value: _farewell,
        options: Farewell.values,
        name: (v) => c.tr('farewell.${v.name}'),
        onChanged: (v) => _change(() => _farewell = v),
      ),
    if (_type == EffectType.discover)
      RuleNameField(
        pack: widget.pack,
        kind: RuleName.offer,
        id: 'discovery-key',
        value: _key,
        label: c.tr('program.discoverKey'),

        onChanged: (v) => _change(() => _key = v),
      ),
    if (_type.matchesCards)
      FilterField(
        id: 'effect-match',
        pack: widget.pack,
        value: _match,
        changed: (v) => _change(() => _match = v),
      ),
  ];

  List<Widget> _copyFields(BuildContext c) => [
    if (_type.deploys)
      PickField<Destination>(
        id: 'copy-destination',
        label: c.tr('program.destination'),
        value: _destination,
        options: Destination.values,
        name: (v) => c.tr('destination.${v.name}'),
        onChanged: (v) => _change(() => _destination = v),
      ),
    if (_type.adjustable)
      AdjustmentField(
        pack: widget.pack,
        value: _adjust,
        board: _type == EffectType.adjustUnit,
        required:
            _type == EffectType.modifyCards || _type == EffectType.adjustUnit,
        changed: (mod) => _change(() => _adjust = mod),
      ),
    if ((_type == EffectType.create || _type == EffectType.shuffleIn) &&
        _needsCard)
      ExpansionTile(
        tilePadding: EdgeInsets.zero,
        title: Text(
          c.tr(_type == EffectType.create ? 'program.pool' : 'program.extras'),
          style: heading(13),
        ),
        initiallyExpanded: _extra.isNotEmpty,
        children: [
          Wrap(
            spacing: 7,
            runSpacing: 6,
            children: [
              for (final (index, id) in _extra.indexed)
                InputChip(
                  label: Text(widget.pack.name(id)),
                  onDeleted: () => _change(() => _extra.removeAt(index)),
                ),
              if (_extra.length < 15)
                ActionChip(
                  key: const ValueKey('pool-add'),
                  avatar: const Icon(Icons.add, size: 17),
                  label: Text(c.tr('program.addCard')),
                  onPressed: () async {
                    final id = await pickConversionResult(
                      c,
                      widget.pack,
                      _candidates,
                      null,
                    );
                    if (c.mounted && id != null) _change(() => _extra.add(id));
                  },
                ),
            ],
          ),
        ],
      ),
    if (_type == EffectType.modifyCards || _type == EffectType.randomReward)
      ExpansionTile(
        tilePadding: EdgeInsets.zero,
        title: Text(
          c.tr(
            _type == EffectType.modifyCards
                ? 'program.traitSequence'
                : 'program.traitPool',
          ),
          style: heading(13),
        ),
        initiallyExpanded: _traits.isNotEmpty,
        children: [
          Wrap(
            spacing: 7,
            runSpacing: 6,
            children: [
              for (final (index, t) in _traits.indexed)
                InputChip(
                  label: Text('${index + 1} · ${c.tr('trait.${t.name}')}'),
                  onDeleted: () => _change(() => _traits.removeAt(index)),
                ),
            ],
          ),
          gutter,
          if (_traits.length < 16)
            PickField<Trait?>(
              id: 'pool-trait',
              label: c.tr('program.addTrait'),
              value: null,
              placeholder: c.tr('program.addTrait'),
              options: Trait.values
                  .where(
                    (t) =>
                        !t.runtimeOnly &&
                        t != Trait.cooperation &&
                        t != Trait.resistance,
                  )
                  .toList(),
              name: (t) => c.tr('trait.${t!.name}'),
              onChanged: (t) => _change(() => _traits.add(t!)),
            ),
        ],
      ),
  ];

  List<Widget> _targetFields(BuildContext c) {
    void write(String key, Object? value) => _change(() {
      _advanced = Selector.fromJson({..._advanced.toJson(), key: value});
    });
    return [
      FilterField(
        id: 'target-more',
        label: c.tr('program.more'),
        pack: widget.pack,
        value: _advanced.where,
        board: true,
        self: _piece && _target != Target.manual,
        compact: true,
        changed: (f) => write('where', f?.toJson()),
      ),
      if (_target == Target.manual) ...[
        if (widget.card.kind.isUnit)
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            key: const ValueKey('target-optional'),
            value: _advanced.allowEmpty,
            title: Text(c.tr('program.allowEmpty')),
            onChanged: (v) => write('allowEmpty', v),
          ),
        if (!_type.singleTarget)
          PickField<int>(
            id: 'target-radius',
            label: c.tr('program.radius'),
            value: _advanced.radius,
            options: List.generate(laneSize, (i) => i),
            name: (n) =>
                n == 0 ? c.tr('target.manual') : c.tr('desc.radius', n),
            onChanged: (n) => write('radius', n),
          ),
      ],
      if (_target.supportsRange)
        ExpansionTile(
          key: ValueKey('range-${_target.name}'),
          tilePadding: EdgeInsets.zero,
          title: Text(c.tr('program.range'), style: heading(14)),
          initiallyExpanded: _advanced.hasRange,
          children: [
            Pair(
              StatField(
                id: 'target-skip',
                label: c.tr('program.skip'),
                value: _advanced.skip,
                onChanged: (n) => write('skip', n),
              ),
              _takeField(c, write),
            ),
            if (_advanced.takeFrom == null) ...[gutter, _formula('take')],
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              key: const ValueKey('target-shuffle'),
              dense: true,
              value: _advanced.shuffled,
              title: Text(c.tr('desc.targetShuffle')),
              onChanged: (v) => write('shuffled', v),
            ),
            if (widget.previous)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                key: const ValueKey('target-union'),
                dense: true,
                value: _advanced.union,
                title: Text(c.tr('desc.targetUnion')),
                onChanged: (v) => write('union', v),
              ),
          ],
        ),
    ];
  }

  Widget _takeField(BuildContext c, void Function(String, Object?) write) =>
      _advanced.takeFrom != null
      ? _formula('take')
      : StatField(
          id: 'target-take',
          label: c.tr('program.limit'),
          value: _advanced.take,
          onChanged: (n) => write('take', n),
        );
}
