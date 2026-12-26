import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/core.dart';
import '../../pack/kpack.dart';
import '../../state/animation_director.dart';
import '../cards/battle_card.dart';
import '../cards/card_back.dart';
import '../style.dart';
import '../words.dart';

/// Shared by a live table and automatic replay. The event carries the only
/// identity we may show. A face-down counter never consults hand/discard data.
class CardShowcase extends StatelessWidget {
  const CardShowcase({
    super.key,
    required this.director,
    required this.pack,
    required this.viewer,
  });

  final AnimationDirector director;
  final KPack pack;
  final Side viewer;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: director,
    builder: (context, _) {
      final e = director.event;
      if (e == null || !showCardEvent(e, viewer)) {
        return const SizedBox.shrink();
      }
      final secret = e.type == EventType.secretSet;
      final card = secret ? null : pack.rules.cards[e.cardId];
      if (!secret && card == null) return const SizedBox.shrink();
      final counter = e.type == EventType.reveal;
      final mine = e.side == viewer;
      final accent = counter
          ? Tone.gold
          : mine
          ? Tone.mint
          : Tone.red;
      final title = context.tr(
        secret
            ? 'battle.playCounter'
            : counter
            ? 'battle.counterFired'
            : 'battle.orderPlayed',
      );
      final instant = MediaQuery.disableAnimationsOf(context);
      return LayoutBuilder(
        builder: (context, c) {
          final h = math.min(
            358.0,
            math.min(
              c.maxHeight * .66,
              c.maxWidth * .84 / BattleCardWidget.ratio,
            ),
          );
          final w = h * BattleCardWidget.ratio;
          final banner = math.min(c.maxWidth * .93, math.max(w + 32, 178.0));
          final label = '${context.tr('player.${e.side?.name}')}   ·   $title';
          return AnimatedBuilder(
            animation: director.clock,
            child: GestureDetector(
              key: ValueKey(
                'showcase-${e.type.name}-${secret ? 'back' : card!.id}',
              ),
              behavior: HitTestBehavior.opaque,
              onTap: director.next,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: banner,
                    height: math.min(36, c.maxHeight * .15),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: Tone.deep,
                      border: Border.symmetric(
                        horizontal: BorderSide(color: accent, width: 1.4),
                      ),
                      boxShadow: const [
                        BoxShadow(color: Colors.black45, blurRadius: 10),
                      ],
                    ),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(
                        children: [
                          Icon(
                            counter
                                ? Icons.radar
                                : secret
                                ? Icons.lock_outline
                                : Icons.description_outlined,
                            color: accent,
                            size: 17,
                          ),
                          const SizedBox(width: 8),
                          Text(label, style: heading(16, color: accent)),
                        ],
                      ),
                    ),
                  ),
                  SizedBox(height: math.min(7, c.maxHeight * .035)),
                  Container(
                    width: w,
                    height: h,
                    decoration: BoxDecoration(
                      borderRadius: corners,
                      boxShadow: [
                        BoxShadow(
                          color: accent.withValues(alpha: .32),
                          blurRadius: 21,
                          spreadRadius: 1,
                        ),
                        const BoxShadow(
                          color: Colors.black54,
                          blurRadius: 9,
                          offset: Offset(2, 6),
                        ),
                      ],
                    ),
                    child: secret
                        ? const CardBack()
                        : BattleCardWidget(
                            pack: pack,
                            card: card!,
                            tilt: false,
                          ),
                  ),
                ],
              ),
            ),
            builder: (context, child) {
              final t = director.progress;
              final enter = instant
                  ? 1.0
                  : Curves.easeOutCubic.transform((t / .2).clamp(0, 1));
              final exit = instant
                  ? 0.0
                  : Curves.easeInQuad.transform(((t - .84) / .16).clamp(0, 1));
              final side = mine ? 1.0 : -1.0;
              final matrix = Matrix4.identity()
                ..setEntry(3, 2, .001)
                ..rotateY(counter ? (1 - enter) * side * 1.34 : 0)
                ..rotateZ((1 - enter) * side * .085)
                ..scaleByDouble(
                  .82 + .18 * enter - .14 * exit,
                  .82 + .18 * enter - .14 * exit,
                  1,
                  1,
                );
              return Stack(
                fit: StackFit.expand,
                children: [
                  IgnorePointer(
                    child: ColoredBox(
                      color: const Color(0xff050f11)
                          .withValues(alpha: .55 * enter * (1 - exit)),
                    ),
                  ),
                  Center(
                    child: Transform.translate(
                      offset: Offset(
                        0,
                        side * h * ((1 - enter) * .30 - exit * .12),
                      ),
                      child: Opacity(
                        opacity: (enter * (1 - exit)).clamp(0, 1),
                        child: Transform(
                          transform: matrix,
                          alignment: Alignment.center,
                          child: child,
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          );
        },
      );
    },
  );
}
