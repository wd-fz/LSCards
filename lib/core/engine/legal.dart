import '../actions/action.dart';
import '../models/cards.dart';
import '../models/match.dart';
import '../models/types.dart';
import '../tcte/nodes.dart';
import 'credits.dart';
import '../script/board.dart';
import 'development.dart';
import 'filters.dart';
import '../models/maneuver.dart';

/// A lone front unit stays put. With comrades beside it, changing sides
/// requires space on the new controller's support line.
bool holdsFrontAlone(MatchState state, Piece piece) =>
    piece.lane == Lane.front &&
    !state.pieces.any((p) => p.lane == Lane.front && p.uid != piece.uid);

bool canTakeCommand(
  MatchState state,
  Side side,
  Piece piece, {
  int incoming = 0,
}) =>
    piece.owner != side &&
    (holdsFrontAlone(state, piece) ||
        state.pieces
                    .where((p) => p.owner == side && p.lane == Lane.support)
                    .length +
                incoming <
            laneSize);

/// The very same predicates validate submitted actions and enumerate UI/AI
/// choices. No legal move depends on the contents of a hidden zone.
final class Legality {
  const Legality(this.rules, {this.creditRules = CreditRules.current});
  final CreditRules creditRules;
  final RuleBook rules;

  bool matches(Selector filter, Side side, Piece piece, {Piece? self}) {
    if (piece.masked &&
        (filter.kind != null ||
            filter.trait != null ||
            filter.maxAttack != null)) {
      return false;
    }
    if (filter.where != null &&
        (piece.masked ||
            !fits(
              filter.where,
              rules[piece.cardId],
              piece: piece,
              self: self,
            ))) {
      return false;
    }
    return (filter.side == Allegiance.any ||
            (filter.side == Allegiance.ally) == (side == piece.owner)) &&
        (filter.lane == null || filter.lane == piece.lane) &&
        (filter.maxAttack == null ||
            rules[piece.cardId].kind != CardKind.headquarters &&
                piece.attack <= filter.maxAttack!) &&
        (filter.kind == null ||
            filter.kind == rules[piece.cardId].kind ||
            filter.kind == CardKind.tank && countsAsTank(rules, piece)) &&
        (filter.trait == null || piece.has(filter.trait!));
  }

  Iterable<int?> _choices(MatchState s, CardDef card) sync* {
    final choices = card.choices.toList();
    if (choices.isEmpty) {
      yield null;
      return;
    }
    // 一张牌只提交一个目标，多段指向效果必须全部接受该目标。
    final control = card.abilities
        .where((a) => a.trigger == Trigger.deploy)
        .expand((a) => a.effects)
        .any(
          (e) =>
              e.type == EffectType.control &&
              e.selector.target == Target.manual,
        );
    var matched = false;
    for (final p in s.pieces) {
      if (card.kind == CardKind.order &&
          (activeRule(rules, p, Maneuver.german) ||
              passiveOn(rules, p, Passive.untargetable))) {
        continue;
      }
      if (card.maneuver == Maneuver.wan && p.has(Trait.resistance)) continue;
      if (card.maneuver == Maneuver.spark && !canTakeCommand(s, s.active, p)) {
        continue;
      }
      if (card.maneuver == Maneuver.pak || card.maneuver == Maneuver.raid) {
        if (p.has(Trait.covert) ||
            rules[p.cardId].cost > (card.maneuver == Maneuver.pak ? 4 : 1)) {
          continue;
        }
      }
      // 指令不能指定隐蔽单位。手动部署选项也不能借兵种或词条泄露暗牌。
      if (p.has(Trait.covert) &&
          (card.kind == CardKind.order ||
              p.owner != s.active &&
                  choices.any(
                    (c) =>
                        c.kind != null ||
                        c.trait != null ||
                        c.maxAttack != null ||
                        c.where != null,
                  ))) {
        continue;
      }
      if (control &&
          (!rules[p.cardId].kind.isUnit ||
              !canTakeCommand(
                s,
                s.active,
                p,
                incoming: card.kind.isUnit ? 1 : 0,
              ))) {
        continue;
      }
      if (!acceptsScriptTarget(rules, s, card, p)) continue;
      if (choices.every(
        (c) =>
            matches(c, s.active, p) &&
            (c.includeHq || rules[p.cardId].kind != CardKind.headquarters),
      )) {
        matched = true;
        yield p.uid;
      }
    }
    if (card.program.target != null) return;
    if (card.maneuver?.selector != null || choices.every((c) => c.allowEmpty)) {
      if (!matched && card.kind.isUnit) yield null;
      return;
    }
    // 仅有可选钳击目标时允许单独部署，有其它必选目标时仍须指定。
    if (card.abilities
        .where((a) => a.trigger == Trigger.deploy)
        .expand((a) => a.effects)
        .where((e) => e.selector.target == Target.manual)
        .every((e) => e.type == EffectType.link)) {
      yield null;
    }
  }

  Iterable<int?> _handChoices(
    Commander player,
    int played,
    CardDef card,
  ) sync* {
    if (!card.choosesHand) {
      yield null;
      return;
    }
    for (var i = 0; i < player.hand.length; i++) {
      if (i != played) yield i;
    }
  }

  Iterable<int> _slots(MatchState s, Lane lane) sync* {
    final count = s.pieces
        .where(
          (p) => p.lane == lane && (lane == Lane.front || p.owner == s.active),
        )
        .length;
    if (count >= laneSize) return;
    for (var gap = 0; gap <= count; gap++) {
      yield gap;
    }
  }

