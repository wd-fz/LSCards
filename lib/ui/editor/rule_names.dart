import 'package:material_ui/material_ui.dart';

import '../../core/core.dart';
import '../../pack/kpack.dart';
import '../../pack/rule_names.dart';
import '../style.dart';
import '../words.dart';
import 'controls.dart';

export '../../pack/rule_names.dart' show RuleName;

/// Dialog routes capture inherited themes. Forward the draft to nested
/// pickers so they also see names created before the card's first save.
class DraftNames extends InheritedTheme {
  const DraftNames({
    super.key,
    required this.card,
    required this.title,
    required super.child,
  });
  final CardDef card;
  final String title;
  @override
  Widget wrap(BuildContext context, Widget child) =>
      DraftNames(card: card, title: title, child: child);
  @override
  bool updateShouldNotify(DraftNames oldWidget) =>
      card != oldWidget.card || title != oldWidget.title;
}

class RuleNameField extends StatelessWidget {
  const RuleNameField({
    super.key,
    required this.id,
    required this.kind,
    required this.pack,
    required this.value,
    required this.onChanged,
    required this.label,
  });
  final String id, label, value;
  final RuleName kind;
  final KPack pack;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final owner = context.dependOnInheritedWidgetOfExactType<DraftNames>();
    return BoundText(
      id: id,
      label: label,
      value: value,
      onChanged: onChanged,
      maxLength: 20,
      suffix: IconButton(
        key: ValueKey('$id-names'),
        tooltip: context.tr('names.pick'),
        icon: const Icon(Icons.list_alt_outlined),
        onPressed: () async {
          final entries = ruleNames(pack.rules, kind, draft: owner?.card);
          final chosen = await _select(context, entries, owner);
          if (context.mounted && chosen != null) onChanged(chosen);
        },
      ),
    );
  }

  Future<String?> _select(
    BuildContext context,
    List<RuleUsage> entries,
    DraftNames? owner,
  ) {
    var query = '';
    String cardName(String id) =>
        owner?.card.id == id ? owner!.title : pack.name(id);
    return showDialog<String>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) {
          final shown = entries
              .where(
                (item) =>
                    query.isEmpty ||
                    [
                      item.name,
                      ...item.readers.map(cardName),
                      ...item.writers.map(cardName),
                    ].join(' ').toLowerCase().contains(query),
              )
              .toList();
          return Dialog(
            insetPadding: const EdgeInsets.all(12),
            child: SizedBox(
              width: 480,
              height: 510,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 8, 5, 5),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            c.tr('names.${kind.name}'),
                            style: heading(17),
                          ),
                        ),
                        IconButton(
                          onPressed: () => Navigator.pop(c),
                          icon: const Icon(Icons.close),
                          tooltip: c.tr('cancel'),
                        ),
                      ],
                    ),
                  ),
                  if (entries.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 4,
                      ),
                      child: TextField(
                        decoration: InputDecoration(
                          isDense: true,
                          hintText: c.tr('names.search'),
                          prefixIcon: const Icon(Icons.search),
                        ),
                        onChanged: (v) =>
                            set(() => query = v.trim().toLowerCase()),
                      ),
                    ),
                  Expanded(
                    child: shown.isEmpty
                        ? Center(
                            child: Padding(
                              padding: const EdgeInsets.all(20),
                              child: Note(
                                c.tr(
                                  entries.isEmpty
                                      ? 'names.empty'
                                      : 'program.noResults',
                                ),
                              ),
                            ),
                          )
                        : ListView.builder(
                            padding: const EdgeInsets.all(10),
                            itemCount: shown.length,
                            itemBuilder: (c, i) {
                              final row = shown[i];
                              String cards(Set<String> ids) =>
                                  ids.map(cardName).join(c.tr('sep.list'));
                              return ListTile(
                                key: ValueKey('$id-use-${row.name}'),
                                selected: row.name == value,
                                title: Text(
                                  row.name,
                                  style: heading(
                                    16,
                                    color: row.name == value
                                        ? Tone.gold
                                        : Tone.mint,
                                  ),
                                ),
                                subtitle: Text(
                                  [
                                    if (row.writers.isNotEmpty)
                                      c.tr('names.define', cards(row.writers))
                                    else
                                      c.tr('names.unset'),
                                    if (row.readers.isNotEmpty)
                                      c.tr('names.read', cards(row.readers)),
                                  ].join('\n'),
                                  style: const TextStyle(
                                    color: Tone.secondary,
                                    fontSize: 13,
                                  ),
                                ),
                                trailing: const Icon(Icons.chevron_right),
                                onTap: () => Navigator.pop(c, row.name),
                              );
                            },
                          ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
