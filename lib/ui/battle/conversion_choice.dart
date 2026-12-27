import 'package:material_ui/material_ui.dart';

import '../../core/core.dart';
import '../../pack/kpack.dart';
import '../cards/battle_card.dart';
import '../style.dart';
import '../words.dart';

/// Keep the board target and drop gap fixed. Only the hand position is still
/// undecided, and all choices come from the acting seat's legal actions.
Future<Play?> chooseConversionCard(
  BuildContext context,
  KPack pack,
  PlayerView view,
  Play route,
) {
  final developing = route.option != null;
  String id(Play p) => p.option ?? view.hand[p.handTarget!];
  int position(Play p) => developing
      ? view.legal.indexOf(p)
      : view.handOrder.indexOf(p.handTarget!);
  final options =
      view.legal
          .whereType<Play>()
          .where(
            (p) =>
                p.index == route.index &&
                p.slot == route.slot &&
                p.target == route.target &&
                (developing ? p.option != null : p.handTarget != null),
          )
          .toList()
        ..sort((a, b) => position(a).compareTo(position(b)));
  final results = {
    for (final a in pack.rules[view.hand[route.index]].abilities)
      for (final e in a.effects)
        if (e.choosesHand) pack.name(e.token!),
  };
  return showDialog<Play>(
    context: context,
    // The first post-selection gesture belongs to the new hand immediately.
    animationStyle: AnimationStyle.noAnimation,
    builder: (c) => Dialog(
      key: const ValueKey('convert-choice'),
      insetPadding: const EdgeInsets.all(12),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 684),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 10, 10, 10),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          c.tr(developing ? 'play.develop' : 'play.convert'),
                          style: heading(18),
                        ),
                        Text(
                          developing
                              ? c.tr('play.developHint')
                              : c.tr('play.convertHint', results.join('、')),
                          style: heading(14, color: Tone.gold),
                        ),
                      ],
                    ),
                  ),
                  TextButton(
                    key: const ValueKey('convert-cancel'),
                    onPressed: () => Navigator.pop(c),
                    child: Text(c.tr('cancel')),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(12),
                child: Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    for (final option in options)
                      Semantics(
                        button: true,
                        label:
                            '${options.indexOf(option) + 1} · ${pack.name(id(option))}',
                        child: InkWell(
                          key: ValueKey(
                            'convert-choice-${option.option ?? option.handTarget}',
                          ),
                          onTap: () => Navigator.pop(c, option),
                          child: SizedBox(
                            width: MediaQuery.sizeOf(c).height < 430
                                ? 116
                                : 145,
                            child: AspectRatio(
                              aspectRatio: BattleCardWidget.ratio,
                              child: IgnorePointer(
                                child: BattleCardWidget(
                                  pack: pack,
                                  card: pack.rules[id(option)],
                                  tilt: false,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
