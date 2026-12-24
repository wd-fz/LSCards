import 'package:material_ui/material_ui.dart';

import '../../pack/kpack.dart';
import '../cards/art.dart';
import '../cards/battle_card.dart';
import '../style.dart';
import '../words.dart';
import 'controls.dart';

class CardLibrary extends StatefulWidget {
  const CardLibrary({
    super.key,
    required this.pack,
    required this.id,
    required this.select,
    required this.create,
    required this.faction,
    required this.filter,
  });
  final KPack pack;
  final String? id, faction;
  final ValueChanged<String?> filter;
  final ValueChanged<String> select;
  final VoidCallback create;
  @override
  State<CardLibrary> createState() => _CardLibraryState();
}

class _CardLibraryState extends State<CardLibrary> {
  String _query = '';
  @override
  Widget build(BuildContext context) {
    final p = widget.pack;
    final pool = p.rules.cards.values
        .where((c) => widget.faction == null || c.faction == widget.faction)
        .where(
          (c) => [
            p.name(c.id),
            c.id,
            p.name(c.faction),
            context.tr('kind.${c.kind.name}'),
          ].join(' ').toLowerCase().contains(_query),
        )
        .toList();
    return Material(
      color: const Color(0xc90c1d1e),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 14, 12, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                FilledButton.icon(
                  key: const ValueKey('new-card'),
                  onPressed: widget.create,
                  icon: const Icon(Icons.add),
                  label: Text(context.tr('editor.new')),
                ),
                const SizedBox(height: 10),
                PickField<String>(
                  id: 'card-filter',
                  label: context.tr('editor.faction'),
                  value: widget.faction ?? '',
                  name: (id) =>
                      id.isEmpty ? context.tr('mod.allFactions') : p.name(id),
                  options: ['', ...p.rules.factions.keys],
                  onChanged: (id) => widget.filter(id.isEmpty ? null : id),
                ),
                const SizedBox(height: 10),
                TextField(
                  key: const ValueKey('editor-search'),
                  decoration: InputDecoration(
                    hintText: context.tr('editor.find'),
                    prefixIcon: const Icon(Icons.search, size: 19),
                    hintStyle: const TextStyle(fontSize: 13),
                  ),
                  onChanged: (v) =>
                      setState(() => _query = v.trim().toLowerCase()),
                ),
              ],
            ),
          ),
          Expanded(
            child: pool.isEmpty
                ? Center(child: Text(context.tr('deck.emptySearch')))
                : ListView.builder(
                    itemCount: pool.length,
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    itemBuilder: (context, i) {
                      final card = pool[i], id = card.id;
                      final selected = id == widget.id;
                      final tint = factionColor(p, card.faction);
                      return Material(
                        color: selected ? Tone.high : Colors.transparent,
                        child: InkWell(
                          key: ValueKey('catalog-$id'),
                          onTap: () => widget.select(id),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              border: Border(
                                left: BorderSide(
                                  color: selected
                                      ? Tone.gold
                                      : Colors.transparent,
                                  width: 3,
                                ),
                              ),
                            ),
                            child: Row(
                              children: [
                                ClipRRect(
                                  borderRadius: corners,
                                  child: SizedBox(
                                    width: 55,
                                    height: 44,
                                    child: CardArt(
                                      bytes: p.artwork(id),
                                      kind: card.kind,
                                      look: p.style(id),
                                      tint: tint,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        p.name(id),
                                        style: heading(
                                          14,
                                          color: selected
                                              ? Tone.gold
                                              : Tone.paper,
                                          spacing: .1,
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      const SizedBox(height: 5),
                                      Text(
                                        '${context.tr('kind.${card.kind.name}')}  ·  ${p.name(card.faction)}',
                                        style: TextStyle(
                                          color: tint,
                                          fontSize: 11,
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ],
                                  ),
                                ),
                                if (card.collectible)
                                  Text(
                                    '${card.cost}',
                                    style: figures(16, color: Tone.secondary),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
