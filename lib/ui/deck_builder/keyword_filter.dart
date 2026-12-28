import 'package:material_ui/material_ui.dart';

import '../../core/core.dart';
import '../style.dart';
import '../words.dart';

/// Match printed rules, not translated descriptions or words in card names.
class KeywordFilter {
  const KeywordFilter({
    this.traits = const {},
    this.custom = const {},
    this.exile = false,
    this.sweep = false,
    this.ramp = false,
    this.disrupt = false,
    this.intel = 0,
    this.armor = 0,
    this.resistance = 0,
  });

  final Set<Trait> traits;
  final Set<String> custom;
  final bool exile, sweep, ramp, disrupt;
  final int intel, armor, resistance;
  int get count =>
      traits.length +
      custom.length +
      (exile ? 1 : 0) +
      (sweep ? 1 : 0) +
      (ramp ? 1 : 0) +
      (disrupt ? 1 : 0) +
      (intel != 0 ? 1 : 0) +
      (armor != 0 ? 1 : 0) +
      (resistance != 0 ? 1 : 0);

  bool matches(CardDef card) =>
      custom.every(card.keywords.containsKey) &&
      (!sweep || card.clearsBoard) &&
      (!ramp || card.addsSlots) &&
      (!disrupt || card.destroysSlots) &&
      (!exile || card.exile.isNotEmpty) &&
      (resistance == 0 || card.resistance == resistance) &&
      (armor == 0 || card.armor == armor) &&
      (intel == 0 || card.intel == intel) &&
      traits.every(
        (t) => t == Trait.veteran ? card.promotes : card.traits.contains(t),
      );

  Iterable<String> labels(BuildContext c) sync* {
    if (sweep) yield c.tr('filter.sweep');
    if (ramp) yield c.tr('filter.ramp');
    if (disrupt) yield c.tr('filter.disrupt');
    if (exile) yield c.tr('trait.exile');
    final library = Words.of(c).pack.rules.keywords;
    for (final id in custom) {
      yield library[id]?.name ?? id;
    }
    for (final t in traits) {
      yield library[t.name]?.name ?? c.tr('trait.${t.name}');
    }
    if (intel > 0) yield c.tr('desc.effect.intel', intel);
    if (resistance > 0) {
      yield library['resistance']?.label(resistance) ??
          c.tr('desc.resistance', resistance);
    }
    if (armor > 0) yield c.tr('desc.armor', armor);
  }
}

