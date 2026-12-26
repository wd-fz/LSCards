import '../actions/action.dart';
import '../models/cards.dart';
import '../models/match.dart';
import '../models/types.dart';
import 'credits.dart';

/// Only public zones and pile sizes cross the projection boundary.
final class PublicCommander {
  PublicCommander._(Commander p, this.credits, {bool opponent = false})
    : faction = p.faction,
      capacity = p.capacity,
      fatigue = p.fatigue,
      morale = p.morale,
      revealed = opponent
          ? p.publicIntel
          : p.revealed.isEmpty
          ? const {}
          : Map.unmodifiable({
              for (final i in p.revealed)
                if (i >= 0 && i < p.hand.length) i: p.hand[i],
            }),
      reserve = p.reserve,
      deckCount = p.deck.length,
      handCount = opponent ? p.handSize : p.hand.length,
      secretCount = opponent ? 0 : p.secrets.length,
      discard = p.discard;

  final String faction;
  final bool reserve;
  final int credits, capacity, fatigue, deckCount, handCount, secretCount;
  final int morale;
  final Map<int, String> revealed;
  final List<String> discard;
}

final class PlayerView {
  PlayerView.project(
    MatchState state,
    this.side,
    Iterable<GameAction> actions, {
    required RuleBook rules,
    bool legacy = false,
    Iterable<GameAction> projected = const [],
  }) : me = PublicCommander._(
         state.player(side),
         CreditBalance(state.player(side), rules, legacy: legacy).available,
       ),
       // 对手只看得到手牌总数及公开支出，不能区分手牌与已激活的反制。
       opponent = PublicCommander._(
         state.player(side.other),
         CreditBalance(state.player(side.other), rules, legacy: legacy).visible,
         opponent: true,
       ),
       hand = state.player(side).hand,
       secrets = state.player(side).secrets,
       homeImmune = state.pieces.any(
         (u) =>
             u.owner == side &&
             u.immune &&
             rules[u.cardId].kind == CardKind.headquarters,
       ),
       _formation = state.player(side).formation,
       pieces = state.pieces.any((p) => p.owner != side && p.has(Trait.covert))
           ? List.unmodifiable(state.pieces.map((p) => p.forViewer(side)))
           : state.pieces,
       phase = state.phase,
       active = state.active,
       turn = state.turn,
       winner = state.winner,
       front = state.front,
       revision = state.revision,
       legal = List.unmodifiable(actions),
       afterReserve = List.unmodifiable(projected);

  final Side side, active;
  final Side? front, winner;
  final Phase phase;
  final int turn, revision;
  final PublicCommander me, opponent;
  final List<String> hand, secrets;
  final List<Piece> pieces;
  final List<GameAction> legal, afterReserve;
  final Set<String> _formation;
  final bool homeImmune;
  int moraleCost(CardDef card) => cooperationCost(card, _formation, me.morale);

  bool get canAct => phase == Phase.mulligan
      ? legal.any((a) => a is Mulligan)
      : active == side && phase != Phase.finished;
  Piece? piece(int uid) => pieces.where((u) => u.uid == uid).firstOrNull;
  Piece? at(Side owner, Lane lane, int slot) => pieces
      .where((p) => p.owner == owner && p.lane == lane && p.slot == slot)
      .firstOrNull;
}
