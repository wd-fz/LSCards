import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/core.dart';
import '../../pack/kpack.dart';
import '../style.dart';
import '../words.dart';
import 'battle_card.dart';
import 'card_back.dart';
import 'rule_text.dart';

String currentStats(
  BuildContext c,
  CardDef card,
  Piece piece, {
  bool compact = false,
}) {
  final defense = '${c.tr('battle.defense')} ${piece.health}';
  if (card.kind == CardKind.headquarters) return defense;
  if (compact) return c.tr('battle.liveStats', piece.attack, piece.health);
  return '${c.tr('battle.strength')} ${piece.attack}   /   $defense';
}

String? baseStats(BuildContext c, CardDef card, Piece piece) {
  if (card.kind == CardKind.headquarters) {
    return piece.health == card.health
        ? null
        : c.tr('battle.hqDefense', card.health);
  }
  if (piece.attack == card.attack && piece.health == card.health) return null;
  return c.tr('battle.baseStats', card.attack, card.health);
}

String activeTraits(BuildContext c, Piece piece, {KPack? pack}) {
  final library = (pack ?? Words.of(c).pack).rules.keywords;
  final labels = [
    if (piece.immune) c.tr('effect.immunity'),
    if (piece.links.isNotEmpty) c.tr('battle.linkBonus', piece.linkedAttack),
    for (final e in piece.keywordLevels.entries)
      if (e.key != ScriptKeyword.resistanceId)
        library[e.key]?.label(e.value) ?? e.key,
    for (final trait in piece.traits)
      if (trait == Trait.armor)
        c.tr('desc.armor', piece.armor)
      else if (trait == Trait.resistance)
        library['resistance']?.label(piece.resistance) ??
            c.tr('desc.resistance', piece.resistance)
      else if (trait == Trait.ambush && piece.ambushUsed)
        c.tr('battle.spent', c.tr('trait.ambush'))
      else
        c.tr('trait.${trait.name}'),
  ];
  return c.tr(
    'battle.activeTraits',
    labels.isEmpty ? c.tr('battle.noTraits') : labels.join(c.tr('sep.keyword')),
  );
}

Future<void> inspectCard(
  BuildContext context,
  KPack pack,
  String id, {
  Piece? piece,
  int mountain = 0,
  ResistanceEntry? resistance,
  int? morale,
  bool shielded = false,
  Set<String> visited = const {},
  Widget Function(BuildContext context)? actions,
}) => showDialog<void>(
  context: context,
  builder: (c) {
    if (id == Piece.hiddenId || piece?.masked == true) {
      return AlertDialog(
        key: const ValueKey('inspect-hidden'),
        title: Text(c.tr('battle.masked')),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(
                width: 150,
                height: 108,
                child: CardBack(unit: true),
              ),
              const SizedBox(height: 12),
              Text(c.tr('battle.covertHint')),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: Text(c.tr('close')),
          ),
        ],
      );
    }
    final card = pack.rules[id];
    final narrow = MediaQuery.sizeOf(c).width < 560;
    final picture = SizedBox(
      width: narrow ? 178 : 210,
      child: AspectRatio(
        aspectRatio: BattleCardWidget.ratio,
        child: BattleCardWidget(
          pack: pack,
          card: card,
          mountain: mountain,
          resistance: resistance,
          inspected: piece,
        ),
      ),
    );
    final detail = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(pack.name(id), style: heading(21)),
        const SizedBox(height: 8),
        Text(
          '${pack.name(card.faction)}  ·  ${c.tr('kind.${card.kind.name}')}',
          style: TextStyle(color: factionColor(pack, card.faction)),
        ),
        if (card.collectible)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              c.tr(
                'rarity.copies',
                c.tr('rarity.${card.rarity.name}'),
                card.copyLimit,
              ),
              style: TextStyle(color: rarityColor(card.rarity)),
            ),
          ),
        const SizedBox(height: 14),
        if (card.kind.isUnit && mountain > 0)
          Text(
            c.tr(
              'battle.mountainPreview',
              mountain,
              card.attack + mountain,
              (resistance?.healthAfter(card.health + mountain) ??
                  card.health + mountain),
            ),
            style: heading(15, color: Tone.mint),
          ),
        if (piece != null) ...[
          Text(
            currentStats(c, card, piece),
            style: const TextStyle(
              color: Tone.gold,
              fontWeight: FontWeight.bold,
            ),
          ),
          if (baseStats(c, card, piece) case final text?)
            Text(
              text,
              style: const TextStyle(color: Tone.secondary, fontSize: 13),
            ),
        ],
        if (morale != null && card.traits.contains(Trait.cooperation))
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              c.tr(
                morale == 0
                    ? 'battle.moraleSafe'
                    : shielded
                    ? 'battle.moraleShield'
                    : 'battle.moraleRisk',
                morale,
              ),
              style: heading(
                14,
                color: morale == 0 || shielded ? Tone.mint : Tone.red,
              ),
            ),
          ),
        if (piece != null && piece.owner != piece.origin)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              c.tr('battle.controlled', c.tr('player.${piece.origin.name}')),
              style: heading(14, color: Tone.gold),
            ),
          ),
        if (piece != null && piece.pinned)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              c.tr('battle.pinned'),
              style: heading(14, color: Tone.gold),
            ),
          ),
        if (piece != null && piece.suppressed)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              c.tr('battle.suppressed'),
              style: heading(14, color: Tone.red),
            ),
          ),
        if (pack.description(id).isNotEmpty &&
            (piece == null ||
                (!piece.suppressed &&
                    (card.abilities.isNotEmpty ||
                        card.maneuver != null ||
                        card.script.isNotEmpty))))
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: cardRules(
              c,
              pack.description(id),
              library: pack.rules.keywords,
              style: const TextStyle(height: 1.52, color: Tone.paper),
            ),
          ),
        if (piece?.suppressed != true)
          ...conversionLinks(c, pack, card, visited: visited),
        TraitGlossary(card: card, piece: piece, pack: pack),
        if (piece != null &&
            (piece.immune ||
                piece.links.isNotEmpty ||
                piece.traits.isNotEmpty ||
                piece.keywordLevels.isNotEmpty ||
                card.traits.isNotEmpty))
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: cardRules(
              c,
              activeTraits(c, piece, pack: pack),
              library: pack.rules.keywords,
              style: const TextStyle(color: Tone.gold),
            ),
          ),
      ],
    );
    return Dialog(
      key: ValueKey('inspect-dialog-$id'),
      insetPadding: const EdgeInsets.all(14),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 600),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (narrow) ...[
                picture,
                const SizedBox(height: 15),
                detail,
              ] else
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    picture,
                    const SizedBox(width: 22),
                    Expanded(child: detail),
                  ],
                ),
              const SizedBox(height: 18),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.pop(c),
                    child: Text(c.tr('close')),
                  ),
                  if (actions != null) ...[
                    const SizedBox(width: 8),
                    Flexible(child: actions(c)),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  },
);