Future<KeywordFilter?> selectKeywords(
  BuildContext context,
  KeywordFilter initial,
  List<CardDef> pool,
) {
  final traits = initial.traits.toSet();
  final custom = initial.custom.toSet();
  final library = Words.of(context).pack.rules.keywords;
  var exile = initial.exile, sweep = initial.sweep, ramp = initial.ramp;
  var disrupt = initial.disrupt;
  var intel = initial.intel,
      armor = initial.armor,
      resistance = initial.resistance;
  return showDialog<KeywordFilter>(
    context: context,
    builder: (dialog) => StatefulBuilder(
      builder: (c, update) {
        final filter = KeywordFilter(
          traits: Set.unmodifiable(traits),
          custom: Set.unmodifiable(custom),
          exile: exile,
          sweep: sweep,
          ramp: ramp,
          disrupt: disrupt,
          intel: intel,
          armor: armor,
          resistance: resistance,
        );
        final total = pool.where(filter.matches).length;
        Widget counter(
          String name,
          String label,
          int n,
          ValueChanged<int> set, {
          int limit = 3,
        }) => Row(
          children: [
            Expanded(child: Text(label, style: heading(15))),
            for (final d in [-1, 0, 1])
              if (d == 0)
                SizedBox(
                  width: 40,
                  child: Center(
                    child: Text(
                      n == 0 ? c.tr('filter.any') : '$n',
                      style: TextStyle(color: n == 0 ? Tone.dim : Tone.gold),
                    ),
                  ),
                )
              else
                IconButton(
                  key: ValueKey('$name-$d'),
                  tooltip: '$label ${d < 0 ? '−' : '+'}',
                  icon: Icon(d < 0 ? Icons.remove : Icons.add),
                  onPressed: n + d < 0 || n + d > limit
                      ? null
                      : () => update(() => set(n + d)),
                ),
          ],
        );
        Widget option(
          String id,
          String label,
          bool selected,
          ValueChanged<bool> select,
        ) => FilterChip(
          key: ValueKey('keyword-$id'),
          selected: selected,
          showCheckmark: false,
          side: BorderSide(color: selected ? Tone.gold : Tone.outline),
          selectedColor: Tone.gold,
          label: Text(
            label,
            style: TextStyle(
              color: selected ? Tone.deep : Tone.paper,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w400,
            ),
          ),
          onSelected: select,
        );
        return AlertDialog(
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 12,
          ),
          title: Text(c.tr('filter.keywords'), style: heading(19)),
          contentPadding: const EdgeInsets.fromLTRB(18, 12, 18, 0),
          scrollable: true,
          content: SizedBox(
            width: 428,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  c.tr('filter.allSelected'),
                  style: const TextStyle(color: Tone.secondary, fontSize: 13),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 7,
                  runSpacing: 2,
                  children: [
                    for (final t in const [
                      Trait.doubleStrike,
                      Trait.salvage,
                      Trait.guard,
                      Trait.smoke,
                      Trait.blitz,
                      Trait.mountain,
                      Trait.resistance,
                      Trait.covert,
                      Trait.ambush,
                      Trait.veteran,
                      Trait.shock,
                      Trait.mobilize,
                      null,
                      Trait.cooperation,
                    ])
                      option(
                        t?.name ?? 'exile',
                        library[t?.name]?.name ??
                            c.tr('trait.${t?.name ?? 'exile'}'),
                        t == null ? exile : traits.contains(t),
                        (value) => update(() {
                          if (t == null) {
                            exile = value;
                          } else if (value) {
                            traits.add(t);
                          } else {
                            traits.remove(t);
                          }
                        }),
                      ),
                    for (final k in library.values)
                      if (k.id != ScriptKeyword.resistanceId)
                        option(
                          'custom-${k.id}',
                          k.name,
                          custom.contains(k.id),
                          (v) => update(() {
                            if (v) {
                              custom.add(k.id);
                            } else {
                              custom.remove(k.id);
                            }
                          }),
                        ),
                    option(
                      'sweep',
                      c.tr('filter.sweep'),
                      sweep,
                      (v) => update(() => sweep = v),
                    ),
                    option(
                      'ramp',
                      c.tr('filter.ramp'),
                      ramp,
                      (v) => update(() => ramp = v),
                    ),
                    option(
                      'disrupt',
                      c.tr('filter.disrupt'),
                      disrupt,
                      (v) => update(() => disrupt = v),
                    ),
                  ],
                ),
                const Divider(),
                counter('intel', c.tr('effect.intel'), intel, (v) => intel = v),
                counter(
                  'resistance',
                  library['resistance']?.name ?? c.tr('trait.resistance'),
                  resistance,
                  (v) => resistance = v,
                  limit: 99,
                ),
                counter('armor', c.tr('trait.armor'), armor, (v) => armor = v),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => update(() {
                traits.clear();
                custom.clear();
                exile = sweep = ramp = disrupt = false;
                intel = armor = resistance = 0;
              }),
              child: Text(c.tr('filter.reset')),
            ),
            TextButton(
              onPressed: () => Navigator.pop(c),
              child: Text(c.tr('cancel')),
            ),
            FilledButton(
              key: const ValueKey('apply-keywords'),
              onPressed: () => Navigator.pop(c, filter),
              child: Text(c.tr('ui.results', total)),
            ),
          ],
        );
      },
    ),
  );
}
