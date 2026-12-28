import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../ai/opponent.dart';
import '../core/core.dart';
import '../deck/deck.dart';
import '../deck/edit.dart';
import '../pack/kpack.dart';
import '../state/desk.dart';
import '../state/match_controller.dart';
import 'cards/art.dart';
import 'cards/battle_card.dart';
import 'cards/faction_mark.dart';
import 'style.dart';
import 'training.dart';
import 'words.dart';

/// Seeds are sampled once outside the rules engine and retained in each replay.
Lineup freshLineup(
  Deck a,
  Deck b,
  MatchMode mode,
  Difficulty difficulty, {
  Side? first = Side.a,
}) {
  final seed = DateTime.now().microsecondsSinceEpoch & XorShift32.mask;
  return Lineup(
    a: a,
    b: b,
    mode: mode,
    difficulty: difficulty,
    first: first ?? Side.values[XorShift32(seed).take(2).$1],
    seed: seed,
  );
}

enum _Opening { first, random, second }

class SortieSetup extends ConsumerStatefulWidget {
  const SortieSetup({super.key, required this.desk});
  final Desk desk;
  @override
  ConsumerState<SortieSetup> createState() => _SortieSetupState();
}

class _SortieSetupState extends ConsumerState<SortieSetup> {
  Desk get desk => widget.desk;
  late final _pool = desk.playable;
  late Deck _a = _pool.first;
  late Deck _b =
      _pool.where((d) => d.faction != _a.faction).firstOrNull ?? _pool.last;
  MatchMode _mode = MatchMode.practice;
  Difficulty _level = Difficulty.officer;
  _Opening _opening = _Opening.first;
  @override
  void initState() {
    super.initState();
    final setup = desk.lastSetup;
    if (setup == null) return;
    _mode = setup['mode'] == 'hotseat' ? MatchMode.hotseat : MatchMode.practice;
    _level =
        Difficulty.values.where((v) => v.name == setup['level']).firstOrNull ??
        _level;
    _opening =
        _Opening.values.where((v) => v.name == setup['opening']).firstOrNull ??
        _opening;
    Deck? restore(String seat) => _pool
        .where(
          (d) =>
              d.name == setup[seat] &&
              d.faction == setup['${seat}Nation'] &&
              desk.saved.contains(d) == setup['${seat}Saved'],
        )
        .firstOrNull;
    final a = restore('a'), b = restore('b');
    if (a == null || b == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) notice(context, context.tr('ui.fallback'));
      });
    }
    _a = a ?? _a;
    _b = b ?? _b;
  }

  Future<void> _start() async {
    try {
      await ref.read(deskProvider.notifier).remember({
        'mode': _mode.name,
        'level': _level.name,
        'opening': _opening.name,
        'a': _a.name,
        'aNation': _a.faction,
        'aSaved': desk.saved.contains(_a),
        'b': _b.name,
        'bNation': _b.faction,
        'bSaved': desk.saved.contains(_b),
      });
    } catch (_) {
      if (mounted) notice(context, context.tr('settings.fail'));
    }
    if (mounted) {
      Navigator.pop(
        context,
        freshLineup(
          _a,
          _b,
          _mode,
          _level,
          first: switch (_opening) {
            _Opening.first => Side.a,
            _Opening.second => Side.b,
            _Opening.random => null,
          },
        ),
      );
    }
  }

  bool get _local => _mode == MatchMode.hotseat;

  @override
  Widget build(BuildContext context) {
    final modes = ChoiceStrip<MatchMode>(
      values: const [MatchMode.practice, MatchMode.hotseat],
      selected: _mode,
      label: (m) => context.tr(m.name),
      icon: (m) => m == MatchMode.hotseat
          ? Icons.groups_2_outlined
          : Icons.smart_toy_outlined,
      onChanged: (m) => setState(() => _mode = m),
    );
    final level = ChoiceStrip<Difficulty>(
      values: Difficulty.values,
      label: (l) => context.tr('difficulty.${l.name}'),
      selected: _level,
      onChanged: (l) => setState(() => _level = l),
    );
    final opening = DropdownButtonHideUnderline(
      child: DropdownButton<_Opening>(
        key: const ValueKey('opening-order'),
        value: _opening,
        style: heading(14, color: Tone.gold),
        items: [
          for (final item in _Opening.values)
            DropdownMenuItem(
              value: item,
              child: Text(
                context.tr(
                  _local && item != _Opening.random
                      ? 'setup.hotseat.${item.name}'
                      : 'setup.${item.name}',
                ),
              ),
            ),
        ],
        onChanged: (choice) {
          if (choice != null) setState(() => _opening = choice);
        },
      ),
    );
    final enter = FilledButton.icon(
      key: const ValueKey('enter-battle'),
      onPressed: _start,
      label: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(context.tr(desk.pending ? 'ui.abandon' : 'battle.enter')),
      ),
      icon: const Icon(Icons.double_arrow_rounded),
    );
    final size = MediaQuery.sizeOf(context);
    final short = ScreenSize.of(size) == ScreenSize.short && size.width >= 500;
    final tight = size.height < 650;
    final compact = !short && size.width < 600;
    final info = Text(
      context.tr(_local ? 'setup.two' : 'setup.ai'),
      style: const TextStyle(color: Tone.secondary),
      textAlign: TextAlign.center,
    );
    final bannerHeight = short
        ? (size.height * .355).clamp(113.0, 180.0)
        : tight
        ? 131.0
        : 232.0;
    return FieldPage(
      title: context.tr('start'),
      subtitle: 'DEPLOYMENT',
      actions: const [TrainingLink()],
      body: Center(
        child: SingleChildScrollView(
          padding: EdgeInsets.symmetric(
            horizontal: 18,
            vertical: tight ? 6 : 15,
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 812),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (desk.pending)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(
                      desk.summary == null
                          ? context.tr('ui.replaceLegacy')
                          : context.tr('ui.replace', desk.summary!.turn),
                      style: heading(15, color: Tone.gold),
                    ),
                  ),

                ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: short ? 620 : 470),
                  child: short
                      ? Row(
                          children: [
                            Expanded(child: modes),
                            const SizedBox(width: 16),
                            opening,
                          ],
                        )
                      : modes,
                ),
                if (!tight) ...[const SizedBox(height: 12), info],
                SizedBox(
                  height: tight
                      ? 9
                      : compact
                      ? 20
                      : 32,
                ),
                if (compact) ...[
                  _banner(true, tight ? 112 : 127),
                  const SizedBox(height: 10),
                  _banner(false, tight ? 112 : 127),
                ] else
                  Row(
                    children: [
                      Expanded(child: _banner(true, bannerHeight)),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        child: Text('VS', style: figures(25, color: Tone.gold)),
                      ),
                      Expanded(child: _banner(false, bannerHeight)),
                    ],
                  ),
                if (short) ...[
                  const SizedBox(height: 13),
                  Row(
                    children: [
                      if (!_local) ...[
                        if (size.width >= 710) ...[
                          Text(context.tr('difficulty')),
                          const SizedBox(width: 10),
                        ],
                        Expanded(flex: 5, child: level),
                      ] else
                        Expanded(flex: 5, child: info),
                      const SizedBox(width: 20),
                      Expanded(
                        flex: 3,
                        child: SizedBox(height: 48, child: enter),
                      ),
                    ],
                  ),
                  if (!_local)
                    Text(
                      context.tr('ui.${_level.name}'),
                      style: const TextStyle(
                        color: Tone.secondary,
                        fontSize: 13,
                      ),
                    ),
                ] else ...[
                  if (!_local) ...[
                    SizedBox(height: tight ? 10 : 20),
                    if (!tight) ...[
                      Text(
                        context.tr('difficulty'),
                        style: const TextStyle(color: Tone.secondary),
                      ),
                      const SizedBox(height: 8),
                    ],
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 360),
                      child: level,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      context.tr('ui.${_level.name}'),
                      style: const TextStyle(
                        color: Tone.secondary,
                        fontSize: 13,
                      ),
                    ),
                  ],
                  SizedBox(
                    height: tight
                        ? 10
                        : compact
                        ? 18
                        : 30,
                  ),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 360),
                    child: Row(
                      children: [
                        opening,
                        const SizedBox(width: 16),
                        Expanded(child: SizedBox(height: 50, child: enter)),
                      ],
                    ),
                  ),
                  if (!tight) ...[
                    const SizedBox(height: 12),
                    Text(
                      context.tr('ui.sortieHelp'),
                      style: const TextStyle(color: Tone.dim, fontSize: 12),
                    ),
                  ],
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _banner(bool sideA, double height) {
    final deck = sideA ? _a : _b;
    final faction = deck.faction;
    final tint = factionColor(desk.pack, faction);
    final label = sideA
        ? (_local ? 'deckA' : 'yourDeck')
        : (_local ? 'deckB' : 'rivalDeck');
    final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
    return SizedBox(
      height: height + 76 * (scale - 1).clamp(0.0, double.infinity),
      child: ClipRRect(
        borderRadius: corners,
        child: Stack(
          fit: StackFit.expand,
          children: [
            CardArt(
              bytes: desk.pack.artwork(faction),
              look: desk.pack.style(faction),
              kind: CardKind.headquarters,
              tint: tint,
            ),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0x2907181a), Color(0xf9091617)],
                ),
              ),
            ),
            Material(
              color: Colors.transparent,
              child: InkWell(
                key: ValueKey(sideA ? 'choose-a' : 'choose-b'),
                onTap: () => _pick(sideA),
                child: Container(
                  decoration: BoxDecoration(
                    border: Border.all(
                      color: sideA && !_local
                          ? Tone.gold
                          : tint.withValues(alpha: .78),
                      width: sideA && !_local ? 2 : 1,
                    ),
                    borderRadius: corners,
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 13,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          DecoratedBox(
                            decoration: BoxDecoration(
                              color: Tone.deep.withValues(alpha: .93),
                              borderRadius: corners,
                            ),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 5,
                              ),
                              child: Text(
                                context.tr(label),
                                style: heading(
                                  13,
                                  color: sideA && !_local
                                      ? Tone.gold
                                      : Tone.paper,
                                ),
                              ),
                            ),
                          ),
                          const Spacer(),
                          if (sideA && !_local)
                            DecoratedBox(
                              decoration: BoxDecoration(
                                color: Tone.deep.withValues(alpha: .85),
                                borderRadius: corners,
                              ),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 5,
                                ),
                                child: Text(
                                  context.tr('ui.swapDeck'),
                                  style: heading(12),
                                ),
                              ),
                            ),
                        ],
                      ),
                      const Spacer(),
                      Row(
                        children: [
                          FactionMark(
                            size: 27,
                            pack: desk.pack,
                            faction: deck.faction,
                          ),
                          const SizedBox(width: 7),
                          Expanded(
                            child: Text(
                              coalition(context, desk, deck),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: heading(
                                deck.partner(desk.pack.rules) != null
                                    ? (height > 150 ? 21 : 15)
                                    : (height > 150 ? 26 : 21),
                              ),
                            ),
                          ),
                          const Icon(Icons.expand_more),
                        ],
                      ),
                      if (height > 185 &&
                          desk.pack.lookup('theme.$faction') != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 6, bottom: 4),
                          child: Text(
                            desk.pack.lookup('theme.$faction')!,
                            style: TextStyle(color: tint, fontSize: 13),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      const SizedBox(height: 4),
                      Text(
                        deckTitle(context, desk, deck),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Tone.paper, fontSize: 13),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _pick(bool sideA) async {
    final selected = await pickDeck(context, desk, _pool, sideA ? _a : _b);
    if (!mounted || selected == null) return;
    setState(() {
      if (sideA) {
        _a = selected;
      } else {
        _b = selected;
      }
    });
  }
}

