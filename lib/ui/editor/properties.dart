import 'package:material_ui/material_ui.dart';

import '../../core/core.dart';
import '../../pack/card_draft.dart';
import '../../pack/kpack.dart';
import '../cards/battle_card.dart';
import '../style.dart';
import '../words.dart';
import 'controls.dart';
import 'keyword_manager.dart';

class CardProperties extends StatelessWidget {
  const CardProperties({
    super.key,
    required this.draft,
    required this.locked,
    required this.pack,
    required this.description,
    required this.onChanged,
  });
  final CardDraft draft;
  final bool locked;
  final KPack pack;
  final String description;
  final ValueChanged<CardDraft> onChanged;

  @override
  Widget build(BuildContext context) {
    final card = draft.card;
    final unit = card.kind.isUnit;
    final hq = card.kind == CardKind.headquarters;
    void change(CardDef def) => onChanged(draft.copyWith(card: def));
    Widget number(String id, int value, CardDef Function(int n) build) =>
        StatField(
          id: 'stat-$id',
          label: context.tr('editor.$id'),
          value: value,
          onChanged: (v) => change(build(v)),
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        BoundText(
          id: 'edit-title',
          label: context.tr('editor.title'),
          value: draft.title,
          maxLength: 64,
          onChanged: (v) => onChanged(draft.copyWith(title: v)),
        ),
        gutter,
        if (!locked) ...[
          BoundText(
            id: 'edit-id',
            label: context.tr('editor.newId'),
            value: card.id,
            maxLength: 64,
            onChanged: (v) => onChanged(draft.withId(v)),
          ),
          const SizedBox(height: 4),
          Note(context.tr('editor.validId')),
        ] else
          Row(
            children: [
              const Icon(Icons.lock_outline, size: 15, color: Tone.dim),
              const SizedBox(width: 6),
              Expanded(
                child: SelectableText(
                  card.id,
                  style: const TextStyle(color: Tone.secondary, fontSize: 13),
                ),
              ),
              Tooltip(
                message: context.tr('editor.idLocked'),
                child: const Icon(
                  Icons.info_outline,
                  size: 16,
                  color: Tone.dim,
                ),
              ),
            ],
          ),
        gutter,
        if (hq)
          Note(context.tr('editor.headquarters'))
        else ...[
          Pair(
            PickField<String>(
              id: 'edit-faction',
              label: context.tr('editor.faction'),
              value: card.faction,
              options: {
                ...pack.rules.factions.keys,
                if (card.neutral) card.faction,
              }.toList(),
              name: (v) => pack.name(v),
              onChanged: (v) {
                if (v == card.faction) return;
                final next = draft.forFaction(pack, v);
                onChanged(next);
                if (next.card.rarity != card.rarity) {
                  notice(context, context.tr('mod.demote'));
                }
              },
            ),
            PickField<CardKind>(
              id: 'edit-kind',
              label: context.tr('editor.kind'),
              value: card.kind,
              options: CardKind.values
                  .where((k) => k != CardKind.headquarters)
                  .toList(),
              name: (k) => context.tr('kind.${k.name}'),
              onChanged: (v) async {
                if (v == card.kind) return;
                final next = draft.kind(v);
                if (card.maneuver != null && next.card.maneuver == null) {
                  if (!await ask(
                        context,
                        context.tr('advanced.detach'),
                        context.tr('advanced.switch'),
                      ) ||
                      !context.mounted) {
                    return;
                  }
                  onChanged(next.copyWith(automatic: true, text: ''));
                } else {
                  onChanged(next);
                }
              },
            ),
          ),
          gutter,
          if (card.collectible) ...[
            PickField<Rarity>(
              id: 'edit-rarity',
              label: context.tr('filter.rarity'),
              value: card.rarity,
              options: [
                for (final rarity in Rarity.values)
                  if (rarity != Rarity.elite ||
                      pack.rules.factions[card.faction]?.allyOnly != true)
                    rarity,
              ],
              name: (r) => context.tr(
                'rarity.copies',
                context.tr('rarity.${r.name}'),
                r.copies,
              ),
              onChanged: (r) => change(
                card.copyWith(
                  rarity: r,
                  exile: r == Rarity.elite ? '' : card.exile,
                ),
              ),
            ),
            if (card.rarity != Rarity.elite && pack.rules.factions.length > 1)
              PickField<String>(
                id: 'edit-exile',
                label: context.tr('editor.exile'),
                value: card.exile,
                options: [
                  '',
                  ...pack.rules.factions.keys.where((f) => f != card.faction),
                ],
                name: (id) =>
                    id.isEmpty ? context.tr('editor.optional') : pack.name(id),
                onChanged: (v) => change(card.copyWith(exile: v)),
              ),
            gutter,
          ],
        ],
        if (unit) ...[
          Pair(
            number('cost', card.cost, (v) => card.copyWith(cost: v)),
            number(
              'operation',
              card.operation,
              (v) => card.copyWith(operation: v),
            ),
          ),
          gutter,
          Pair(
            number('attack', card.attack, (v) => card.copyWith(attack: v)),
            number('health', card.health, (v) => card.copyWith(health: v)),
          ),
        ],
        if (unit || card.kind == CardKind.order)
          SwitchListTile(
            key: const ValueKey('edit-token'),
            contentPadding: EdgeInsets.zero,
            dense: true,
            title: Text(context.tr('editor.token')),
            value: card.token,
            onChanged:
                card.neutral && !pack.rules.factions.containsKey(card.faction)
                ? null
                : (v) => change(
                    card.copyWith(
                      token: v,
                      exile: v ? '' : card.exile,
                      traits: v
                          ? card.traits.difference({Trait.cooperation})
                          : card.traits,
                    ),
                  ),
          ),
        if (unit) ...[
          Text(context.tr('editor.traits'), style: heading(15)),
          const SizedBox(height: 6),
          Wrap(
            spacing: 7,
            runSpacing: 2,
            children: [
              for (final t in Trait.values)
                if (t != Trait.resistance &&
                    !t.runtimeOnly &&
                    (!card.token || t != Trait.cooperation))
                  FilterChip(
                    key: ValueKey('trait-${t.name}'),
                    label: Text(
                      context.tr('trait.${t.name}'),
                      style: TextStyle(
                        color: card.traits.contains(t) ? Tone.gold : Tone.paper,
                      ),
                    ),
                    avatar: Icon(
                      traitIcon(t),
                      size: 16,
                      color: card.traits.contains(t)
                          ? Tone.gold
                          : Tone.secondary,
                    ),
                    selected: card.traits.contains(t),
                    onSelected: (active) {
                      final next = active
                          ? {...card.traits, t}
                          : card.traits.difference({t});
                      change(
                        card.copyWith(
                          traits: next,
                          armor: t == Trait.armor
                              ? (active ? 1 : 0)
                              : card.armor,
                        ),
                      );
                    },
                  ),
            ],
          ),
          if (card.traits.contains(Trait.armor)) ...[
            gutter,
            number('armor', card.armor, (v) => card.copyWith(armor: v)),
          ],
        ] else if (hq) ...[
          gutter,
          number('health', card.health, (v) => card.copyWith(health: v)),
        ] else
          number('cost', card.cost, (v) => card.copyWith(cost: v)),
        if (card.kind == CardKind.order)
          for (final trait in [
            Trait.salvage,
            if (!card.token) Trait.cooperation,
          ])
            SwitchListTile(
              key: ValueKey('trait-${trait.name}'),
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: Text(context.tr('trait.${trait.name}')),
              value: card.traits.contains(trait),
              onChanged: (v) => change(
                card.copyWith(
                  traits: v
                      ? {...card.traits, trait}
                      : card.traits.difference({trait}),
                ),
              ),
            ),
        const Divider(height: 26),
        OutlinedButton.icon(
          key: const ValueKey('card-keywords'),
          icon: const Icon(Icons.label_outline_rounded),
          label: const Text('词条库'),
          onPressed: () => assignKeywords(context, pack, draft, onChanged),
        ),
        if (card.keywordLevels.isNotEmpty)
          Wrap(
            spacing: 6,
            runSpacing: 3,
            children: [
              for (final e in card.keywordLevels.entries)
                InputChip(
                  key: ValueKey('bound-${e.key}'),
                  label: Text(
                    (draft.definitions
                                    ?.where((d) => d.id == e.key)
                                    .firstOrNull ??
                                pack.rules.keywords[e.key])
                            ?.label(e.value) ??
                        e.key,
                  ),
                  onPressed: () =>
                      assignKeywords(context, pack, draft, onChanged),
                  onDeleted: () => change(card.withKeyword(e.key, 0)),
                ),
            ],
          ),
        const Divider(height: 26),
        SwitchListTile(
          key: const ValueKey('edit-auto'),
          contentPadding: EdgeInsets.zero,
          title: Text(
            context.tr('editor.auto'),
            style: heading(14, spacing: .2),
          ),
          value: draft.automatic,
          onChanged: card.maneuver != null
              ? null
              : (v) => onChanged(
                  draft.copyWith(
                    automatic: v,
                    text: !v && draft.text.isEmpty ? description : draft.text,
                  ),
                ),
        ),
        if (draft.automatic)
          Note(
            description.isEmpty ? context.tr('editor.autoHint') : description,
          )
        else ...[
          BoundText(
            id: 'edit-text',
            label: context.tr('editor.rules'),
            value: draft.text,
            lines: 7,
            maxLength: 2048,
            onChanged: (v) => onChanged(draft.copyWith(text: v)),
          ),
          const SizedBox(height: 6),
          Note(context.tr('editor.override')),
        ],
      ],
    );
  }
}
