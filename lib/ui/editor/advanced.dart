part of 'abilities.dart';

/// Each addition is a single undo operation. The chosen rule tree, not a
/// template reference, is stored on the new card.
Future<List<Ability>?> _patterns(
  BuildContext context,
  KPack pack,
  CardDef card,
) => showDialog<List<Ability>>(
  context: context,
  builder: (_) => _PatternLibrary(pack, card),
);

Future<Ability?> _editBranch(
  BuildContext context,
  Ability ability,
  CardDef card,
  KPack pack,
) {
  var skill = ability.skill;
  var branch = ability.branch;
  var limit = ability.limit;
  var uses = ability.uses;
  var stackLimit = ability.stackLimit;
  var lifetime = ability.lifetime;
  var timing = ability.trigger;
  var recipient = ability.bearer ?? const Selector(Target.allAllies);
  final order = card.kind == CardKind.order;
  final passive = timing == Trigger.passive;
  return showDialog<Ability>(
    context: context,
    builder: (c) => StatefulBuilder(
      builder: (c, update) {
        final persistent = lifetime != Lifetime.instant;
        final validName =
            CardLinter.validLabel(skill.trim()) ||
            skill.trim().isEmpty && limit != RepeatLimit.shared;
        final validUses = limit == RepeatLimit.none || uses >= 1 && uses <= 24;
        return BlockDialog(
          title: c.tr('advanced.configure'),
          width: 525,
          fields: [
            RuleNameField(
              pack: pack,
              kind: RuleName.skill,
              id: 'branch-skill',
              label: c.tr('advanced.skill'),
              value: skill,

              onChanged: (v) => update(() => skill = v),
            ),
            if (order && !passive)
              PickField<Lifetime>(
                id: 'lifetime',
                label: c.tr('program.duration'),
                value: lifetime,
                options: Lifetime.values,
                name: (v) => c.tr('lifetime.${v.name}'),
                onChanged: (v) => update(() {
                  lifetime = v;
                  if (!CardLinter.allowsTrigger(
                    card.kind,
                    timing,
                    lifetime: v,
                  )) {
                    timing = switch (v) {
                      Lifetime.granted => Trigger.death,
                      Lifetime.instant => Trigger.deploy,
                      Lifetime.turn => Trigger.turnEnd,
                      _ => Trigger.turnStart,
                    };
                  }
                  if (v != Lifetime.instant) {
                    branch = Branch.sequence;
                    limit = RepeatLimit.none;
                  }
                }),
              ),
            if (persistent) ...[
              PickField<int>(
                id: 'stack-limit',
                label: c.tr('program.stackLimit'),
                value: stackLimit,
                options: List.generate(24, (i) => i + 1),
                name: (v) => '$v',
                onChanged: (v) => update(() => stackLimit = v),
              ),
              if (lifetime == Lifetime.granted) ...[
                PickField<Target>(
                  id: 'grant-target',
                  label: c.tr('program.recipient'),
                  value: recipient.target,
                  options: const [
                    Target.allAllies,
                    Target.allEnemies,
                    Target.all,
                    Target.randomAlly,
                    Target.randomEnemy,
                    Target.previous,
                    Target.manual,
                  ],
                  name: (v) => c.tr('target.${v.name}'),
                  onChanged: (v) => update(
                    () => recipient = Selector(v, where: recipient.where),
                  ),
                ),
                FilterField(
                  id: 'grant-filter',
                  pack: pack,
                  board: true,
                  value: recipient.where,
                  changed: (f) => update(
                    () => recipient = Selector.fromJson({
                      ...recipient.toJson(),
                      'where': f?.toJson(),
                    }),
                  ),
                ),
              ] else
                PickField<Trigger>(
                  id: 'lifetime-trigger',
                  label: c.tr('editor.trigger'),
                  value: timing,
                  options: Trigger.values
                      .where(
                        (v) => CardLinter.allowsTrigger(
                          card.kind,
                          v,
                          lifetime: lifetime,
                        ),
                      )
                      .toList(),
                  name: (t) => c.tr('trigger.${t.name}'),
                  onChanged: (t) => update(() => timing = t),
                ),
              Note(c.tr('program.life.${lifetime.name}')),
            ] else if (!passive) ...[
              PickField<Branch>(
                id: 'branch-mode',
                label: c.tr('advanced.mode'),
                value: branch,
                options: Branch.values,
                name: (b) => c.tr('branch.${b.name}'),
                enabled: (b) =>
                    b == Branch.sequence ||
                    b == Branch.fallback ||
                    timing == Trigger.deploy &&
                        card.maneuver == null &&
                        card.discovery == null &&
                        card.kind != CardKind.headquarters,
                onChanged: (b) => update(() {
                  branch = b;
                  if (b != Branch.sequence) limit = RepeatLimit.none;
                }),
              ),
              Note(c.tr('advanced.help.${branch.name}')),
              if (branch == Branch.sequence) ...[
                PickField<RepeatLimit>(
                  id: 'branch-limit',
                  label: c.tr('program.limitMode'),
                  value: limit,
                  options: RepeatLimit.values,
                  name: (v) => c.tr('limit.${v.name}'),
                  enabled: (v) =>
                      v != RepeatLimit.perUnit ||
                      card.kind.isUnit ||
                      card.kind == CardKind.headquarters,
                  onChanged: (v) => update(() => limit = v),
                ),
                if (limit != RepeatLimit.none) ...[
                  StatField(
                    id: 'branch-uses',
                    label: c.tr('program.uses'),
                    value: uses,
                    onChanged: (v) => update(() => uses = v),
                  ),
                  Note(c.tr('program.limitHint')),
                ],
              ],
            ],
            if (!validName || !validUses)
              Text(
                c.tr(!validName ? 'lint.advanced.name' : 'lint.program.limit'),
                style: const TextStyle(color: Tone.red),
              ),
          ],
          onApply: !validName || !validUses
              ? null
              : () => Navigator.pop(
                  c,
                  ability.copyWith(
                    branch: branch,
                    trigger: timing,
                    skill: skill.trim(),
                    limit: limit,
                    uses: limit == RepeatLimit.none ? 1 : uses,
                    lifetime: lifetime,
                    stackLimit: persistent ? stackLimit : 24,
                    bearer: recipient,
                    clearBearer: lifetime != Lifetime.granted,
                  ),
                ),
        );
      },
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
