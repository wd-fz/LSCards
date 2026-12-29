import 'package:material_ui/material_ui.dart';

import '../../core/core.dart';
import '../../pack/advanced.dart';
import '../../pack/recipes.dart';
import '../../pack/card_draft.dart';
import '../../pack/description.dart';
import '../../pack/kpack.dart';
import '../style.dart';
import '../words.dart';
import 'conditions.dart';
import 'controls.dart';
import 'rule_names.dart';
import 'effect_dialog.dart';
import 'program_fields.dart';
import 'source_editor.dart';
import 'script_editor.dart';
import 'keyword_manager.dart';

part 'advanced.dart';
part 'pattern_library.dart';

class Abilities extends StatelessWidget {
  const Abilities({
    super.key,
    required this.draft,
    required this.pack,
    required this.onChanged,
    this.onLab,
  });
  final VoidCallback? onLab;
  final CardDraft draft;
  final KPack pack;
  final ValueChanged<CardDraft> onChanged;

  Future<void> _program(BuildContext context) async {
    final code = await editScript(
      context,
      book: draft.book(pack),
      pack: pack,
      name: draft.title,
      source: draft.card.script,
      kind: draft.card.kind,
      trial: (c, s, locate) =>
          trialDraft(c, pack, draft.withProgram(s), locate: locate),
    );
    if (code != null && context.mounted && code != draft.card.script) {
      onChanged(draft.withProgram(code));
    }
  }

