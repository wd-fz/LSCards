import 'package:material_ui/material_ui.dart';

import '../../core/core.dart';
import '../../pack/card_draft.dart';
import '../../pack/description.dart';
import '../../pack/kpack.dart';
import '../style.dart';
import '../words.dart';
import 'conditions.dart';
import 'controls.dart';
import 'effect_dialog.dart';

class Abilities extends StatelessWidget {
  const Abilities({
    super.key,
    required this.draft,
    required this.pack,
    required this.onChanged,
  });
  final CardDraft draft;
  final KPack pack;
  final ValueChanged<CardDraft> onChanged;

  @override
  Widget build(BuildContext context) {
    final card = draft.card;
    final words = RuleText(context.tr, pack.name);
    final abilities = card.abilities;
    void write(List<Ability> list) =>
        onChanged(draft.copyWith(card: card.copyWith(abilities: list)));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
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
        OutlinedButton.icon(
          key: const ValueKey('ability-add'),
          onPressed: abilities.length >= 16
              ? null
              : () =>
                    write([...abilities, CardDraft.defaultAbility(card.kind)]),
          icon: const Icon(Icons.add, color: Tone.gold),
          label: Text(context.tr('editor.addAbility')),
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
  });
  final KPack pack;
  final CardDef card;
  final Ability ability;
  final RuleText words;
  final int index;
  final ValueChanged<Ability?> change;

  void _write(List<Effect> effects) =>
      change(Ability(ability.trigger, effects, condition: ability.condition));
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
          PickField<Trigger>(
            id: 'trigger-$index',
            label: context.tr('editor.trigger'),
            value: ability.trigger,
            options: Trigger.values,
            name: (v) => context.tr('trigger.${v.name}'),
            onChanged: (t) =>
                change(Ability(t, effects, condition: ability.condition)),
          ),
          gutter,
          Text(
            context.tr('editor.branch'),
            style: heading(13, color: Tone.secondary),
          ),
          const SizedBox(height: 6),
          ConditionTree(
            path: 'a$index',
            condition: ability.condition,
            words: words,
            onChanged: (c) =>
                change(Ability(ability.trigger, effects, condition: c)),
          ),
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
                  key: ObjectKey(e),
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
