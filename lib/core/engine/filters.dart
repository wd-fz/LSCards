import '../models/cards.dart';
import '../models/maneuver.dart';
import '../models/match.dart';
import '../models/types.dart';
import '../tcte/nodes.dart';

/// One interpretation for searches in a pile, dynamic values, passive
/// modifiers, AI action generation and resolution. Masked pieces cannot be
/// used to probe card attributes before playing an order.
bool fits(CardFilter? filter, CardDef card, {Piece? piece, Piece? self}) {
  if (filter == null) return true;
  if (piece?.masked == true) return false;
  final kind = card.kind;
  // Headquarters have no attack stat, even for "attack at most" effects.
  if (kind == CardKind.headquarters &&
      (filter.minAttack != null || filter.maxAttack != null)) {
    return false;
  }
  final traits = piece?.traits ?? card.traits;
  final attack = piece?.attack ?? card.attack;
  final tank =
      kind == CardKind.tank ||
      piece?.suppressed != true &&
          (card.maneuver == Maneuver.division511 ||
              card.hasPassive(Passive.alsoTank));
  return (switch (filter.family) {
        null => true,
        Family.unit => kind.isUnit,
        Family.land => kind.isUnit && !kind.isAir,
        Family.air => kind.isAir,
        Family.nonCounter => kind.isUnit || kind == CardKind.order,
        Family.collectible => card.collectible,
      }) &&
      (filter.kind == null ||
          filter.kind == kind ||
          filter.kind == CardKind.tank && tank) &&
      (filter.trait == null || traits.contains(filter.trait)) &&
      (filter.without == null || !traits.contains(filter.without)) &&
      (filter.lane == null || filter.lane == piece?.lane) &&
      (filter.minHealth == null ||
          (piece?.health ?? card.health) >= filter.minHealth!) &&
      (filter.minPrintedHealth == null ||
          card.health >= filter.minPrintedHealth!) &&
      (filter.maxHealth == null ||
          (piece?.health ?? card.health) <= filter.maxHealth!) &&
      (filter.maxOperation == null || card.operation <= filter.maxOperation!) &&
      (filter.minTraits == null || traits.length >= filter.minTraits!) &&
      (filter.minAttack == null || attack >= filter.minAttack!) &&
      (filter.maxAttack == null || attack <= filter.maxAttack!) &&
      (filter.minCost == null || card.cost >= filter.minCost!) &&
      (filter.maxCost == null || card.cost <= filter.maxCost!) &&
      (filter.minOperation == null || card.operation >= filter.minOperation!) &&
      (filter.maxTraits == null || traits.length <= filter.maxTraits!) &&
      (filter.nation == null || filter.nation == card.faction) &&
      (filter.rarity == null || card.rarity == filter.rarity) &&
      (filter.skill == null ||
          piece?.suppressed != true &&
              card.abilities.any((a) => a.skill == filter.skill)) &&
      (filter.id == null || filter.id == RuleBook.printId(card.id)) &&
      (!filter.other || self != null && piece?.uid != self.uid) &&
      (!filter.sameName ||
          self != null &&
              RuleBook.printId(self.cardId) == RuleBook.printId(card.id));
}

bool passiveOn(RuleBook rules, Piece piece, Passive passive) =>
    !piece.masked &&
    !piece.suppressed &&
    rules[piece.cardId].hasPassive(passive);

bool countsAsTank(RuleBook rules, Piece p) {
  if (p.masked) return false;
  final c = rules[p.cardId];
  return c.kind == CardKind.tank ||
      !p.suppressed &&
          (c.maneuver == Maneuver.division511 ||
              c.hasPassive(Passive.alsoTank));
}
