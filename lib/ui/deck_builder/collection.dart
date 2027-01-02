import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/core.dart';
import '../../deck/deck.dart';
import '../../deck/edit.dart';
import '../../pack/kpack.dart';
import '../cards/battle_card.dart';
import '../style.dart';
import '../words.dart';
import 'keyword_filter.dart';

/// Lower case, with full-width letters and digits from an IME made plain.
String _plain(String text) => String.fromCharCodes(
  text.runes.map(
    (c) => c == 0x3000
        ? 0x20
        : c >= 0xff01 && c <= 0xff5e
        ? c - 0xfee0
        : c,
  ),
).toLowerCase();

/// Titles such as SCP-173 or MTF Alpha-1 are found with or without the
/// hyphen, middle dot and spaces.
String _compact(String text) =>
    _plain(text).replaceAll(RegExp(r'[\s\-\u2010-\u2014\u00b7\u30fb_]'), '');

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
  final _searchRow = GlobalKey();
  String? _faction;
  final _kinds = <CardKind>{};
  final _rarities = <Rarity>{};
  final _costs = <int>{};
  KeywordFilter _keywords = const KeywordFilter();
  bool _added = false;
  int _sort = 0;
  void _clear() => setState(() {
    _search.clear();
    _faction = null;
    _kinds.clear();
    _rarities.clear();
    _costs.clear();
    _added = false;
    _keywords = const KeywordFilter();
  });
  void _toggle<T>(Set<T> set, T? v) {
    if (v == null) {
      set.clear();
    } else if (!set.add(v)) {
      set.remove(v);
    }
  }

  final _searchText = <String, String>{};
  final _searchTitle = <String, String>{};
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _searchText.clear();
    _searchTitle.clear();
  }

  @override
  void didUpdateWidget(Collection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.pack != widget.pack) {
      _searchText.clear();
      _searchTitle.clear();
      _pool = _collectibleCards();
    }
    final rules = widget.pack.rules;
    final ally = widget.deck.partner(rules);
    if ((oldWidget.deck.faction != widget.deck.faction ||
            oldWidget.deck.partner(rules) != ally) &&
        _faction != widget.deck.faction &&
        _faction != ally) {
      _faction = null;
    }
  }

  late List<CardDef> _pool = _collectibleCards();
  List<CardDef> _collectibleCards() =>
      widget.pack.rules.cards.values.where((c) => c.collectible).toList()..sort(
        (a, b) =>
            a.cost == b.cost ? a.id.compareTo(b.id) : a.cost.compareTo(b.cost),
      );

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  bool _visible(CardDef card, String query) {
    if (card.eliteOutside(widget.deck.faction) ||
        _faction != null && !card.belongsTo(_faction!) ||
        _kinds.isNotEmpty && !_kinds.contains(card.kind) ||
        _rarities.isNotEmpty && !_rarities.contains(card.rarity) ||
        _added && !widget.deck.counts.containsKey(card.id) ||
        _costs.isNotEmpty && !_costs.contains(math.min(card.cost, 6))) {
      return false;
    }
    if (query.isEmpty) return true;
    final text = _searchText[card.id] ??= _plain(
      [
        card.id,
        widget.pack.name(card.id),
        widget.pack.lookup('alias.${card.id}') ?? '',
        widget.pack.description(card.id),
        for (final id in card.keywordLevels.keys) ...[
          id,
          widget.pack.rules.keywords[id]?.name ?? '',
          widget.pack.rules.keywords[id]?.description ?? '',
        ],
        widget.pack.name(card.faction),
        if (card.exile.isNotEmpty) widget.pack.name(card.exile),
        if (card.clearsBoard) context.tr('filter.sweep'),
        if (card.addsSlots) context.tr('filter.ramp'),
        if (card.destroysSlots) context.tr('filter.disrupt'),
        context.tr('kind.${card.kind.name}'),
        context.tr('rarity.${card.rarity.name}'),
        for (final trait in card.traits) context.tr('trait.${trait.name}'),
      ].join(' '),
    );
    final title = _searchTitle[card.id] ??= _compact(
      '${card.id}\n${widget.pack.name(card.id)}\n'
      '${widget.pack.lookup('alias.${card.id}') ?? ''}',
    );
    bool matches(String part) {
      final code = _compact(part);
      return text.contains(part) || code.isNotEmpty && title.contains(code);
    }

    return matches(query) || query.split(RegExp(r'\s+')).every(matches);
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      final wide = c.maxWidth >= 775;
      final partners = widget.deck.partners(widget.pack.rules);
      final main = widget.deck.faction;
      bool available(CardDef c) =>
          _faction != null ||
          partners == null ||
          c.belongsTo(main) ||
          c.nations.any(partners.contains);
      final query = _plain(_search.text).trim();
      final pool = _pool
          .where(available)
          .where((card) => _visible(card, query))
          .toList();
      final filtered = pool.where(_keywords.matches);
      final cards = [
        ...filtered.where((c) => c.belongsTo(main)),
        ...filtered.where((c) => !c.belongsTo(main)),
      ];
      if (_sort != 0) {
        cards.sort((a, b) {
          if (_sort == 1) {
            return widget.pack.name(a.id).compareTo(widget.pack.name(b.id));
          }
          final cmp = b.rarity.index.compareTo(a.rarity.index);
          return cmp != 0 ? cmp : a.cost.compareTo(b.cost);
        });
      }
      final counts = widget.deck.counts;
      final field = Row(
        key: _searchRow,
        children: [
          Expanded(
            child: TextField(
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
            ),
          ),
          const SizedBox(width: 6),
          OutlinedButton.icon(
            key: const ValueKey('keyword-filter'),
            style: OutlinedButton.styleFrom(
              foregroundColor: _keywords.count == 0 ? Tone.paper : Tone.gold,
              padding: const EdgeInsets.symmetric(horizontal: 9),
            ),
            onPressed: () async {
              final next = await selectKeywords(context, _keywords, pool);
              if (mounted && next != null) setState(() => _keywords = next);
            },
            icon: const Icon(Icons.tune, size: 18),
            label: Text(
              _keywords.count == 0
                  ? context.tr('filter.keywords')
                  : '${context.tr('filter.keywords')} ${_keywords.count}',
            ),
          ),
        ],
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
              _kinds.lastOrNull,
              CardKind.values.where((k) => k != CardKind.headquarters),
              (k) => context.tr('kind.${k.name}'),
              (v) => _toggle(_kinds, v),
            ),
          ),
          const SizedBox(width: 7),
          Expanded(
            flex: 10,
            child: _filter<Rarity>(
              'rarity',
              _rarities.lastOrNull,
              Rarity.values,
              (r) => context.tr('rarity.${r.name}'),
              (v) => _toggle(_rarities, v),
            ),
          ),
          const SizedBox(width: 7),
          Expanded(
            flex: 8,
            child: PopupMenuButton<int>(
              tooltip: context.tr('ui.sort'),
              onSelected: (v) => setState(() => _sort = v),
              itemBuilder: (_) => [
                for (final (i, id) in ['byCost', 'byName', 'byRarity'].indexed)
                  CheckedPopupMenuItem(
                    value: i,
                    checked: i == _sort,
                    child: Text(context.tr('ui.$id')),
                  ),
              ],
              child: SizedBox(
                height: 44,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(context.tr('ui.sort')),
                ),
              ),
            ),
          ),
        ],
      );
      final pad = c.maxWidth < 500 ? 12.0 : 21.0;
      const spacing = 14.0, controls = 46.0;
      final span = c.maxWidth - pad * 2 + spacing;
      final columns = math.max(
        1,
        math.min((span / 136).floor(), math.max(2, (span / 182).round())),
      );
      final cardWidth = span / columns - spacing;
      final hasFilter =
          _keywords.count != 0 ||
          _costs.isNotEmpty ||
          _kinds.isNotEmpty ||
          _rarities.isNotEmpty ||
          _faction != null ||
          _search.text.isNotEmpty ||
          _added;
      Widget chip(String name, VoidCallback remove) => Padding(
        padding: const EdgeInsets.only(right: 6),
        child: InputChip(label: Text(name), onDeleted: () => setState(remove)),
      );
      final choices = SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (var i = 0; i <= 6; i++)
              Padding(
                padding: const EdgeInsets.only(right: 4),
                child: FilterChip(
                  key: ValueKey('cost-$i'),
                  showCheckmark: false,
                  label: Text(i == 6 ? '6+' : '$i'),
                  onSelected: (_) => setState(() => _toggle(_costs, i)),
                  selected: _costs.contains(i),
                ),
              ),
            FilterChip(
              label: Text(context.tr('ui.inDeck')),
              selected: _added,
              onSelected: (v) => setState(() => _added = v),
            ),
          ],
        ),
      );
      return Column(
        children: [
          ConstrainedBox(
            constraints: BoxConstraints(maxHeight: c.maxHeight * .48),
            child: SingleChildScrollView(
              child: Padding(
                padding: EdgeInsets.fromLTRB(pad, 6, pad, 4),
                child: Column(
                  children: [
                    // IME insets change the height while editing. Keep a narrow
                    // search field on its own row and its EditableText mounted.
                    if (wide)
                      Row(
                        children: [
                          Expanded(flex: 3, child: field),
                          const SizedBox(width: 8),
                          Expanded(flex: 5, child: filters),
                        ],
                      )
                    else ...[
                      field,
                      const SizedBox(height: 6),
                      filters,
                    ],
                    choices,
                    Row(
                      children: [
                        Text(
                          context.tr('ui.results', cards.length),
                          style: const TextStyle(
                            color: Tone.secondary,
                            fontSize: 13,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              children: [
                                if (_keywords.count != 0)
                                  chip(
                                    _keywords.labels(context).join(' · '),
                                    () => _keywords = const KeywordFilter(),
                                  ),
                                for (final n in _costs)
                                  chip(
                                    '$n${n == 6 ? '+' : ''}',
                                    () => _costs.remove(n),
                                  ),
                                for (final k in _kinds)
                                  chip(
                                    context.tr('kind.${k.name}'),
                                    () => _kinds.remove(k),
                                  ),
                                for (final r in _rarities)
                                  chip(
                                    context.tr('rarity.${r.name}'),
                                    () => _rarities.remove(r),
                                  ),
                                if (_faction != null)
                                  chip(
                                    widget.pack.name(_faction!),
                                    () => _faction = null,
                                  ),
                              ],
                            ),
                          ),
                        ),
                        if (hasFilter)
                          TextButton(
                            key: const ValueKey('clear-filters'),
                            onPressed: _clear,
                            child: Text(context.tr('ui.clear')),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
          Expanded(
            child: cards.isEmpty
                ? Center(
                    child: Text(
                      context.tr(
                        _rarities.length == 1 &&
                                _rarities.contains(Rarity.elite) &&
                                _faction != null &&
                                _faction != widget.deck.faction
                            ? 'deck.noAllyElites'
                            : 'deck.emptySearch',
                      ),
                      style: const TextStyle(color: Tone.secondary),
                    ),
                  )
                : GridView.builder(
                    key: ValueKey(
                      'pool-$_faction-$_kinds-$_costs-$_rarities-$_sort-$_added-${_keywords.labels(context).join(',')}-${_search.text}',
                    ),
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    padding: EdgeInsets.fromLTRB(pad, 8, pad, 25),
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: columns,
                      mainAxisSpacing: spacing,
                      crossAxisSpacing: spacing,
                      mainAxisExtent:
                          cardWidth / BattleCardWidget.ratio + controls,
                    ),
                    itemCount: cards.length,
                    itemBuilder: (context, i) {
                      final card = cards[i];
                      final qty = counts[card.id] ?? 0;
                      final allowed =
                          widget.deck.additionIssue(
                            widget.pack.rules,
                            card.id,
                          ) ==
                          null;
                      return Column(
                        children: [
                          Expanded(
                            child: MouseRegion(
                              cursor: SystemMouseCursors.click,
                              child: GestureDetector(
                                key: ValueKey('add-${card.id}'),
                                onTap: () => widget.inspect(card.id),
                                onLongPress: () => widget.inspect(card.id),
                                onSecondaryTap: () => widget.inspect(card.id),
                                child: BattleCardWidget(
                                  pack: widget.pack,
                                  card: card,
                                  selected: qty > 0,
                                ),
                              ),
                            ),
                          ),
                          SizedBox(
                            height: controls,
                            child: Row(
                              children: [
                                _pill(
                                  'less-${card.id}',
                                  Icons.remove,
                                  context.tr('deck.less'),
                                  qty > 0 ? () => widget.remove(card.id) : null,
                                ),
                                Expanded(
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text(
                                      '$qty/${card.copyLimit}',
                                      style: figures(
                                        15,
                                        color: qty > 0 ? Tone.gold : Tone.dim,
                                      ),
                                    ),
                                  ),
                                ),
                                _pill(
                                  'more-${card.id}',
                                  Icons.add,
                                  context.tr('deck.add'),
                                  allowed ? () => widget.add(card.id) : null,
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

  Widget _pill(String key, IconData icon, String label, VoidCallback? onTap) =>
      IconButton(
        key: ValueKey(key),
        onPressed: onTap,
        padding: EdgeInsets.zero,
        tooltip: label,
        icon: Icon(icon, size: 18),
        constraints: const BoxConstraints.tightFor(width: 44, height: 44),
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
    final paired =
        id == 'faction' && widget.deck.partner(widget.pack.rules) != null;
    final label = context.tr(paired ? 'filter.coalition' : 'filter.$id');
    return PopupMenuButton<int>(
      key: ValueKey('filter-$id'),
      onSelected: (i) => setState(() => set(i < 0 ? null : options[i])),
      tooltip: label,
      itemBuilder: (context) => [
        PopupMenuItem(
          value: -1,
          child: Text(paired ? label : context.tr('all')),
        ),
        for (final (i, value) in options.indexed)
          PopupMenuItem(
            value: i,
            child: id == 'faction'
                ? Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(name(value)),
                      Text(
                        context.tr(
                          widget.pack.rules.factions[value]?.allyOnly == true
                              ? 'deck.allyOnly'
                              : 'deck.mainOnly',
                        ),
                        style: const TextStyle(
                          fontSize: 11,
                          color: Tone.secondary,
                        ),
                      ),
                    ],
                  )
                : Text(name(value)),
          ),
      ],
      child: Container(
        height: 42,
        padding: const EdgeInsets.only(left: 10, right: 5),
        decoration: BoxDecoration(
          color: Tone.ground,
          border: Border.all(
            color: current == null ? Tone.outline : Tone.brass,
          ),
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
