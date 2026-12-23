import '../actions/action.dart';
import '../models/cards.dart';
import '../models/match.dart';
import '../models/types.dart';
import 'credits.dart';

/// Only public zones and pile sizes cross the projection boundary.
final class PublicCommander {
  PublicCommander._(Commander p, this.credits)
    : faction = p.faction,
      capacity = p.capacity,
      fatigue = p.fatigue,
      reserve = p.reserve,
      deckCount = p.deck.length,
      handCount = p.hand.length,
      secretCount = p.secrets.length,
      discard = p.discard;

  final String faction;
  final bool reserve;
  final int credits, capacity, fatigue, deckCount, handCount, secretCount;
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
       // 对手可见反制区张数，但不能从余额变化反推出反制费用。
       opponent = PublicCommander._(
         state.player(side.other),
         CreditBalance(state.player(side.other), rules, legacy: legacy).visible,
       ),
       hand = state.player(side).hand,
       secrets = state.player(side).secrets,
       pieces = state.pieces,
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

  bool get canAct => active == side && phase != Phase.finished;
  Piece? piece(int uid) => pieces.where((u) => u.uid == uid).firstOrNull;
  Piece? at(Side owner, Lane lane, int slot) => pieces
      .where((p) => p.owner == owner && p.lane == lane && p.slot == slot)
      .firstOrNull;
}
