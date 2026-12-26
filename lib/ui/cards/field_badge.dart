import 'package:material_ui/material_ui.dart';

import '../style.dart';

enum _Cut { cost, attack, defense }

/// Points, firepower and armour retain separate silhouettes in greyscale.
class FieldStat extends StatelessWidget {
  const FieldStat.cost(this.number, {super.key})
    : size = 34,
      _cut = _Cut.cost,
      raised = false,
      wounded = false;
  const FieldStat.attack(
    this.number, {
    super.key,
    required this.size,
    this.raised = false,
  }) : _cut = _Cut.attack,
       wounded = false;
  const FieldStat.defense(
    this.number, {
    super.key,
    required this.size,
    this.raised = false,
    this.wounded = false,
  }) : _cut = _Cut.defense;
  final int number;
  final _Cut _cut;
  final double size;
  final bool raised, wounded;
  @override
  Widget build(BuildContext context) {
    final cost = _cut == _Cut.cost;
    final color = raised
        ? const Color(0xff2c6e38)
        : wounded
        ? const Color(0xff8f3226)
        : switch (_cut) {
            _Cut.cost => const Color(0xff142322),
            _Cut.attack => const Color(0xffa43c26),
            _Cut.defense => const Color(0xff18504b),
          };
    return SizedBox(
      width: size,
      height: cost ? size * 1.17 : size,
      child: CustomPaint(
        painter: _Stamp(_cut, color),
        child: Padding(
          padding: EdgeInsets.only(
            left: size * .11,
            right: size * .11,
            bottom: cost
                ? size * .16
                : _cut == _Cut.defense
                ? size * .08
                : 0,
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              '$number',
              style: figures(
                size * (cost ? .88 : .8),
                color: cost ? const Color(0xffffdf94) : Colors.white,
                spacing: 0,
              ),
            ),
          ),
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
      _Cut.cost =>
        Path()
          ..moveTo(1, 1)
          ..lineTo(31, 1)
          ..lineTo(31, 24)
          ..lineTo(16, 31)
          ..lineTo(1, 24)
          ..close(),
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
    final rim = cut == _Cut.cost
        ? const Color(0xffe5b76b)
        : const Color(0xfff5e7c3);
    c.drawPath(
      p,
      Paint()
        ..color = rim
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.35,
    );
    if (cut == _Cut.cost) {
      c.drawPath(
        Path()
          ..moveTo(3.4, 4)
          ..lineTo(3.4, 22.7)
          ..lineTo(16, 28.3)
          ..lineTo(28.6, 22.7)
          ..lineTo(28.6, 4),
        Paint()
          ..color = const Color(0xaac69a51)
          ..style = PaintingStyle.stroke
          ..strokeWidth = .65,
      );
    }
    c.restore();
  }

  @override
  bool shouldRepaint(_Stamp oldDelegate) =>
      color != oldDelegate.color || cut != oldDelegate.cut;
}

class OperationBadge extends StatelessWidget {
  const OperationBadge(this.cost, {super.key, required this.scale});
  final int cost;
  final double scale;
  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: const Color(0xf4122020),
      border: Border.all(color: const Color(0xffd5c6a4), width: scale * .9),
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
