import 'package:material_ui/material_ui.dart';

import '../../core/core.dart';
import '../../pack/card_draft.dart';
import '../../pack/kpack.dart';
import '../cards/art.dart';
import '../cards/battle_card.dart';
import '../setup.dart';
import '../style.dart';
import '../words.dart';
import 'controls.dart';

typedef CardSource = ({KPack pack, String id});

/// Keep the origin of an image or template together with the selection.
/// A standalone mod can have the same card IDs as the bundled collection.
Future<CardSource?> chooseCardSource(
  BuildContext context,
  KPack target, {
  String? forFaction,
}) => showDialog<CardSource>(
  context: context,
  builder: (_) => _SourcePicker(
    target: target,
    base: Words.of(context).base,
    faction: forFaction,
  ),
);

class _SourcePicker extends StatefulWidget {
  const _SourcePicker({required this.target, required this.base, this.faction});
  final KPack target, base;
  final String? faction;

  @override
  State<_SourcePicker> createState() => _SourcePickerState();
}

class _SourcePickerState extends State<_SourcePicker> {
  bool get templates => widget.faction != null;
  late bool bundled =
      templates ||
      !widget.target.rules.cards.keys.any(
        (id) => widget.target.artwork(id) != null,
      );
  final search = TextEditingController();
  CardKind? kind;
  final scroll = ScrollController();
  final _headerKey = GlobalKey();

  @override
  void dispose() {
    search.dispose();
    scroll.dispose();
    super.dispose();
  }

  void refresh() {
    if (scroll.hasClients) scroll.jumpTo(0);
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final source = bundled ? widget.base : widget.target;
    final words = search.text.trim().toLowerCase().split(RegExp(r'\s+'));
    final results = source.rules.cards.values.where((card) {
      if (kind != null && card.kind != kind) return false;
      if (templates
          ? !CardDraft.canUseTemplate(widget.target, card)
          : source.artwork(card.id) == null) {
        return false;
      }
      if (words.first.isEmpty) return true;
      final text = [
        card.id,
        source.name(card.id),
        source.name(card.faction),
        context.tr('kind.${card.kind.name}'),
        source.description(card.id),
      ].join(' ').toLowerCase();
      return words.every(text.contains);
    }).toList();
    final title = context.tr(
      templates ? 'editor.fromTemplate' : 'editor.reuse',
    );
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 820, maxHeight: 730),
        child: LayoutBuilder(
          builder: (context, box) {
            final short = box.maxHeight < 450;
            final wide = box.maxWidth > 540;
            final tabs = ChoiceStrip<bool>(
              values: const [true, false],
              label: (base) =>
                  context.tr(base ? 'editor.bundled' : 'editor.modSource'),
              selected: bundled,
              onChanged: (v) {
                bundled = v;
                refresh();
              },
            );
            final filters = Row(
              children: [
                Expanded(
                  child: TextField(
                    key: const ValueKey('source-search'),
                    controller: search,
                    textInputAction: TextInputAction.search,
                    onChanged: (v) => refresh(),
                    onSubmitted: (_) => FocusScope.of(context).unfocus(),
                    decoration: InputDecoration(
                      hintText: context.tr('editor.searchSource'),
                      hintStyle: const TextStyle(fontSize: 13),
                      prefixIcon: const Icon(Icons.search, size: 19),
                      prefixIconConstraints: const BoxConstraints(minWidth: 34),
                      suffixIcon: search.text.isEmpty
                          ? null
                          : IconButton(
                              tooltip: context.tr('editor.clearSearch'),
                              icon: const Icon(Icons.close, size: 18),
                              onPressed: () {
                                search.clear();
                                refresh();
                              },
                            ),
                    ),
                  ),
                ),
                const SizedBox(width: 9),
                SizedBox(
                  width: wide ? 144 : 99,
                  child: PickField<CardKind?>(
                    id: 'source-kind',
                    value: kind,
                    label: context.tr('editor.kind'),
                    options: [
                      null,
                      ...CardKind.values.where(
                        (k) => !templates || k != CardKind.headquarters,
                      ),
                    ],
                    name: (v) => v == null
                        ? context.tr('editor.anyKind')
                        : context.tr('kind.${v.name}'),
                    onChanged: (v) {
                      kind = v;
                      refresh();
                    },
                  ),
                ),
              ],
            );
            final header = Column(
              key: _headerKey,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        title,
                        style: heading(18),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (wide) SizedBox(width: 235, child: tabs),
                    IconButton(
                      tooltip: context.tr('close'),
                      icon: const Icon(Icons.close),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
                if (!wide) tabs,
                SizedBox(height: short ? 6 : 12),
                filters,
                Padding(
                  padding: EdgeInsets.symmetric(vertical: short ? 5 : 11),
                  child: Text(
                    templates
                        ? context.tr(
                            'editor.templateDest',
                            widget.target.name(widget.faction!),
                            results.length,
                          )
                        : context.tr('editor.artResults', results.length),
                    style: const TextStyle(color: Tone.secondary, fontSize: 13),
                  ),
                ),
              ],
            );
            return Padding(
              padding: EdgeInsets.symmetric(horizontal: wide ? 18 : 12),
              child: CustomScrollView(
                controller: scroll,
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                slivers: [
                  if (short)
                    SliverToBoxAdapter(child: header)
                  else
                    PinnedHeaderSliver(
                      child: ColoredBox(color: Tone.panel, child: header),
                    ),
                  if (results.isEmpty)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 24),
                        child: Center(
                          child: Text(context.tr('deck.emptySearch')),
                        ),
                      ),
                    )
                  else
                    SliverPadding(
                      padding: const EdgeInsets.only(bottom: 16),
                      sliver: SliverGrid.builder(
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount:
                              ((box.maxWidth - 12) / (templates ? 178 : 190))
                                  .round()
                                  .clamp(2, 5),
                          mainAxisSpacing: 12,
                          crossAxisSpacing: 10,
                          childAspectRatio: templates
                              ? BattleCardWidget.ratio
                              : illustrationRatio,
                        ),
                        itemCount: results.length,
                        itemBuilder: (context, index) {
                          final card = results[index], id = card.id;
                          return Stack(
                            fit: StackFit.expand,
                            children: [
                              if (templates)
                                BattleCardWidget(
                                  key: ValueKey((bundled, id)),
                                  pack: source,
                                  card: card,
                                  tilt: false,
                                  look: source.style(id).copyWith(foil: false),
                                )
                              else
                                ClipRRect(
                                  borderRadius: corners,
                                  child: CardArt(
                                    bytes: source.artwork(id),
                                    look: source.style(id),
                                    kind: card.kind,
                                    tint: factionColor(source, card.faction),
                                  ),
                                ),
                              if (!templates)
                                Align(
                                  alignment: Alignment.bottomCenter,
                                  child: Container(
                                    width: double.infinity,
                                    color: Colors.black54,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 4,
                                    ),
                                    child: Text(
                                      source.name(id),
                                      style: heading(12),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ),
                              Material(
                                color: Colors.transparent,
                                child: Semantics(
                                  label: source.name(id),
                                  button: true,
                                  child: InkWell(
                                    key: ValueKey(
                                      templates ? 'template-$id' : 'art-$id',
                                    ),
                                    onTap: () => Navigator.pop(context, (
                                      pack: source,
                                      id: id,
                                    )),
                                  ),
                                ),
                              ),
                            ],
                          );
                        },
                      ),
                    ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}
