part of 'abilities.dart';

/// Add a whole pattern in one undo step. Its component triggers, conditions
/// and effects remain editable with the same controls as simple cards.
Future<List<Ability>?> _patterns(
  BuildContext context,
  KPack pack,
  CardDef card,
) {
  final unit = card.kind.isUnit;
  final allowChoice =
      card.kind != CardKind.counter &&
      card.kind != CardKind.headquarters &&
      card.maneuver == null &&
      !card.choosesHand &&
      !card.abilities.any(
        (a) => a.branch == Branch.choice || a.branch == Branch.random,
      );
  final trigger = switch (card.kind) {
    CardKind.counter => Trigger.enemyPlay,
    CardKind.headquarters => Trigger.turnStart,
    _ => Trigger.deploy,
  };
  final reusable = pack.rules.cards.values.where(
    (c) =>
        c.id != card.id &&
        c.kind == card.kind &&
        c.abilities.any((a) => a.advanced),
  );
  final candidates = pack.rules.cards.values.where(
    (c) => c.kind != CardKind.headquarters && c.id != card.id,
  );
  return showDialog<List<Ability>>(
    context: context,
    builder: (c) {
      Widget pattern(String key, IconData icon, List<Ability> result) =>
          ListTile(
            key: ValueKey('pattern-$key'),
            leading: Icon(icon, color: Tone.gold),
            title: Text(c.tr('advanced.$key')),
            subtitle: Text(c.tr('advanced.${key}Hint')),
            enabled: result.length + card.abilities.length <= 16,
            onTap: () => Navigator.pop(c, result),
          );
      return SimpleDialog(
        insetPadding: const EdgeInsets.all(12),
        title: Text(c.tr('advanced.title'), style: heading(18)),
        children: [
          if (allowChoice) ...[
            pattern(
              'choice',
              Icons.alt_route,
              AdvancedRules.tactics(Branch.choice, unit: unit),
            ),
            if (candidates.length >= 2)
              pattern(
                'generate',
                Icons.style_outlined,
                AdvancedRules.supply(candidates.take(3).map((e) => e.id)),
              ),
            pattern(
              'random',
              Icons.shuffle,
              AdvancedRules.tactics(Branch.random, unit: unit),
            ),
          ],
          if (unit)
            pattern(
              'formation',
              Icons.group_outlined,
              AdvancedRules.formation(c.tr('advanced.company')),
            ),
          pattern(
            'accumulate',
            Icons.add_chart,
            AdvancedRules.accumulate(c.tr('advanced.store'), trigger),
          ),
          pattern('new', Icons.add, [
            Ability(trigger, [
              const Effect(EffectType.draw),
            ], skill: c.tr('advanced.default')),
          ]),
          if (reusable.isNotEmpty)
            ListTile(
              key: const ValueKey('pattern-reuse'),
              leading: const Icon(Icons.copy, color: Tone.gold),
              title: Text(c.tr('advanced.reuse')),
              subtitle: Text(c.tr('advanced.reuseHint')),
              onTap: () async {
                final id = await pickConversionResult(c, pack, reusable, null);
                if (id != null && c.mounted) {
                  Navigator.pop(c, [
                    for (final a in pack.rules[id].abilities)
                      Ability.fromJson(a.toJson()),
                  ]);
                }
              },
            ),
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: Text(c.tr('cancel')),
          ),
        ],
      );
    },
  );
}

Future<Ability?> _editBranch(
  BuildContext context,
  Ability ability,
  CardDef card,
) {
  var skill = ability.skill;
  var branch = ability.branch;
  return showDialog<Ability>(
    context: context,
    builder: (c) => StatefulBuilder(
      builder: (c, update) => BlockDialog(
        title: c.tr('advanced.configure'),
        fields: [
          BoundText(
            id: 'branch-skill',
            label: c.tr('advanced.skill'),
            value: skill,
            maxLength: 20,
            onChanged: (v) => update(() => skill = v),
          ),
          PickField<Branch>(
            id: 'branch-mode',
            label: c.tr('advanced.mode'),
            value: branch,
            options: Branch.values,
            name: (b) => c.tr('branch.${b.name}'),
            enabled: (b) =>
                b == Branch.sequence ||
                b == Branch.fallback ||
                ability.trigger == Trigger.deploy &&
                    card.maneuver == null &&
                    card.kind != CardKind.headquarters,
            onChanged: (b) => update(() => branch = b),
          ),
          Note(c.tr('advanced.help.${branch.name}')),
        ],
        onApply: skill.trim().isNotEmpty && !CardLinter.validLabel(skill.trim())
            ? null
            : () => Navigator.pop(
                c,
                ability.copyWith(branch: branch, skill: skill.trim()),
              ),
      ),
    ),
  );
}

class _SpecialRule extends StatelessWidget {
  const _SpecialRule(this.pack, this.draft, this.onChanged);
  final KPack pack;
  final CardDraft draft;
  final ValueChanged<CardDraft> onChanged;

  @override
  Widget build(BuildContext context) {
    final rule = draft.card.maneuver!;
    final parts = AdvancedRules.expand(rule);
    final deps = rule.dependencies;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Tone.ground,
        borderRadius: corners,
        border: Border.all(color: Tone.stroke),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            context.tr('advanced.special', rule.name),
            style: heading(15, color: Tone.gold),
          ),
          if (draft.text.isNotEmpty) Text(draft.text),
          if (deps.isNotEmpty)
            Note(
              context.tr(
                'advanced.dependencies',
                deps.map(pack.name).join('、'),
              ),
            ),
          Note(context.tr('advanced.fixed')),
          if (parts != null)
            OutlinedButton.icon(
              key: const ValueKey('special-expand'),
              onPressed: () =>
                  onChanged(AdvancedRules.replaceSpecial(draft, parts)),
              icon: const Icon(Icons.account_tree_outlined),
              label: Text(context.tr('advanced.expand')),
            ),
          TextButton(
            key: const ValueKey('special-remove'),
            onPressed: () async {
              if (await ask(
                    context,
                    context.tr('advanced.detach'),
                    context.tr('advanced.remove'),
                  ) &&
                  context.mounted) {
                onChanged(AdvancedRules.replaceSpecial(draft, []));
              }
            },
            child: Text(context.tr('advanced.detach')),
          ),
        ],
      ),
    );
  }
}
