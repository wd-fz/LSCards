import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/core.dart';
import '../../deck/deck.dart';
import '../../pack/kpack.dart';
import '../cards/battle_card.dart';
import '../style.dart';
import '../words.dart';

class Collection extends StatefulWidget {
  const Collection({
    super.key,
    required this.pack,
    required this.deck,
    required this.add,
    required this.inspect,
    required this.remove,
  });
  final KPack pack;
  final Deck deck;
  final ValueChanged<String> add, inspect, remove;

  @override
  State<Collection> createState() => _CollectionState();
}

class _CollectionState extends State<Collection> {
  final _search = TextEditingController();
  String? _faction;
  CardKind? _kind;
  int? _cost;
  late final List<CardDef> _pool =
      widget.pack.rules.cards.values.where((c) => c.collectible).toList()..sort(
        (a, b) =>
            a.cost == b.cost ? a.id.compareTo(b.id) : a.cost.compareTo(b.cost),
      );

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  bool _visible(CardDef card) {
    if (_faction != null && _faction != card.faction ||
        _kind != null && _kind != card.kind ||
        _cost != null && _cost != math.min(card.cost, 6)) {
      return false;
    }
    final query = _search.text.trim().toLowerCase();
    if (query.isEmpty) return true;
    return [
      card.id,
      widget.pack.name(card.id),
      widget.pack.description(card.id),
      widget.pack.name(card.faction),
      context.tr('kind.${card.kind.name}'),
      for (final trait in card.traits) context.tr('trait.${trait.name}'),
    ].join(' ').toLowerCase().contains(query);
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      final wide = c.maxWidth >= 775;
      final cards = _pool.where(_visible).toList();
      final counts = widget.deck.counts;
      final field = TextField(
        key: const ValueKey('find-card'),
        controller: _search,
        textInputAction: TextInputAction.search,
        onChanged: (_) => setState(() {}),
        decoration: InputDecoration(
          prefixIcon: const Icon(Icons.search, size: 21),
          hintText: context.tr('deck.search'),
          suffixIcon: _search.text.isEmpty
              ? null
              : IconButton(
                  onPressed: () => setState(_search.clear),
                  icon: const Icon(Icons.close, size: 19),
                ),
        ),
      );
      final filters = Row(
        children: [
          Expanded(
            flex: 12,
            child: _filter<String>(
              'faction',
              _faction,
              widget.pack.rules.factions.keys,
              (s) => widget.pack.name(s),
              (s) => _faction = s,
            ),
          ),
          const SizedBox(width: 7),
          Expanded(
            flex: 10,
            child: _filter<CardKind>(
              'kind',
              _kind,
              CardKind.values.where((k) => k != CardKind.headquarters),
              (k) => context.tr('kind.${k.name}'),
              (v) => _kind = v,
            ),
          ),
          const SizedBox(width: 7),
          Expanded(
            flex: 8,
            child: _filter<int>(
              'cost',
              _cost,
              List.generate(7, (i) => i),
              (n) => n == 6 ? '6+' : '$n',
              (v) => _cost = v,
            ),
          ),
        ],
      );
      final pad = c.maxWidth < 500 ? 12.0 : 21.0;
      return Column(
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(pad, 12, pad, 9),
            child: wide
                ? Row(
                    children: [
                      Expanded(child: field),
                      const SizedBox(width: 12),
                      SizedBox(width: 400, child: filters),
                    ],
                  )
                : Column(children: [field, const SizedBox(height: 7), filters]),
          ),
          Expanded(
            child: cards.isEmpty
                ? Center(
                    child: Text(
                      context.tr('deck.emptySearch'),
                      style: const TextStyle(color: Tone.secondary),
                    ),
                  )
                : GridView.builder(
                    key: PageStorageKey('pool-$_faction-$_kind-$_cost'),
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    padding: EdgeInsets.fromLTRB(pad, 8, pad, 25),
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: math.max(
                        2,
                        ((c.maxWidth - pad * 2 + 14) / 182).round(),
                      ),
                      mainAxisSpacing: 14,
                      crossAxisSpacing: 14,
                      childAspectRatio: .602,
                    ),
                    itemCount: cards.length,
                    itemBuilder: (context, i) {
                      final card = cards[i];
                      final qty = counts[card.id] ?? 0;
                      return Column(
                        children: [
                          Expanded(
                            child: MouseRegion(
                              cursor: SystemMouseCursors.click,
                              child: GestureDetector(
                                key: ValueKey('add-${card.id}'),
                                onTap: () => widget.add(card.id),
                                onLongPress: () => widget.inspect(card.id),
                                onSecondaryTap: () => widget.remove(card.id),
                                child: BattleCardWidget(
                                  pack: widget.pack,
                                  card: card,
                                  selected: qty > 0,
                                ),
                              ),
                            ),
                          ),
                          SizedBox(
                            height: 35,
                            child: Row(
                              children: [
                                _pill(
                                  'details-${card.id}',
                                  Icons.zoom_in,
                                  context.tr('deck.chooseCard'),
                                  () => widget.inspect(card.id),
                                ),
                                const Spacer(),
                                if (qty > 0)
                                  _pill(
                                    'less-${card.id}',
                                    Icons.remove,
                                    context.tr('deck.less'),
                                    () => widget.remove(card.id),
                                  ),
                                Text(
                                  '$qty/$copyLimit',
                                  style: figures(
                                    15,
                                    color: qty > 0 ? Tone.gold : Tone.dim,
                                  ),
                                ),
                                _pill(
                                  'more-${card.id}',
                                  Icons.add,
                                  context.tr('deck.add'),
                                  () => widget.add(card.id),
                                ),
                              ],
                            ),
                          ),
                        ],
                      );
                    },
                  ),
          ),
        ],
      );
    },
  );

  Widget _pill(String key, IconData icon, String label, VoidCallback onTap) =>
      IconButton(
        key: ValueKey(key),
        onPressed: onTap,
        padding: EdgeInsets.zero,
        tooltip: label,
        icon: Icon(icon, size: 18),
        constraints: const BoxConstraints.tightFor(width: 33, height: 34),
        style: IconButton.styleFrom(
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
      );

  Widget _filter<T extends Object>(
    String id,
    T? current,
    Iterable<T> values,
    String Function(T) name,
    ValueChanged<T?> set,
  ) {
    final options = values.toList();
    final label = context.tr('filter.$id');
    return PopupMenuButton<int>(
      key: ValueKey('filter-$id'),
      onSelected: (i) => setState(() => set(i < 0 ? null : options[i])),
      tooltip: label,
      itemBuilder: (context) => [
        PopupMenuItem(value: -1, child: Text(context.tr('all'))),
        for (final (i, value) in options.indexed)
          PopupMenuItem(value: i, child: Text(name(value))),
      ],
      child: Container(
        height: 42,
        padding: const EdgeInsets.only(left: 10, right: 5),
        decoration: BoxDecoration(
          color: Tone.ground,
          border: Border.all(color: current == null ? Tone.stroke : Tone.brass),
          borderRadius: corners,
        ),
        child: Row(
          children: [
            Expanded(
              child: FittedBox(
                alignment: Alignment.centerLeft,
                fit: BoxFit.scaleDown,
                child: Text(
                  current == null ? label : name(current),
                  style: TextStyle(
                    color: current == null ? Tone.secondary : Tone.gold,
                  ),
                ),
              ),
            ),
            const Icon(Icons.arrow_drop_down, size: 18),
          ],
        ),
      ),
    );
  }
}
