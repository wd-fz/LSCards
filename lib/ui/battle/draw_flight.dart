import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/core.dart' show PlayerView;
import '../../pack/kpack.dart';
import '../../state/animation_director.dart';
import '../cards/battle_card.dart';
import '../cards/card_back.dart';
import '../cards/stock.dart';
import '../style.dart';
import '../words.dart';
import 'hand.dart';

/// Consecutive draws share a single fan. Faces are built at reading size
/// once, then moved and flipped by the compositor.
class DrawFlight extends StatelessWidget {
  const DrawFlight({
    super.key,
    required this.batch,
    required this.clock,
    required this.pack,
    required this.handBounds,
    required this.landingOrder,
    required this.view,
  });

  final DrawBatch batch;
  final Animation<double> clock;
  final KPack pack;
  final GlobalKey? handBounds;
  final List<int> landingOrder;
  final PlayerView? view;

  Rect? _destination(BuildContext context, int slot) {
    final fan = handBounds?.currentContext?.findRenderObject();
    final overlay = context.findRenderObject();
    if (slot < 0 ||
        fan is! RenderBox ||
        !fan.hasSize ||
        overlay is! RenderBox) {
      return null;
    }
    final origin = overlay.globalToLocal(fan.localToGlobal(Offset.zero));
    return handSlotRect(fan.size, landingOrder.length, slot).shift(origin);
  }

  @override
  Widget build(BuildContext context) {
    final count = batch.cards.length;
    final mine = batch.mine;
    final accent = batch.overflow ? Tone.red : Stock.amber;
    final title = context.tr(
      batch.overflow
          ? 'ui.overdrawFlight'
          : mine
          ? 'ui.drawFlight'
          : 'ui.enemyDraw',
      count,
    );
    final faces = [
      for (final (i, card) in batch.cards.indexed)
        if (mine && card.face != null && pack.rules.resolve(card.face!) != null)
          BattleCardWidget(
            key: ValueKey('draw-face-$i'),
            pack: pack,
            card: pack.rules[card.face!],
            tilt: false,
            look: pack.style(card.face!).copyWith(foil: false),
          )
        else
          null,
    ];
    final backs = [
      for (var i = 0; i < count; i++) CardBack(key: ValueKey('draw-back-$i')),
    ];
    return LayoutBuilder(
      builder: (context, c) {
        final size = c.biggest;
        final width = math.min(
          size.width * .92 / count,
          math.min(mine ? 214.0 : 86.0, size.height * (mine ? .40 : .20)),
        );
        final height = width / BattleCardWidget.ratio;
        final row = size.height * (mine ? .46 : .30);
        final label = Center(
          child: DecoratedBox(
            decoration: Stock.plaque(),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 3),
              child: Text(title, style: heading(16, color: accent)),
            ),
          ),
        );
        return AnimatedBuilder(
          animation: clock,
          builder: (context, _) {
            final time = clock.value;
            final leave = Curves.easeInOutCubic.transform(
              ((time - DrawBatch.landingStart) / (1 - DrawBatch.landingStart))
                  .clamp(0.0, 1.0),
            );
            Widget flight(int i) {
              final offset = i - (count - 1) / 2;
              final t = ((time - .065 * i) / .39).clamp(0.0, 1.0);
              final enter = Curves.easeOutCubic.transform(t);
              final turn = Curves.easeInOut.transform(t);
              final face = faces[i];
              final show = face != null && turn >= .5;
              final flip = face == null
                  ? 0.0
                  : (turn - (show ? 1 : 0)) * math.pi;
              final index = batch.cards[i].positionIn(view);
              final slot = index == null ? -1 : landingOrder.indexOf(index);
              final target = leave > 0 ? _destination(context, slot) : null;
              final start = Offset(
                size.width + width * .18,
                size.height * (mine ? .55 : .14),
              );
              final center = Offset(
                size.width / 2 + offset * width,
                row + offset.abs() * height * .026,
              );
              final end =
                  target?.center ??
                  (batch.overflow
                      ? center - Offset(0, height * .24)
                      : Offset(
                          size.width * .50,
                          size.height * (mine ? .96 : .03),
                        ));
              final at =
                  Offset.lerp(Offset.lerp(start, center, enter), end, leave)! -
                  Offset(
                    0,
                    height *
                        (.28 * enter * (1 - enter) + .14 * leave * (1 - leave)),
                  );
              final scale =
                  (.32 + enter * .68) * (1 - leave) +
                  leave * (target == null ? .32 : target.width / width);
              final tilt =
                  (1 - enter) * .28 +
                  offset * .035 * (1 - leave) +
                  (target == null
                      ? 0
                      : leave * handTilt(landingOrder.length, slot));
              return Positioned(
                top: 0,
                left: 0,
                width: width,
                height: height,
                child: Transform(
                  alignment: Alignment.center,
                  transform: Matrix4.identity()
                    ..translateByDouble(
                      at.dx - width / 2,
                      at.dy - height / 2,
                      0,
                      1,
                    )
                    ..setEntry(3, 2, .001)
                    ..rotateZ(tilt)
                    ..rotateY(flip)
                    ..scaleByDouble(scale, scale, scale, 1),
                  child: Opacity(
                    opacity: enter * (target == null ? 1 - leave : 1),
                    child: RepaintBoundary(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: corners,
                          boxShadow: [
                            const BoxShadow(
                              color: Colors.black87,
                              blurRadius: 18,
                              offset: Offset(1, 8),
                            ),
                            BoxShadow(
                              color: accent.withValues(alpha: .42),
                              blurRadius: 12,
                            ),
                          ],
                        ),
                        child: show ? face : backs[i],
                      ),
                    ),
                  ),
                ),
              );
            }

            return Stack(
              fit: StackFit.expand,
              children: [
                for (var i = 0; i < count; i++) flight(i),
                Positioned(
                  top: math.max(2.0, row - height / 2 - 41),
                  left: 0,
                  right: 0,
                  child: Opacity(
                    opacity: (time * 5).clamp(0.0, 1.0) * (1 - leave),
                    child: label,
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }
}