  @override
  Widget build(BuildContext context) {
    final card = draft.card;
    final words = RuleText(context.tr, pack.name);
    final abilities = card.abilities;
    void write(List<Ability> list) =>
        onChanged(draft.copyWith(card: card.copyWith(abilities: list)));
    return DraftNames(
      card: card,
      title: draft.title,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                flex: 6,
                child: FilledButton.icon(
                  key: const ValueKey('advanced-open'),
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                  ),
                  icon: const Icon(Icons.code_rounded, size: 20),
                  label: FittedBox(child: Text(context.tr('advanced.title'))),
                  onPressed: () => _program(context),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 4,
                child: OutlinedButton.icon(
                  key: const ValueKey('ability-keywords'),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                  ),
                  icon: const Icon(Icons.label_outline_rounded, size: 19),
                  label: const FittedBox(child: Text('词条库')),
                  onPressed: () =>
                      assignKeywords(context, pack, draft, onChanged),
                ),
              ),
            ],
          ),
          if (card.script.isNotEmpty)
            _ProgramSummary(
              draft: draft,
              onChanged: onChanged,
              onOpen: () => _program(context),
            )
          else
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 10),
              child: Text(
                '用代码编写卡牌行为，或绑定模组内共享的词条。',
                style: TextStyle(
                  fontSize: 13,
                  height: 1.5,
                  color: Tone.secondary,
                ),
              ),
            ),
          if (card.maneuver != null) ...[
            _SpecialRule(pack, draft, onChanged),
            gutter,
          ],
          LayoutBuilder(
            builder: (c, box) {
              final showIcons =
                  box.maxWidth >= 344 || onLab == null || card.maneuver != null;
              Widget action(
                String id,
                String label,
                IconData icon,
                VoidCallback? perform,
              ) => Expanded(
                child: OutlinedButton(
                  key: ValueKey(id),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    foregroundColor: Tone.paper,
                  ),
                  onPressed: perform,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (showIcons) ...[
                          Icon(icon, size: 17),
                          const SizedBox(width: 5),
                        ],
                        Text(c.tr(label)),
                      ],
                    ),
                  ),
                ),
              );
              return Row(
                children: [
                  action(
                    'pattern-open',
                    'editor.patterns',
                    Icons.account_tree_outlined,
                    abilities.length >= 16
                        ? null
                        : () async {
                            final result = await _patterns(context, pack, card);
                            if (result == null || !context.mounted) return;
                            if (abilities.length + result.length > 16) {
                              notice(context, context.tr('lint.tree.large'));
                              return;
                            }
                            write([
                              if (!draft.hasStarter) ...abilities,
                              ...result,
                            ]);
                          },
                  ),
                  if (onLab != null) ...[
                    const SizedBox(width: 6),
                    action(
                      'lab-open',
                      'lab.title',
                      Icons.science_outlined,
                      onLab,
                    ),
                  ],
                  if (card.maneuver == null) ...[
                    const SizedBox(width: 6),
                    action('source-open', 'source.title', Icons.code, () async {
                      final next = await editSource(
                        context,
                        pack,
                        card,
                        rules: draft.book(pack),
                      );
                      if (next != null && context.mounted) write(next);
                    }),
                  ],
                ],
              );
            },
          ),
          if (abilities.isNotEmpty ||
              card.maneuver == null &&
                  card.script.isEmpty &&
                  card.keywordLevels.isEmpty)
            Note(
              context.tr(
                abilities.isEmpty ? 'editor.noEffect' : 'editor.dragHeader',
              ),
            ),
          gutter,
          for (final (i, a) in abilities.indexed) ...[
            _AbilityBlock(
              pack: pack,
              card: card,
              ability: a,
              words: words,
              index: i,
              arrange: (action) {
                final next = abilities.toList();
                if (action == 'copy') {
                  next.insert(i + 1, Ability.fromJson(a.toJson()));
                } else {
                  next.removeAt(i);
                  next.insert(action == 'up' ? i - 1 : i + 1, a);
                }
                write(next);
              },
              change: (value) {
                final next = abilities.toList();
                if (value == null) {
                  next.removeAt(i);
                } else {
                  next[i] = value;
                }
                write(next);
              },
            ),
            gutter,
          ],
          FilledButton.icon(
            key: const ValueKey('ability-add'),
            icon: const Icon(Icons.add),
            label: Text(context.tr('editor.addAbility')),
            onPressed: abilities.length >= 16
                ? null
                : () async {
                    final chosen = await _chooseAbility(context, card, words);
                    if (chosen != null && context.mounted) {
                      write([...abilities, chosen]);
                    }
                  },
          ),
          if (abilities.isNotEmpty) ...[
            gutter,
            Note(
              context.tr(
                card.kind == CardKind.counter
                    ? 'editor.priority'
                    : 'editor.triggerHelp',
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _AbilityBlock extends StatelessWidget {
  const _AbilityBlock({
    required this.pack,
    required this.card,
    required this.ability,
    required this.words,
    required this.index,
    required this.change,
    required this.arrange,
  });
  final KPack pack;
  final CardDef card;
  final Ability ability;
  final RuleText words;
  final int index;
  final ValueChanged<Ability?> change;
  final ValueChanged<String> arrange;

  void _write(List<Effect> effects) =>
      change(ability.copyWith(effects: effects));
  void _move(int from, int to) {
    if (from == to) return;
    final effects = ability.effects.toList();
    final e = effects.removeAt(from);
    effects.insert(to, e);
    _write(effects);
  }

  Future<void> _edit(BuildContext context, [int? at]) async {
    final effects = ability.effects.toList();
    final result = await editEffect(
      context,
      pack,
      effect: at == null ? null : effects[at],
      card: card,
      trigger: ability.trigger,
      previous: (at ?? effects.length) > 0,
      granted: ability.granted,
    );
    if (!context.mounted || result == null) return;
    if (at == null) {
      effects.add(result);
    } else {
      effects[at] = result;
    }
    _write(effects);
  }

  @override
  Widget build(BuildContext context) {
    final effects = ability.effects;
    return Container(
      decoration: BoxDecoration(
        color: Tone.ground,
        border: Border.all(color: Tone.stroke),
        borderRadius: corners,
      ),
      padding: const EdgeInsets.fromLTRB(11, 4, 11, 9),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.bolt, color: Tone.gold, size: 18),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  context.tr('editor.ability', index + 1),
                  style: heading(15),
                ),
              ),
              PopupMenuButton<String>(
                key: ValueKey('ability-tools-$index'),
                tooltip: context.tr('editor.manageAbility'),
                icon: const Icon(Icons.more_horiz, size: 20),
                itemBuilder: (c) => [
                  if (index > 0)
                    PopupMenuItem(
                      value: 'up',
                      child: Text(context.tr('editor.up')),
                    ),
                  if (index + 1 < card.abilities.length)
                    PopupMenuItem(
                      value: 'down',
                      child: Text(context.tr('editor.down')),
                    ),
                  if (card.abilities.length < 16)
                    PopupMenuItem(
                      value: 'copy',
                      child: Text(context.tr('editor.copyAbility')),
                    ),
                ],
                onSelected: arrange,
              ),
              IconButton(
                key: ValueKey('remove-ability-$index'),
                tooltip: context.tr('editor.delete'),
                onPressed: () => change(null),
                icon: const Icon(
                  Icons.delete_outline,
                  size: 18,
                  color: Tone.secondary,
                ),
              ),
            ],
          ),
          TextButton.icon(
            key: ValueKey('branch-$index'),
            icon: const Icon(Icons.account_tree_outlined, size: 16),
            label: Text(
              ability.advanced
                  ? [
                      if (ability.skill.isNotEmpty) ability.skill,
                      if (ability.bound)
                        context.tr('lifetime.${ability.lifetime.name}')
                      else if (ability.limit != RepeatLimit.none)
                        context.tr(
                          'desc.limit.${ability.limit.name}',
                          ability.uses,
                        )
                      else
                        context.tr('branch.${ability.branch.name}'),
                    ].join(' · ')
                  : context.tr('advanced.configure'),
            ),
            onPressed: () async {
              final next = await _editBranch(context, ability, card, pack);
              if (next != null && context.mounted) change(next);
            },
          ),
          PickField<Trigger>(
            id: 'trigger-$index',
            label: context.tr('editor.trigger'),
            value: ability.trigger,
            options: [
              for (final t in Trigger.values)
                if (t != Trigger.capture || ability.trigger == t) t,
            ],
            enabled: (trigger) => CardLinter.allowsTrigger(
              card.kind,
              trigger,
              lifetime: ability.lifetime,
            ),
            name: (v) => context.tr('trigger.${v.name}'),
            onChanged: (t) async {
              if (t == ability.trigger) return;
              const special = {Trigger.passive, Trigger.beforeHqHurt};
              if (special.contains(t) || special.contains(ability.trigger)) {
                if (!await ask(
                      context,
                      context.tr('program.replacePrompt'),
                      context.tr('program.replace'),
                    ) ||
                    !context.mounted) {
                  return;
                }
                change(
                  Ability(t, [
                    switch (t) {
                      Trigger.passive => Effect(
                        EffectType.passive,
                        passive: card.kind == CardKind.order
                            ? Passive.visible
                            : Passive.incomingLimit,
                      ),
                      Trigger.beforeHqHurt => const Effect(EffectType.redirect),
                      _ => const Effect(EffectType.draw),
                    },
                  ], skill: ability.skill),
                );
              } else {
                change(ability.copyWith(trigger: t));
              }
            },
          ),
          gutter,
          if (ability.trigger != Trigger.passive &&
              ability.branch == Branch.sequence) ...[
            Text(
              context.tr('editor.branch'),
              style: heading(13, color: Tone.secondary),
            ),
            const SizedBox(height: 6),
            ConditionTree(
              pack: pack,
              self:
                  card.kind.isUnit ||
                  ability.granted ||
                  card.kind == CardKind.headquarters,
              path: 'a$index',
              condition: ability.condition,
              words: words,
              onChanged: (c) => change(
                ability.copyWith(condition: c, clearCondition: c == null),
              ),
            ),
          ],
          const Divider(height: 18),
          ReorderableListView(
            shrinkWrap: true,
            primary: false,
            buildDefaultDragHandles: false,
            physics: const NeverScrollableScrollPhysics(),
            onReorderItem: _move,
            children: [
              for (final (i, e) in effects.indexed)
                Padding(
                  key: ValueKey((i, e)),
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Material(
                    borderRadius: corners,
                    color: Tone.high,
                    child: Row(
                      children: [
                        ReorderableDragStartListener(
                          index: i,
                          key: ValueKey('drag-effect-$index-$i'),
                          child: MouseRegion(
                            cursor: SystemMouseCursors.grab,
                            child: Tooltip(
                              message: context.tr('editor.reorder'),
                              child: const SizedBox(
                                width: 32,
                                height: 54,
                                child: Icon(
                                  Icons.drag_indicator,
                                  size: 19,
                                  color: Tone.secondary,
                                ),
                              ),
                            ),
                          ),
                        ),
                        Expanded(
                          child: InkWell(
                            key: ValueKey('effect-$index-$i'),
                            onTap: () => _edit(context, i),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 7),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${i + 1}   ${context.tr('effect.${e.type.name}')}',
                                    style: heading(
                                      13,
                                      color: Tone.gold,
                                      spacing: .2,
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    words.effect(e),
                                    style: const TextStyle(
                                      fontSize: 13,
                                      height: 1.45,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        PopupMenuButton<String>(
                          key: ValueKey('effect-tools-$index-$i'),
                          padding: EdgeInsets.zero,
                          icon: const Icon(Icons.more_vert, size: 20),
                          itemBuilder: (c) => [
                            if (i > 0)
                              PopupMenuItem(
                                value: 'up',
                                child: Text(context.tr('editor.up')),
                              ),
                            if (i + 1 < effects.length)
                              PopupMenuItem(
                                value: 'down',
                                child: Text(context.tr('editor.down')),
                              ),
                            if (effects.length < 32)
                              PopupMenuItem(
                                value: 'copy',
                                child: Text(context.tr('editor.copy')),
                              ),
                            PopupMenuItem(
                              value: 'delete',
                              child: Text(context.tr('editor.delete')),
                            ),
                          ],
                          onSelected: (action) {
                            switch (action) {
                              case 'up':
                                _move(i, i - 1);
                              case 'down':
                                _move(i, i + 1);
                              case 'copy':
                                _write(
                                  effects.toList()..insert(
                                    i + 1,
                                    Effect.fromJson(e.toJson()),
                                  ),
                                );
                              case 'delete':
                                _write(effects.toList()..removeAt(i));
                            }
                          },
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
          if (ability.trigger != Trigger.beforeHqHurt)
            TextButton.icon(
              key: ValueKey('effect-add-$index'),
              onPressed: effects.length >= 32 ? null : () => _edit(context),
              icon: const Icon(Icons.add, size: 17),
              label: Text(context.tr('editor.addEffect')),
            ),
        ],
      ),
    );
  }
}

/// Shortcuts create ordinary editable abilities. The engine and sharing
/// format cannot distinguish them from abilities built one effect at a time.
Future<Ability?> _chooseAbility(
  BuildContext context,
  CardDef card,
  RuleText words,
) {
  final counter = card.kind == CardKind.counter;
  final hq = card.kind == CardKind.headquarters;
  final timing = hq ? Trigger.turnStart : Trigger.deploy;
  const draw = Effect(EffectType.draw);
  const cancel = Effect(EffectType.cancel);
  const hit = Effect(
    EffectType.damage,
    amount: 2,
    selector: Selector(Target.enemyHq),
  );
  const heal = Effect(
    EffectType.heal,
    amount: 2,
    selector: Selector(Target.ownHq),
  );
  final intel = card.intel;
  final choices = <String, (IconData, Ability)>{
    if (counter) ...{
      'play': (Icons.block, Ability(Trigger.enemyPlay, [cancel])),
      'attack': (Icons.shield_outlined, Ability(Trigger.enemyAttack, [cancel])),
      'intercept': (
        Icons.style_outlined,
        Ability(Trigger.enemyAttack, [cancel, draw]),
      ),
      'return': (Icons.gps_fixed, Ability(Trigger.enemyPlay, [hit])),
    } else ...{
      'draw': (Icons.style_outlined, Ability(timing, [draw])),
      'hit': (Icons.gps_fixed, Ability(timing, [hit])),
      'heal': (Icons.health_and_safety_outlined, Ability(timing, [heal])),
      if (intel < 3)
        'intel': (
          Icons.visibility_outlined,
          Ability(timing, [const Effect(EffectType.intel)]),
        ),
      if (card.kind.isUnit)
        'deathHit': (Icons.gps_fixed, Ability(Trigger.death, [hit])),
      if (card.kind.isUnit)
        'last': (Icons.history, Ability(Trigger.death, [draw])),
      if (!hq &&
          !card.token &&
          card.choices.every(
            (s) => s.side != Allegiance.ally && s.kind != CardKind.headquarters,
          ))
        'aim': (
          Icons.my_location,
          Ability(timing, [
            const Effect(
              EffectType.damage,
              amount: 2,
              selector: Selector(Target.manual, side: Allegiance.enemy),
            ),
          ]),
        ),
      if (card.kind.isUnit && !card.promotes)
        'veteran': (
          Icons.military_tech,
          Ability(Trigger.kill, [
            Effect(
              EffectType.promote,
              amount: (card.attack + 2).clamp(1, 30),
              defense: (card.health + 2).clamp(1, 30),
            ),
          ]),
        ),
      if (!hq) ...{
        'barrage': (
          Icons.layers_clear,
          Ability(timing, [
            const Effect(
              EffectType.barrage,
              amount: 2,
              selector: Selector(Target.allEnemies),
            ),
          ]),
        ),
        'destroy': (
          Icons.flash_on,
          Ability(timing, [
            const Effect(
              EffectType.destroy,
              selector: Selector(Target.allEnemies, maxAttack: 2),
            ),
          ]),
        ),
      },
    },
  };
  return showDialog<Ability>(
    context: context,
    builder: (c) => SimpleDialog(
      insetPadding: const EdgeInsets.all(14),
      title: Text(context.tr('editor.quickAbilities'), style: heading(18)),
      children: [
        for (final entry in choices.entries)
          SimpleDialogOption(
            key: ValueKey('quick-${entry.key}'),
            onPressed: () => Navigator.pop(c, entry.value.$2),
            padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 13),
            child: Row(
              children: [
                Icon(entry.value.$1, size: 19, color: Tone.gold),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    words.ability(
                      entry.value.$2,
                      order: card.kind == CardKind.order,
                    ),
                  ),
                ),
              ],
            ),
          ),
        SimpleDialogOption(
          key: const ValueKey('quick-custom'),
          onPressed: () =>
              Navigator.pop(c, CardDraft.defaultAbility(card.kind)),
          child: Text(c.tr('ui.ability')),
        ),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(
            onPressed: () => Navigator.pop(c),
            child: Text(c.tr('close')),
          ),
        ),
      ],
    ),
  );
}

class _ProgramSummary extends StatelessWidget {
  const _ProgramSummary({
    required this.draft,
    required this.onChanged,
    required this.onOpen,
  });
  final CardDraft draft;
  final ValueChanged<CardDraft> onChanged;
  final VoidCallback onOpen;
  @override
  Widget build(BuildContext context) {
    final card = draft.card;
    final code = card.program;
    return Container(
      key: const ValueKey('script-summary'),
      margin: const EdgeInsets.symmetric(vertical: 10),
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
      decoration: BoxDecoration(
        color: Tone.deep,
        borderRadius: corners,
        border: Border.all(color: Tone.stroke),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '卡牌脚本 · ${code.handlers.length} 个事件',
                  style: heading(14, color: Tone.mint),
                ),
              ),
              IconButton(
                tooltip: '打开代码',
                icon: const Icon(Icons.edit_outlined, size: 18),
                onPressed: onOpen,
              ),
            ],
          ),
          Text(
            code.handlers
                .map(
                  (h) =>
                      'on ${h.event}${h.signal.isEmpty ? '' : '(${h.signal})'}',
                )
                .join('   '),
            style: const TextStyle(
              fontFamily: 'NotoMono',
              fontFamilyFallback: ['HarborSans'],
              color: Tone.cyan,
              fontSize: 13,
            ),
          ),
          if (card.abilities.isNotEmpty || card.maneuver != null)
            const Padding(
              padding: EdgeInsets.only(top: 6),
              child: Text(
                '同一事件会先执行已有规则，再运行脚本。',
                style: TextStyle(fontSize: 12, color: Tone.secondary),
              ),
            ),
          if (card.maneuver == null) ...[
            const SizedBox(height: 12),
            BoundText(
              id: 'script-description',
              label: '卡面效果说明',
              hint: '填写需要在牌面展示的特殊效果',
              value: draft.automatic ? '' : draft.text,
              maxLength: 2048,
              lines: 4,
              onChanged: (v) =>
                  onChanged(draft.copyWith(text: v, automatic: v.isEmpty)),
            ),
            if (draft.automatic)
              const Padding(
                padding: EdgeInsets.only(top: 6),
                child: Text(
                  '脚本不会显示在牌面上。共享词条名和层数会自动显示。',
                  style: TextStyle(fontSize: 12, color: Tone.secondary),
                ),
              ),
          ],
        ],
      ),
    );
  }
}
