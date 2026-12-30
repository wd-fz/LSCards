import 'package:material_ui/material_ui.dart';

import '../../core/core.dart';
import '../../pack/kpack.dart';
import '../cards/battle_card.dart';
import '../cards/inspect.dart';
import '../cards/rule_text.dart';
import '../cards/stock.dart';
import '../style.dart';
import '../words.dart';
import 'selection.dart';
import 'stat_preview.dart';
import 'status.dart' show signedStat;

String describeAction(
  BuildContext c,
  KPack pack,
  PlayerView v,
  GameAction action,
) {
  String name(int id) {
    final u = v.piece(id);
    return u == null || u.masked ? c.tr('ui.hidden') : pack.name(u.cardId);
  }

  String gap(int i) => c.tr('ui.targetIndex', i + 1);
  if (action is Attack) {
    final label = '${c.tr('ui.attack')} ${name(action.target)}';
    final target = v.piece(action.target);
    if (target == null || target.masked) return label;
    final e = estimateFire(pack.rules, v, action);
    final preview = pack.rules[target.cardId].kind == CardKind.headquarters
        ? hqLoss(c, e.dealt)
        : c.tr('ui.preview', e.dealt, e.taken);
    return '$label · $preview${e.conditional ? " ?" : ""}';
  }
  if (action is Advance) return '${c.tr('ui.advance')} · ${gap(action.slot)}';
  if (action is Play) {
    final outcome = previewAction(pack.rules, v, action);
    final hits = outcome.hits;
    final gained = outcome.stats[action.target];
    final pending = hits.values.where((h) => h.loss == null).length;
    final hit = action.target == null && hits.length == 1
        ? hits.values.single
        : hits[action.target];
    return [
      c.tr(action.slot == null ? 'ui.play' : 'ui.deploy'),
      if (action.slot != null) gap(action.slot!),
      if (action.target != null) name(action.target!),
      if (gained != null && gained.attack != 0)
        "${c.tr('battle.strength')} ${signedStat(gained.attack)}",
      if (gained != null && gained.defense > 0)
        "${c.tr('battle.defense')} ${signedStat(gained.defense)}",
      if (outcome.draws[v.side] case final draw?) drawSummary(c, draw),
      if (hit != null && hit.loss != null)
        '${hqLoss(c, hit.loss!)}${hit.uncertain ? " ?" : ""}',
      if (hit != null && hit.loss == null) '?',
      if (pending > 0 && (hits.length > 1 || hit == null)) ...[
        if (pending < hits.length) c.tr('ui.fixedHits', hits.length - pending),
        c.tr('ui.pendingHits', pending),
      ] else if (hits.length > 1 || hit == null && hits.isNotEmpty)
        '${c.tr('ui.affectedCount', hits.length)}${hit == null && hits.values.any((h) => h.uncertain) ? " ?" : ""}',
    ].join(' · ');
  }
  return '';
}