String deckTitle(BuildContext context, Desk desk, Deck d) =>
    desk.starters.contains(d) ? context.tr('starter.label', d.name) : d.name;

String coalition(BuildContext context, Desk desk, Deck deck) {
  final ally = deck.partner(desk.pack.rules);
  String name(String id) =>
      !desk.pack.rules.factions.containsKey(id) &&
          FactionAddon.values.any((a) => a.name == id)
      ? context.tr('mod.addon.$id')
      : desk.pack.name(id);
  final home = name(deck.faction);
  return ally == null ? home : context.tr('deck.coalition', home, name(ally));
}

Future<Deck?> pickDeck(
  BuildContext context,
  Desk desk,
  List<Deck> pool,
  Deck chosen,
) => showModalBottomSheet<Deck>(
  context: context,
  showDragHandle: true,
  builder: (c) => SafeArea(
    child: ListView(
      shrinkWrap: true,
      children: [
        for (final saved in [true, false])
          if (pool.any((d) => desk.saved.contains(d) == saved)) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
              child: Text(
                c.tr(saved ? 'decks' : 'ui.starters'),
                style: heading(15, color: Tone.gold),
              ),
            ),
            for (final deck in pool.where(
              (d) => desk.saved.contains(d) == saved,
            ))
              ListTile(
                key: ValueKey('choose-deck-${pool.indexOf(deck)}'),
                leading: FactionMark(
                  pack: desk.pack,
                  faction: deck.faction,
                  size: 27,
                ),
                title: Text(deckTitle(context, desk, deck)),
                subtitle: Text(
                  '${coalition(context, desk, deck)}  ·  ${deckTip(c, desk, deck)}',
                ),
                trailing: DeckCurve(
                  deck.curve(desk.pack.rules),
                  selected: chosen == deck,
                ),
                onTap: () => Navigator.pop(c, deck),
              ),
          ],
      ],
    ),
  ),
);

