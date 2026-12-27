import '../actions/action.dart';
import '../models/cards.dart';
import '../models/match.dart';
import '../models/types.dart';
import 'view.dart';

/// Explanations are purely presentational. A null result always comes from
/// the legal actions of the projected seat, never a second rules engine.
typedef BlockReason = ({String code, int? amount});
BlockReason _why(String code, [int? amount]) => (code: code, amount: amount);

int actionCount(PlayerView view) => {
  for (final a in view.legal)
    if (a is Play)
      (true, a.index)
    else if (a is Advance)
      (false, a.unit)
    else if (a is Attack)
      (false, a.unit),
}.length;

BlockReason? explainCard(
  PlayerView view,
  RuleBook rules,
  int index, {
  int? target,
}) {
  if (!view.canAct) return _why('wait');
  final options = view.legal.whereType<Play>().where((a) => a.index == index);
  if (options.any((a) => target == null || a.target == target)) return null;
  if (target != null && view.piece(target)?.masked == true) {
    return _why('masked');
  }
  if (index < 0 || index >= view.hand.length) return _why('target');
  final card = rules[view.hand[index]];
  final missing = card.cost - view.me.credits;
  if (missing > 0) return _why('cost', missing);
  if (card.choosesHand && view.hand.length < 2) return _why('convertMissing');
  if (card.kind == CardKind.counter && view.secrets.length >= secretLimit) {
    return _why('counters');
  }
  if (card.kind.isUnit &&
      view.pieces
              .where((u) => u.owner == view.side && u.lane == Lane.support)
              .length >=
          laneSize) {
    return _why('support');
  }
  return _why(target == null ? 'noTarget' : 'target');
}

BlockReason? explainUnit(
  PlayerView view,
  RuleBook rules,
  int uid, {
  int? target,
  bool advance = false,
}) {
  if (!view.canAct) return _why('wait');
  if (view.legal.any(
    (a) => switch (a) {
      Advance m => m.unit == uid && target == null,
      Attack a =>
        !advance && a.unit == uid && (target == null || a.target == target),
      _ => false,
    },
  )) {
    return null;
  }
  final unit = view.piece(uid);
  final to = target == null ? null : view.piece(target);
  if (unit?.masked == true || to?.masked == true) return _why('masked');
  if (unit == null || unit.owner != view.side) return _why('enemy');
  final card = rules[unit.cardId];
  if (!card.kind.isUnit) return _why('hq');
  if (unit.pinned) return _why('pinned');
  if (unit.fresh && !unit.has(Trait.blitz)) return _why('fresh');
  final mayMove =
      unit.lane == Lane.support &&
      !unit.moved &&
      (unit.attacks == 0 || card.kind == CardKind.tank);
  final mayAttack =
      (!unit.moved || card.kind == CardKind.tank) &&
      unit.attacks < (unit.has(Trait.doubleStrike) ? 2 : 1);
  if ((!mayMove || target != null) && (!mayAttack || advance)) {
    return _why('acted');
  }
  if (card.operation > view.me.credits) {
    return _why('operate', card.operation - view.me.credits);
  }
  if (to != null) {
    if (to.owner == unit.owner) return _why('target');
    if (to.has(Trait.smoke)) return _why('smoke');
    if (card.kind.isGround &&
        unit.lane == Lane.support &&
        to.lane == Lane.support) {
      return _why('range');
    }
    final visible = view.pieces.where(
      (p) =>
          p.owner == to.owner &&
          p.lane == to.lane &&
          !p.masked &&
          !p.has(Trait.smoke),
    );
    if (card.kind == CardKind.bomber &&
        visible.any((p) => rules[p.cardId].kind == CardKind.fighter)) {
      return _why('escort');
    }
    if (visible.any((p) => p.adjacent(to) && p.has(Trait.guard))) {
      return _why('guard');
    }
  }
  if (mayMove && target == null) {
    if (view.front == view.side.other) return _why('frontEnemy');
    if (view.pieces.where((p) => p.lane == Lane.front).length >= laneSize) {
      return _why('frontFull');
    }
  }
  return _why('noTarget');
}
