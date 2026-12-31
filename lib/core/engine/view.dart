import '../actions/action.dart';
import '../models/cards.dart';
import '../models/match.dart';
import '../models/types.dart';
import 'credits.dart';
import 'development.dart';

/// Only public zones and pile sizes cross the projection boundary.
final class PublicCommander {
  PublicCommander._(Commander p, this.credits, {bool opponent = false})
    : faction = p.faction,
      capacity = p.capacity,
      // Public losses can be read by order formulas. Never expose the
      // campaign map itself, which also holds concealed triggers.
      casualties = p.count('casualties'),
      lostSlots = p.count('lost'),
      drawPaused = p.count('noDraw') != 0,
      fatigue = p.fatigue,
      marks = p.customMarks,
      // Only publicly played orders schedule commander effects. Reserved
      // counters and internal usage flags are never projected here.
      pending = Map.unmodifiable({
        for (final e in p.campaign.entries)
          if (e.key.startsWith('rule:')) e.key: e.value,
      }),
      morale = p.morale,
      revealed = p.publicIntel,
      reserve = p.reserve,
      deckCount = p.deck.length,
      handCount = p.handSize,
      secretCount = opponent ? 0 : p.secrets.length,
      discard = p.discard;

  final String faction;
  final bool reserve, drawPaused;
  final int credits, capacity, fatigue, deckCount, handCount, secretCount;
  final int morale;
  final int casualties, lostSlots;
  final Map<String, int> marks, pending;
  final Map<int, String> revealed;
  final List<String> discard;
}

final class PlayerView {
  PlayerView.project(
    MatchState state,
    this.side,
    Iterable<GameAction> actions, {
    required RuleBook rules,
    CreditRules creditRules = CreditRules.current,
    Iterable<GameAction> projected = const [],
  }) : me = PublicCommander._(
         state.player(side),
         CreditBalance(
           state.player(side),
           rules,
           edition: creditRules,
         ).available,
       ),
       // 对手只看得到手牌总数及公开支出，不能区分手牌与已激活的反制。
       opponent = PublicCommander._(
         state.player(side.other),
         CreditBalance(
           state.player(side.other),
           rules,
           edition: creditRules,
         ).visible,
         opponent: true,
       ),
       hand = List.unmodifiable(
         state.player(side).hand.map((id) => inHand(rules, state, side, id).id),
       ),
       handOrder = state.player(side).handOrder,
       drawOrigins = state.player(side).drawOrigins,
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
  final List<int> handOrder;
  final DrawOrigins? drawOrigins;
  bool reserved(int index) => index >= hand.length;
  String handCard(int index) =>
      reserved(index) ? secrets[index - hand.length] : hand[index];
  final List<Piece> pieces;
  final List<GameAction> legal, afterReserve;
  final Set<String> _formation;
  final bool homeImmune;
  int moraleCost(CardDef card) => cooperationCost(card, _formation, me.morale);

  bool allowsOpening(Mulligan choice) =>
      phase == Phase.mulligan &&
      legal.whereType<Mulligan>().any((a) => a.sameSelection(choice));

  bool get canAct => phase == Phase.mulligan
      ? legal.any((a) => a is Mulligan)
      : active == side && phase != Phase.finished;
  Piece? piece(int uid) => pieces.where((u) => u.uid == uid).firstOrNull;
  Piece? at(Side owner, Lane lane, int slot) => pieces
      .where((p) => p.owner == owner && p.lane == lane && p.slot == slot)
      .firstOrNull;
}