class PileStrip extends StatelessWidget {
  const PileStrip({
    super.key,
    required this.pack,
    required this.ids,
    required this.title,
  });
  final KPack pack;
  final List<String> ids;
  final String title;

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(title),
    content: SizedBox(
      width: math.min(MediaQuery.sizeOf(context).width * .8, 420),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (ids.isEmpty) Text(context.tr('battle.empty')),
            for (final id in ids.reversed)
              ListTile(
                onTap: () => inspectCard(context, pack, id),
                title: Text(pack.name(id)),
                dense: true,
                leading: Icon(
                  kindIcon(pack.rules[id].kind),
                  color: factionColor(pack, pack.rules[id].faction),
                ),
                trailing: Text(
                  '${pack.rules[id].cost}',
                  style: figures(18, color: Tone.gold),
                ),
              ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(context.tr('close')),
      ),
    ],
  );
}

Iterable<Widget> conversionLinks(
  BuildContext context,
  KPack pack,
  CardDef card, {
  Set<String> visited = const {},
}) sync* {
  final next = {...visited, RuleBook.printId(card.id)};
  final conversions = {
    for (final e in card.effects)
      if (e.type == EffectType.convert &&
          e.token != null &&
          !next.contains(e.token) &&
          pack.rules.cards.containsKey(e.token))
        e.token!,
  };
  for (final id in card.dependencies.toSet().difference(conversions)) {
    if (next.contains(id) || !pack.rules.cards.containsKey(id)) continue;
    yield TextButton.icon(
      key: ValueKey('inspect-related-$id'),
      onPressed: () => inspectCard(context, pack, id, visited: next),
      icon: const Icon(Icons.style_outlined, size: 18),
      label: Text('${context.tr('inspect.related')} · ${pack.name(id)}'),
    );
  }
  for (final result in conversions) {
    yield TextButton.icon(
      key: ValueKey('inspect-convert-$result'),
      onPressed: () => inspectCard(context, pack, result, visited: next),
      icon: const Icon(Icons.transform, size: 18),
      label: Text('${context.tr('inspect.convert')} · ${pack.name(result)}'),
    );
  }
}

class TraitGlossary extends StatelessWidget {
  const TraitGlossary({super.key, required this.card, this.piece, this.pack});
  final KPack? pack;
  final CardDef card;
  final Piece? piece;
  @override
  Widget build(BuildContext context) {
    final defs = (pack ?? Words.of(context).pack).rules;
    final library = defs.keywords;
    final current = piece?.keywordLevels ?? card.keywordLevels;
    final expanded = {
      for (final e in current.entries)
        if (defs.definitions[e.key] case final k?) k.label(e.value),
    };
    final labels = <String, String>{
      for (final e in (piece?.keywordLevels ?? card.keywordLevels).entries)
        if (library[e.key] case final k? when k.description.isNotEmpty)
          k.label(e.value): k.explain(e.value),
      if (card.exile.isNotEmpty)
        context.tr('trait.exile'): context.tr('help.exile'),
      if (card.promotes && piece?.suppressed != true)
        context.tr('trait.veteran'): context.tr('help.veteran'),
      for (final t in piece?.traits ?? card.traits)
        if (!library.containsKey(t.name))
          context.tr('trait.${t.name}'): context.tr(
            t == Trait.armor ? 'help.armorGeneral' : 'help.${t.name}',
          ),
      if (piece?.suppressed != true)
        for (final a in card.abilities)
          for (final e in a.effects)
            if (const {
              EffectType.intel,
              EffectType.link,
              EffectType.suppress,
              EffectType.pin,
              EffectType.control,
              EffectType.convert,
              EffectType.immunity,
            }.contains(e.type))
              context.tr('effect.${e.type.name}'): context.tr(
                'help.${e.type.name}',
              ),
    };
    return Column(
      children: [
        for (final e in labels.entries)
          if (expanded.contains(e.key) || !e.value.startsWith('help.'))
            ExpansionTile(
              key: ValueKey('glossary-${e.key}'),
              initiallyExpanded: expanded.contains(e.key),
              dense: true,
              tilePadding: EdgeInsets.zero,
              childrenPadding: const EdgeInsets.only(bottom: 8),
              title: Text(
                e.key,
                style: const TextStyle(color: Tone.gold, fontSize: 14),
              ),
              children: [
                Text(
                  e.value,
                  style: const TextStyle(fontSize: 14, height: 1.5),
                ),
              ],
            ),
      ],
    );
  }
}
