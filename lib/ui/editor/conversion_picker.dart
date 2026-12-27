import 'package:material_ui/material_ui.dart';

import '../../core/core.dart';
import '../../pack/kpack.dart';
import '../style.dart';
import '../words.dart';

Future<String?> pickConversionResult(
  BuildContext context,
  KPack pack,
  Iterable<CardDef> candidates,
  String? selected,
) {
  var query = '';
  return showDialog<String>(
    context: context,
    builder: (c) => Dialog(
      insetPadding: const EdgeInsets.all(14),
      child: SizedBox(
        width: 460,
        height: 478,
        child: StatefulBuilder(
          builder: (c, update) {
            final matches = candidates
                .where(
                  (card) => '${pack.name(card.id)} ${card.id}'
                      .toLowerCase()
                      .contains(query),
                )
                .toList();
            return Column(
              children: [
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextField(
                          key: const ValueKey('convert-search'),
                          decoration: InputDecoration(
                            prefixIcon: const Icon(Icons.search),
                            labelText: c.tr('editor.convertSearch'),
                          ),
                          onChanged: (v) =>
                              update(() => query = v.toLowerCase().trim()),
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.pop(c),
                        tooltip: c.tr('cancel'),
                        icon: const Icon(Icons.close),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: ListView.builder(
                    itemCount: matches.length,
                    itemBuilder: (c, i) {
                      final card = matches[i];
                      return ListTile(
                        key: ValueKey('convert-to-${card.id}'),
                        leading: Text(
                          '${card.cost}',
                          style: heading(18, color: Tone.gold),
                        ),
                        title: Text(pack.name(card.id)),
                        subtitle: Text(
                          '${c.tr('kind.${card.kind.name}')} · ${card.id}',
                        ),
                        trailing: card.id == selected
                            ? const Icon(Icons.check)
                            : null,
                        onTap: () => Navigator.pop(c, card.id),
                      );
                    },
                  ),
                ),
              ],
            );
          },
        ),
      ),
    ),
  );
}
