import 'package:material_ui/material_ui.dart';

import '../../core/core.dart';
import '../cards/stock.dart';
import '../style.dart';
import '../words.dart';

/// Prompt a gesture the player can actually make. Only the public projection
/// and legal actions feed this hint, never a prediction about a hidden card.
String actionPrompt(
  PlayerView view,
  RuleBook rules, {
  bool training = false,
  int? hand,
  List<int>? visibleHand,
}) {
  if (!view.canAct) return 'ui.study';
  bool visible(int index) => visibleHand == null || visibleHand.contains(index);
  if (hand != null &&
      hand >= 0 &&
      hand < view.hand.length &&
      visible(hand) &&
      rules[view.hand[hand]].kind == CardKind.order) {
    final order = view.legal
        .whereType<Play>()
        .where((p) => p.index == hand)
        .firstOrNull;
    if (order != null) {
      return order.target == null ? 'ui.playFree' : 'ui.playTarget';
    }
  }
  final attacks = view.legal.whereType<Attack>();
  for (final action in attacks) {
    final target = view.piece(action.target);
    if (target != null &&
        !target.masked &&
        rules[target.cardId].kind == CardKind.headquarters) {
      return 'ui.attackHq';
    }
  }
  if (attacks.isNotEmpty) return 'ui.attackUnit';
  final cards = view.legal.whereType<Play>().where((p) => visible(p.index));
  if (cards.any((p) => p.slot != null)) return 'ui.deployUnit';
  if (cards.any((p) => p.target != null)) return 'ui.playTarget';
  if (cards.isNotEmpty) return 'ui.playFree';
  if (view.legal.any((a) => a is Advance)) return 'ui.advance';
  if (view.legal.any((a) => a is CallReserve) &&
      view.afterReserve.any(
        (a) => a is Play && visible(a.index) || a is Attack || a is Advance,
      )) {
    return 'ui.getCredit';
  }
  if (visibleHand != null && visibleHand.length < view.handOrder.length) {
    return 'ui.waitDraw';
  }
  return training ? 'training.stuck' : 'ui.passTurn';
}

class ActionGuide extends StatelessWidget {
  const ActionGuide({
    super.key,
    required this.prompt,
    required this.active,
    this.turn,
    this.inline = false,
    this.short = false,
  });

  final String prompt;
  final String? turn;
  final bool inline, active, short;

  @override
  Widget build(BuildContext context) {
    final color = active ? Tone.gold : Tone.secondary;
    final note = context.tr(prompt);
    final icon = Icon(
      active ? Icons.near_me_outlined : Icons.visibility_outlined,
      size: 17,
      color: color,
    );
    if (inline) {
      return Container(
        height: 31,
        color: Stock.black,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (turn != null)
                Text(turn!, style: heading(13, color: color, spacing: 0))
              else
                icon,
              const SizedBox(width: 10),
              Text(
                note,
                style: const TextStyle(fontSize: 13, color: Tone.paper),
              ),
            ],
          ),
        ),
      );
    }
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Stock.black,
        border: Border(left: BorderSide(color: color, width: 3)),
      ),
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: short ? 9 : 13,
          vertical: short ? 7 : 13,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (!short) ...[
              Row(
                children: [
                  icon,
                  const SizedBox(width: 7),
                  Text(context.tr('ui.next'), style: heading(14, color: color)),
                ],
              ),
              const SizedBox(height: 9),
            ],
            Text(
              note,
              style: TextStyle(
                fontSize: short ? 14 : 17,
                color: Tone.paper,
                height: 1.4,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
