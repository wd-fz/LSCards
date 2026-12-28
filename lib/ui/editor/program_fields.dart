import 'package:material_ui/material_ui.dart';

import '../../core/core.dart';
import '../../pack/description.dart';
import '../../pack/kpack.dart';
import '../style.dart';
import '../words.dart';
import 'controls.dart';
import 'rule_names.dart';
import 'conversion_picker.dart';

part 'program_filter.dart';
part 'program_formula.dart';
part 'program_adjustment.dart';

/// Compact, searchable sheet for the long catalogues. Source indices stay
/// stable as the visible results are filtered, including on a phone.
class CatalogField<T extends Enum> extends StatelessWidget {
  const CatalogField({
    super.key,
    required this.id,
    required this.label,
    required this.options,
    required this.value,
    required this.name,
    required this.onChanged,
    required this.section,
    this.enabled,
  });
  final String id, label;
  final List<T> options;
  final T value;
  final String Function(T) name, section;
  final bool Function(T)? enabled;
  final ValueChanged<T> onChanged;

  Future<void> _choose(BuildContext context) async {
    var query = '';
    final next = await showDialog<T>(
      context: context,
      builder: (c) => Dialog(
        insetPadding: const EdgeInsets.all(12),
        child: SizedBox(
          width: 600,
          height: 570,
          child: StatefulBuilder(
            builder: (c, update) {
              final groups = <String, List<T>>{};
              for (final option in options) {
                final group = section(option);
                if (('$group ${name(option)} ${option.name}')
                    .toLowerCase()
                    .contains(query)) {
                  (groups[group] ??= []).add(option);
                }
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 14, 8, 4),
                    child: Row(
                      children: [
                        Expanded(
                          child: TextField(
                            key: ValueKey('$id-search'),
                            decoration: InputDecoration(
                              prefixIcon: const Icon(Icons.search),
                              labelText: c.tr('program.search', label),
                            ),
                            onChanged: (s) =>
                                update(() => query = s.trim().toLowerCase()),
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close),
                          tooltip: c.tr('cancel'),
                          onPressed: () => Navigator.pop(c),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: SingleChildScrollView(
                      key: ValueKey('$id-scroll-$query'),
                      padding: const EdgeInsets.fromLTRB(16, 6, 16, 18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (groups.isEmpty) Note(c.tr('program.noResults')),
                          for (final entry in groups.entries) ...[
                            SectionTitle(entry.key),
                            Wrap(
                              spacing: 7,
                              runSpacing: 7,
                              children: [
                                for (final option in entry.value)
                                  ChoiceChip(
                                    key: ValueKey('$id-${option.index}'),
                                    selected: option == value,
                                    selectedColor: Tone.mint,
                                    labelStyle: TextStyle(
                                      color: option == value
                                          ? Tone.deep
                                          : Tone.paper,
                                    ),
                                    showCheckmark: false,
                                    materialTapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                    label: Text(
                                      name(option),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    onSelected: enabled?.call(option) == false
                                        ? null
                                        : (_) => Navigator.pop(c, option),
                                  ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
    if (next != null && context.mounted) onChanged(next);
  }

  @override
  Widget build(BuildContext context) => InkWell(
    key: ValueKey(id),
    borderRadius: corners,
    onTap: () => _choose(context),
    child: InputDecorator(
      decoration: InputDecoration(
        labelText: label,
        floatingLabelBehavior: FloatingLabelBehavior.always,
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              name(value),
              overflow: TextOverflow.ellipsis,
              style: heading(15, color: Tone.gold, spacing: .3),
            ),
          ),
          const Icon(Icons.search, size: 20, color: Tone.secondary),
        ],
      ),
    ),
  );
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.title, {super.key});
  final String title;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 14, bottom: 9),
    child: Row(
      children: [
        Flexible(
          child: Text(title, style: heading(13, color: Tone.mint)),
        ),
        const SizedBox(width: 12),
        const Expanded(child: Divider(height: 1)),
      ],
    ),
  );
}

/// Show a filled-in expression as a single line item, with a separate clear
/// affordance. Dismissing the nested editor keeps the last accepted value.
class ProgramField extends StatelessWidget {
  const ProgramField({
    super.key,
    required this.id,
    required this.label,
    required this.onTap,
    this.value,
    this.onClear,
    this.icon = Icons.tune,
    this.emphasize = false,
  });
  final String id, label;
  final String? value;
  final VoidCallback onTap;
  final VoidCallback? onClear;
  final IconData icon;
  final bool emphasize;
  @override
  Widget build(BuildContext context) {
    final active = value != null || emphasize;
    return Material(
      color: Tone.ground,
      shape: RoundedRectangleBorder(
        borderRadius: corners,
        side: BorderSide(color: active ? Tone.outline : Tone.stroke),
      ),
      child: InkWell(
        key: ValueKey(id),
        onTap: onTap,
        borderRadius: corners,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
          child: Row(
            children: [
              Icon(icon, size: 19, color: active ? Tone.mint : Tone.secondary),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: heading(
                        13,
                        color: active ? Tone.mint : Tone.paper,
                        spacing: .2,
                      ),
                    ),
                    if (value != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          value!,
                          style: const TextStyle(fontSize: 13, height: 1.35),
                        ),
                      ),
                  ],
                ),
              ),
              if (value != null && onClear != null)
                IconButton(
                  key: ValueKey('$id-clear'),
                  tooltip: context.tr('program.clear'),
                  onPressed: onClear,
                  icon: const Icon(Icons.close, size: 18),
                )
              else
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 5, horizontal: 6),
                  child: Icon(
                    Icons.chevron_right,
                    size: 18,
                    color: Tone.secondary,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

String effectSection(BuildContext c, EffectType t) {
  final id = switch (t) {
    EffectType.damage ||
    EffectType.barrage ||
    EffectType.destroy ||
    EffectType.erase ||
    EffectType.distribute ||
    EffectType.fight ||
    EffectType.volley ||
    EffectType.split ||
    EffectType.heal => 'combat',
    EffectType.draw ||
    EffectType.create ||
    EffectType.shuffleIn ||
    EffectType.seek ||
    EffectType.discard ||
    EffectType.modifyCards ||
    EffectType.topDeck ||
    EffectType.discover => 'pile',
    EffectType.credits ||
    EffectType.capacity ||
    EffectType.filledCapacity ||
    EffectType.destroyCapacity ||
    EffectType.income ||
    EffectType.nextCredits ||
    EffectType.setCapacity ||
    EffectType.skipTurn ||
    EffectType.skipDraw ||
    EffectType.orderDiscount => 'economy',
    EffectType.convert ||
    EffectType.recall ||
    EffectType.retreat ||
    EffectType.redeploy ||
    EffectType.control ||
    EffectType.summon ||
    EffectType.reinforce ||
    EffectType.duplicate => 'formation',
    EffectType.mark ||
    EffectType.pieceMark ||
    EffectType.select ||
    EffectType.remember ||
    EffectType.eraseRemembered ||
    EffectType.cancel ||
    EffectType.redirect ||
    EffectType.victory ||
    EffectType.passive => 'rule',
    _ => 'status',
  };
  return c.tr('program.section.$id');
}