  bool inRange(MatchState s, Piece attacker, Piece defender) {
    if (attacker.owner == defender.owner || defender.has(Trait.smoke)) {
      return false;
    }
    if (attacker.has(Trait.blitz) &&
        !(activeRule(rules, defender, Maneuver.liu) ||
            passiveOn(rules, defender, Passive.priorityTarget)) &&
        s.pieces.any(
          (u) =>
              u.owner != attacker.owner &&
              !u.has(Trait.covert) &&
              (activeRule(rules, u, Maneuver.liu) ||
                  passiveOn(rules, u, Passive.priorityTarget)) &&
              inRange(s, attacker, u),
        )) {
      return false;
    }
    final kind = rules[attacker.cardId].kind;
    final reaches = switch (kind) {
      CardKind.infantry || CardKind.tank =>
        attacker.lane == Lane.front || defender.lane == Lane.front,
      CardKind.artillery || CardKind.fighter || CardKind.bomber => true,
      _ => false,
    };
    if (!reaches) return false;
    if (kind == CardKind.bomber) {
      // A fighter covers its own line only. A concealed fighter cannot intercept.
      return !defender.has(Trait.covert) &&
              rules[defender.cardId].kind == CardKind.fighter ||
          !s.pieces.any(
            (p) =>
                p.owner == defender.owner &&
                p.lane == defender.lane &&
                !p.has(Trait.covert) &&
                rules[p.cardId].kind == CardKind.fighter &&
                !p.has(Trait.smoke),
          );
    }
    // 守护之间不互锁。烟幕中的守卫未暴露，不会挡住邻位。
    if (kind == CardKind.artillery ||
        !defender.has(Trait.covert) && defender.has(Trait.guard)) {
      return true;
    }
    return !s.pieces.any(
      (p) =>
          p.adjacent(defender) &&
          p.has(Trait.guard) &&
          !p.has(Trait.covert) &&
          !p.has(Trait.smoke),
    );
  }

  Iterable<Mulligan> openingChoices(Commander p) sync* {
    for (var mask = 0; mask < 1 << p.hand.length; mask++) {
      final indices = [
        for (var i = 0; i < p.hand.length; i++)
          if ((mask & (1 << i)) != 0) i,
      ];
      if (indices.length <= p.deck.length) yield Mulligan(indices);
    }
  }

  Iterable<GameAction> choices(MatchState s, Side actor) sync* {
    if (s.phase == Phase.finished || s.active != actor) return;
    yield const Resign();
    final p = s.player(actor);
    if (s.phase == Phase.mulligan) {
      yield* openingChoices(p);
      return;
    }
    yield const EndTurn();
    // Only recorded moves predating 1.9 may unlock a counter manually.
    if (creditRules != CreditRules.current) {
      for (var i = 0; i < p.secrets.length; i++) {
        yield Disarm(i);
      }
    }
    final balance = CreditBalance(p, rules, edition: creditRules);
    if (balance.canReserve) yield const CallReserve();
    for (final (i, id) in p.hand.indexed) {
      final card = inHand(rules, s, actor, id);
      if (balance.available < card.cost || card.kind == CardKind.headquarters) {
        continue;
      }
      if (card.kind == CardKind.counter && p.secrets.length >= secretLimit) {
        continue;
      }
      for (final option in develop(rules, s, card)) {
        for (final handTarget in _handChoices(p, i, card)) {
          for (final target in _choices(s, card)) {
            if (card.kind.isUnit) {
              for (final slot in _slots(s, Lane.support)) {
                yield Play(
                  i,
                  slot: slot,
                  target: target,
                  handTarget: handTarget,
                  option: option,
                );
              }
            } else {
              yield Play(
                i,
                target: target,
                handTarget: handTarget,
                option: option,
              );
            }
          }
        }
      }
    }
    for (final u in s.pieces) {
      final card = rules[u.cardId];
      if (u.owner != actor ||
          !card.kind.isUnit ||
          u.pinned ||
          card.operation > balance.available ||
          (u.fresh && !u.has(Trait.blitz))) {
        continue;
      }
      final tank = countsAsTank(rules, u);
      // 坦克可以先射击清空前线，再付费推进。移动不会重置攻击次数。
      if (u.lane == Lane.support &&
          !u.moved &&
          (u.attacks == 0 || tank) &&
          (s.front == null || s.front == actor)) {
        for (final slot in _slots(s, Lane.front)) {
          yield Advance(u.uid, slot);
        }
      }
      // 坦克推进后仍可攻击，但每个动作分别付费。
      if (u.attack <= 0 ||
          activeRule(rules, u, Maneuver.puppet) ||
          passiveOn(rules, u, Passive.cannotAttack) ||
          (u.moved && !tank) ||
          u.attacks >=
              (u.has(Trait.doubleStrike) ||
                      activeRule(rules, u, Maneuver.sichuan) ||
                      passiveOn(rules, u, Passive.extraAttack)
                  ? 2
                  : 1)) {
        continue;
      }
      for (final d in s.pieces) {
        if (inRange(s, u, d)) yield Attack(u.uid, d.uid);
      }
    }
  }

  bool accepts(MatchState state, Side actor, GameAction action) =>
      choices(state, actor).any(
        (candidate) => switch ((candidate, action)) {
          (Mulligan a, Mulligan b) => a.sameSelection(b),
          (Play a, Play b) =>
            a.index == b.index &&
                a.slot == b.slot &&
                a.target == b.target &&
                a.handTarget == b.handTarget &&
                a.option == b.option,
          (Advance a, Advance b) => a.unit == b.unit && a.slot == b.slot,
          (Attack a, Attack b) => a.unit == b.unit && a.target == b.target,
          (Disarm a, Disarm b) => a.index == b.index,
          (CallReserve(), CallReserve()) ||
          (EndTurn(), EndTurn()) ||
          (Resign(), Resign()) => true,
          _ => false,
        },
      );
}
