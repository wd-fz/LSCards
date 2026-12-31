import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/core.dart';
import '../../pack/kpack.dart';
import '../../state/animation_director.dart';
import '../cards/battle_card.dart';
import '../style.dart';
import '../words.dart';
import 'draw_flight.dart';
import 'stage.dart';

/// Shared by the live table and automatic replay. Only private draws may
/// consult the viewer's own hand. A counter requires a public reveal.
class CardShowcase extends StatelessWidget {
  const CardShowcase({
    super.key,
    required this.director,
    required this.pack,
    required this.viewer,
    this.handBounds,
    this.view,
  });

  final AnimationDirector director;
  final KPack pack;
  final Side viewer;
  final GlobalKey? handBounds;
  final PlayerView? view;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: director,
    builder: (context, _) {
      final draw = director.draw;
      if (draw != null && draw.viewer == viewer) {
        return IgnorePointer(
          child: DrawFlight(
            key: const ValueKey('draw-flight'),
            batch: draw,
            clock: director.clock,
            pack: pack,
            handBounds: handBounds,
            view: view,
            landingOrder: view?.side == viewer
                ? director.fanOrder(view!, entering: draw)
                : const [],
          ),
        );
      }
      final e = director.event;
      if (e == null || !showCardEvent(e)) {
        return const SizedBox.shrink();
      }
      final card = pack.rules.resolve(e.cardId!);
      if (card == null) return const SizedBox.shrink();
      final counter = e.type == EventType.reveal;
      final mine = e.side == viewer;
      final accent = counter
          ? Tone.gold
          : mine
          ? Tone.mint
          : Tone.red;
      final title = context.tr(
        counter ? 'battle.counterFired' : 'battle.orderPlayed',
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
          final face = GestureDetector(
            key: ValueKey('showcase-${e.type.name}-${card.id}'),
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
                              ? Icons.question_mark_rounded
                              : Icons.priority_high_rounded,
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
                  child: BattleCardWidget(pack: pack, card: card, tilt: false),
                ),
              ],
            ),
          );
          BannerPose motion(double t) {
            // Let the sweep cross the affected cards before the showcase
            // covers the centre. The showcase still ends at the same time.
            final start = director.conversions == null ? 0.0 : .12;
            final enter = instant
                ? 1.0
                : Curves.easeOutCubic.transform(
                    ((t - start) / (.2 - start)).clamp(0, 1),
                  );
            final exit = instant
                ? 0.0
                : Curves.easeInOut.transform(((t - .58) / .15).clamp(0, 1));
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

            return (
              matrix: matrix,
              offset: Offset(0, side * h * ((1 - enter) * .30 - exit * .12)),
              opacity: (enter * (1 - exit)).clamp(0, 1),
            );
          }

          final stage = director.playback;
          if (stage is BattleStage &&
              stage.active &&
              !instant &&
              !pack.style(card.id).foil) {
            return stage.banner(face, motion);
          }
          return AnimatedBuilder(
            animation: director.clock,
            child: face,
            builder: (context, child) {
              final pose = motion(director.progress);
              return Stack(
                fit: StackFit.expand,
                children: [
                  IgnorePointer(
                    child: ColoredBox(
                      color: const Color(0xff050f11)
                          .withValues(alpha: .55 * pose.opacity),
                    ),
                  ),
                  // Leave the board clear for the last impact. The invisible
                  // face must never intercept gestures during that interval.
                  if (pose.opacity > 0 || director.progress < .2)
                    Center(
                      child: Transform.translate(
                        offset: pose.offset,
                        child: Opacity(
                          opacity: pose.opacity,
                          child: Transform(
                            transform: pose.matrix,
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