class ChoiceStrip<T> extends StatelessWidget {
  const ChoiceStrip({
    super.key,
    required this.values,
    required this.label,
    required this.selected,
    required this.onChanged,
    this.icon,
  });
  final List<T> values;
  final String Function(T) label;
  final IconData Function(T)? icon;
  final T selected;
  final ValueChanged<T> onChanged;
  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      border: Border.all(color: Tone.stroke),
      borderRadius: corners,
      color: Tone.deep,
    ),
    child: Padding(
      padding: const EdgeInsets.all(3),
      child: Row(
        children: [
          for (final v in values)
            Expanded(
              child: Semantics(
                selected: v == selected,
                child: TextButton(
                  key: ValueKey('choice-$v'),
                  style: TextButton.styleFrom(
                    backgroundColor: selected == v ? Tone.high : null,
                    foregroundColor: selected == v ? Tone.gold : Tone.secondary,
                    minimumSize: const Size(0, 40),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                  ),
                  onPressed: () => onChanged(v),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (icon != null) ...[
                          Icon(icon!(v), size: 19),
                          const SizedBox(width: 7),
                        ],
                        Text(
                          label(v),
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            letterSpacing: .6,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    ),
  );
}

String deckTip(BuildContext c, Desk desk, Deck deck) {
  final costs = deck.curve(desk.pack.rules);
  final cheap = costs.take(3).fold<int>(0, (a, b) => a + b);
  return c.tr(
    cheap >= 18
        ? 'ui.rush'
        : costs[5] + costs[6] >= 12
        ? 'ui.heavy'
        : 'ui.balance',
  );
}

class DeckCurve extends StatelessWidget {
  const DeckCurve(this.values, {super.key, this.selected = false});
  final List<int> values;
  final bool selected;
  @override
  Widget build(BuildContext context) {
    final top = values.fold<int>(1, (a, b) => b > a ? b : a);
    return Tooltip(
      message: values.join(' / '),
      child: SizedBox(
        height: 32,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (final n in values)
              Container(
                width: 5,
                height: 2 + 28 * n / top,
                margin: const EdgeInsets.only(right: 2),
                color: selected ? Tone.gold : Tone.mint,
              ),
            if (selected) const Icon(Icons.check, size: 18, color: Tone.gold),
          ],
        ),
      ),
    );
  }
}