class FocusDock extends StatelessWidget {
  const FocusDock({
    super.key,
    required this.pack,
    required this.view,
    required this.input,
    required this.source,
    required this.wide,
    required this.pinned,
  });
  final KPack pack;
  final PlayerView view;
  final BattleInput input;
  final Selection source;
  final bool wide, pinned;
  @override
  Widget build(BuildContext c) {
    final p = source.unit == null ? null : view.piece(source.unit!);
    final i = source.hand;
    if (p == null && (i == null || i >= view.handOrder.length)) {
      return const SizedBox.shrink();
    }
    final id = p?.cardId ?? view.handCard(i!);
    final hidden = p?.masked == true;
    final card = hidden ? null : pack.rules[id];
    final mountain = p == null && card != null
        ? mountainBonus(pack.rules, view.pieces, view.side, card)
        : 0;
    final resistance = p == null && card != null && card.kind.isUnit
        ? resistanceEntry(view.pieces, view.side, card, rules: pack.rules)
        : null;
    final reserved = i != null && view.reserved(i);
    final why = reserved
        ? null
        : p == null
        ? explainCard(view, pack.rules, i!)
        : explainUnit(view, pack.rules, p.uid);
    final action = input.candidate(view);
    final morale = card == null ? 0 : view.moraleCost(card);
    final line = hidden
        ? c.tr('battle.covertHint')
        : reserved
        ? c.tr('battle.secrets')
        : why != null
        ? reasonText(c, why)
        : p != null
        ? c.tr('ui.active')
        : c.tr(
            card!.kind.isUnit
                ? 'battle.deploy'
                : card.choices.isEmpty
                ? 'battle.dropOrder'
                : 'battle.dragTarget',
          );
    void flip(int d) {
      if (i != null) {
        final order = view.handOrder;
        input.read(
          Selection.hand(order[(order.indexOf(i) + d) % order.length]),
        );
      }
    }

    void zoom() => input.inspect(id, p, reserved);
    final face = card == null
        ? null
        : AspectRatio(
            aspectRatio: BattleCardWidget.ratio,
            child: BattleCardWidget(
              pack: pack,
              card: card,
              inspected: p,
              reserved: reserved,
              mountain: mountain,
              resistance: resistance,
              tilt: false,
              look: pack.style(id).copyWith(foil: false),
            ),
          );
    final picture = face == null
        ? null
        : !wide &&
              pinned &&
              i != null &&
              !reserved &&
              card!.kind == CardKind.order &&
              source.options(view).isNotEmpty
        ? PickSource(
            key: const ValueKey('dock-order'),
            input: input,
            source: source,
            view: view,
            pack: pack,
            id: id,
            onTap: zoom,
            child: DecoratedBox(
              decoration: const BoxDecoration(
                boxShadow: [BoxShadow(color: Tone.mint, blurRadius: 5)],
              ),
              child: face,
            ),
          )
        : GestureDetector(onTap: zoom, child: face);
    final info = SingleChildScrollView(
      key: ValueKey((id, p?.uid, i)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            hidden ? c.tr('ui.hidden') : pack.name(id),
            style: heading(17, spacing: .2),
          ),
          if (card != null)
            Text(
              [
                c.tr('kind.${card.kind.name}'),
                if (card.collectible) c.tr('rarity.${card.rarity.name}'),
                if (p == null && card.kind != CardKind.headquarters)
                  c.tr('ui.costLine', card.cost),
              ].join(' · '),
              style: const TextStyle(color: Tone.secondary, fontSize: 13),
            ),
          const SizedBox(height: 4),
          Text(
            line,
            key: const ValueKey('dock-reason'),
            style: TextStyle(
              color: why == null ? Tone.mint : Tone.gold,
              height: 1.5,
              fontSize: 14,
            ),
          ),
          if (card != null) ...[
            if (p != null) ...[
              Text(
                currentStats(c, card, p, compact: !pinned),
                key: const ValueKey('live-stats'),
                style: heading(15, spacing: 0),
              ),
              if (baseStats(c, card, p) case final text?)
                Text(text, style: const TextStyle(color: Tone.secondary)),
              if (p.owner != p.origin)
                Text(
                  c.tr('battle.controlled', c.tr('player.${p.origin.name}')),
                ),
              if (p.suppressed) Text(c.tr('battle.suppressed')),
              if (p.pinned) Text(c.tr('battle.pinned')),
              if (p.immune ||
                  p.links.isNotEmpty ||
                  p.traits.isNotEmpty ||
                  p.keywordLevels.isNotEmpty)
                Text(activeTraits(c, p, pack: pack)),
            ] else ...[
              if (resistance != null &&
                  (resistance.defense > 0 || resistance.damage > 0))
                Text(
                  resistance.defense > 0
                      ? c.tr('battle.resistanceDefense', resistance.defense)
                      : c.tr('battle.resistanceDamage', resistance.damage),
                ),
              if (mountain > 0)
                Text(
                  c.tr(
                    'battle.mountainPreview',
                    mountain,
                    card.attack + mountain,
                    (resistance?.healthAfter(card.health + mountain) ??
                        card.health + mountain),
                  ),
                ),
              if (card.traits.contains(Trait.cooperation))
                Text(
                  c.tr(
                    morale == 0
                        ? 'battle.moraleSafe'
                        : view.homeImmune
                        ? 'battle.moraleShield'
                        : 'battle.moraleRisk',
                    morale,
                  ),
                ),
            ],
            if (p?.suppressed != true && pack.description(id).isNotEmpty)
              cardRules(
                c,
                pack.description(id),
                library: pack.rules.keywords,
                style: const TextStyle(fontSize: 14, height: 1.5),
              ),
            if (p?.suppressed != true) ...conversionLinks(c, pack, card),
            TraitGlossary(card: card, piece: p, pack: pack),
            if (wide)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Center(child: SizedBox(width: 180, child: picture)),
              ),
          ],
        ],
      ),
    );
    return GestureDetector(
      key: ValueKey(hidden ? 'inspect-hidden' : 'inspect-dialog-$id'),
      onHorizontalDragEnd: i == null
          ? null
          : (e) => flip(e.primaryVelocity! < 0 ? 1 : -1),
      child: Material(
        color: Stock.ink,
        borderRadius: corners,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 8, 8, 2),
          child: Column(
            children: [
              if (action != null)
                Expanded(
                  flex: 2,
                  child: SingleChildScrollView(
                    child: Semantics(
                      liveRegion: true,
                      child: Text(
                        '${describeAction(c, pack, view, action)}\n${c.tr('ui.shortcut')}',
                        style: heading(14, color: Tone.gold),
                      ),
                    ),
                  ),
                ),
              Expanded(
                flex: 4,
                child: Row(
                  children: [
                    if (!wide && picture != null) ...[
                      SizedBox(width: 80, child: Center(child: picture)),
                      const SizedBox(width: 12),
                    ],
                    Expanded(child: info),
                  ],
                ),
              ),
              if (pinned)
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    if (i != null && view.handOrder.length > 1) ...[
                      IconButton(
                        key: const ValueKey('dock-prev'),
                        tooltip: MaterialLocalizations.of(c)
                            .previousPageTooltip,
                        onPressed: () => flip(-1),
                        icon: const Icon(Icons.chevron_left),
                      ),
                      IconButton(
                        key: const ValueKey('dock-next'),
                        tooltip: MaterialLocalizations.of(c).nextPageTooltip,
                        onPressed: () => flip(1),
                        icon: const Icon(Icons.chevron_right),
                      ),
                    ],
                    IconButton(
                      tooltip: c.tr('ui.big'),
                      onPressed: zoom,
                      icon: const Icon(Icons.zoom_in),
                    ),
                    IconButton(
                      key: const ValueKey('dock-close'),
                      tooltip: c.tr('ui.fold'),
                      onPressed: input.back,
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}
