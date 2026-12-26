import 'package:material_ui/material_ui.dart';

import '../style.dart';

enum _Cut { attack, defense }

/// Full cards supply their own frame. Board tiles set [size] to draw a
/// separate attack or armour badge with its own silhouette.
class FieldStat extends StatelessWidget {
  const FieldStat.cost(this.number, {super.key})
    : size = null,
      _cut = null,
      raised = false,
      wounded = false;
  const FieldStat.attack(
    this.number, {
    super.key,
    this.size,
    this.raised = false,
  }) : _cut = _Cut.attack,
       wounded = false;
  const FieldStat.defense(
    this.number, {
    super.key,
    this.size,
    this.raised = false,
    this.wounded = false,
  }) : _cut = _Cut.defense;
  final int? number;
  final _Cut? _cut;
  final double? size;
  final bool raised, wounded;
  @override
  Widget build(BuildContext context) {
    final cut = _cut;
    final side = size;
    final color = switch (cut) {
      null => Tone.deep,
      _Cut.attack => const Color(0xffa43c26),
      _Cut.defense => const Color(0xff18504b),
    };
    Widget mark(Widget value) => !raised && !wounded
        ? value
        : Stack(
            fit: StackFit.expand,
            clipBehavior: Clip.none,
            children: [
              value,
              Positioned(
                top: wounded ? null : -4,
                bottom: wounded ? -4 : null,
                right: -3,
                child: Icon(
                  wounded ? Icons.arrow_drop_down : Icons.arrow_drop_up,
                  size: 16,
                  color: wounded ? Tone.gold : Tone.mint,
                  shadows: const [Shadow(color: Colors.black, blurRadius: 2)],
                ),
              ),
            ],
          );
    if (side == null || cut == null) {
      return Padding(
        padding: const EdgeInsets.all(3),
        child: DecoratedBox(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: raised || wounded ? color : null,
          ),
          child: mark(
            _FrameValue(
              number,
              cut == null ? 26 : 22,
              cut == null ? Tone.deep : Colors.white,
            ),
          ),
        ),
      );
    }
    return SizedBox.square(
      dimension: side,
      child: CustomPaint(
        painter: _Stamp(cut, color),
        child: Padding(
          padding: EdgeInsets.only(
            left: side * .11,
            right: side * .11,
            bottom: cut == _Cut.defense ? side * .08 : 0,
          ),
          child: mark(_FrameValue(number, side * .8, Colors.white)),
        ),
      ),
    );
  }
}

class _Stamp extends CustomPainter {
  const _Stamp(this.cut, this.color);
  final _Cut cut;
  final Color color;
  @override
  void paint(Canvas c, Size s) {
    c.save();
    c.scale(s.width / 32, s.height / 32);
    final p = switch (cut) {
      _Cut.attack =>
        Path()
          ..moveTo(2, 1.5)
          ..lineTo(24, 1.5)
          ..lineTo(31, 9)
          ..lineTo(31, 23)
          ..lineTo(24, 30.5)
          ..lineTo(2, 30.5)
          ..close(),
      _Cut.defense =>
        Path()
          ..moveTo(1.5, 1.5)
          ..lineTo(30.5, 1.5)
          ..lineTo(30.5, 15.5)
          ..quadraticBezierTo(30, 26, 16, 31)
          ..quadraticBezierTo(2, 26, 1.5, 15.5)
          ..close(),
    };
    c.drawPath(
      p.shift(const Offset(.4, 1)),
      Paint()
        ..color = const Color(0x76091718)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.25,
    );
    c.drawPath(p, Paint()..color = color);
    c.drawPath(
      p,
      Paint()
        ..color = const Color(0xfff5e7c3)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.35,
    );
    c.restore();
  }

  @override
  bool shouldRepaint(_Stamp oldDelegate) =>
      color != oldDelegate.color || cut != oldDelegate.cut;
}

// The shared frame already paints the badge. Only game values go on top.
class _FrameValue extends StatelessWidget {
  const _FrameValue(this.number, this.size, this.color);
  final int? number;
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) => FittedBox(
    fit: BoxFit.scaleDown,
    child: number == null
        ? Icon(Icons.remove, size: 20, color: color)
        : Text('$number', style: figures(size, color: color, spacing: 0)),
  );
}

class OperationBadge extends StatelessWidget {
  const OperationBadge(this.cost, {super.key, required this.scale})
    : printed = false;
  const OperationBadge.printed(this.cost, {super.key})
    : scale = 1,
      printed = true;
  final bool printed;
  final int cost;
  final double scale;
  @override
  Widget build(BuildContext context) => printed
      ? Padding(
          padding: const EdgeInsets.all(3),
          child: _FrameValue(cost, 18, Tone.gold),
        )
      : DecoratedBox(
          decoration: BoxDecoration(
            color: const Color(0xf4122020),
            border: Border.all(
              color: const Color(0xffd5c6a4),
              width: scale * .9,
            ),
            borderRadius: BorderRadius.circular(2.5 * scale),
          ),
          child: Padding(
            padding: EdgeInsets.only(
              left: 2 * scale,
              right: 4 * scale,
              top: scale,
              bottom: scale,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.double_arrow, size: 13 * scale, color: Tone.gold),
                Text('$cost', style: figures(17 * scale, spacing: 0)),
              ],
            ),
          ),
        );
}
