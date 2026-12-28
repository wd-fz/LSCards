import '../models/cards.dart';
import '../models/maneuver.dart';
import '../models/match.dart';
import '../models/types.dart';
import 'random.dart';

/// Public discounts are derived, never written back into the hand. Spending
/// the first-order discount or losing a qualifying unit restores the price.
CardDef inHand(RuleBook rules, MatchState s, Side side, String id) {
  final card = rules[id];
  final p = s.player(side);
  final own = s.pieces.where(
    (u) => u.owner == side && rules[u.cardId].kind.isUnit,
  );
  var price = card.cost;
  if (card.maneuver == Maneuver.youth) price -= own.length;
  if (card.maneuver == Maneuver.b24d &&
      own.any((u) => rules[u.cardId].operation >= 3)) {
    price -= 3;
  }
  if (card.kind == CardKind.order && p.count('discount') > 0) {
    price -=
        const {
          Maneuver.research,
          Maneuver.expanded,
          Maneuver.advanced,
          Maneuver.allied,
          Maneuver.kvStudy,
        }.contains(card.maneuver)
        ? 2
        : 1;
  }
  return price == card.cost ? card : rules.variant(card, cost: price);
}

/// Sample a reproducible public offer independently of the private deck RNG.
/// The submitted ID must match a legal option in the same state.
List<String?> develop(RuleBook rules, MatchState state, CardDef c) {
  if (c.options.isNotEmpty) return c.options.keys.toList();
  final List<String> pool;
  switch (c.maneuver) {
    case Maneuver.sabreChoice:
      return [for (final choice in SabreChoice.values) choice.name];
    case Maneuver.liaison:
      pool = [...Maneuver.liaison.dependencies];
    case Maneuver.awaken:
      pool = ['china.longWar', 'china.zhou', 'china.united'];
    case Maneuver.chennault:
      pool = ['china.b24d', 'china.b24j', 'china.b29'];
    case Maneuver.research:
      pool = ['china.tunnel', 'china.expanded'];
    case Maneuver.expanded:
      pool = ['china.communism', 'china.advanced'];
    case Maneuver.advanced:
      pool = ['china.sunset', 'china.untilEnd'];
    case Maneuver.brother:
      pool = ['china.is2', 'china.kv'];
    case Maneuver.base || Maneuver.distance || Maneuver.allied:
      pool = [
        for (final card in rules.cards.values)
          if (card.collectible &&
              card.faction == 'china' &&
              switch (c.maneuver) {
                Maneuver.base => card.rarity == Rarity.elite,
                Maneuver.distance => card.kind == CardKind.order,
                _ => card.cost >= 7 && card.kind != CardKind.counter,
              })
            card.id,
      ]..sort();
    default:
      return const [null];
  }
  pool.removeWhere((id) => !rules.cards.containsKey(id));
  if (pool.isEmpty) return const [null];
  if (pool.length <= 3) return pool;
  final seed = c.maneuver!.name.codeUnits.fold(
    state.turn * 131 + state.nextUid * 17,
    (n, v) => (n * 31 + v) & XorShift32.mask,
  );
  return XorShift32(seed).shuffle(pool).$1.take(3).toList();
}

bool activeRule(RuleBook rules, Piece unit, Maneuver rule) =>
    !unit.suppressed && !unit.masked && rules[unit.cardId].maneuver == rule;
