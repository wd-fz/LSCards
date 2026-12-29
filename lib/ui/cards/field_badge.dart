import 'package:material_ui/material_ui.dart';

import '../style.dart';
import 'stock.dart';

/// The number compares to the print. Damage compares to the current peak:
/// a reinforced unit can be wounded and still have green defense.
Color statInk(int value, int base) => value < base
    ? const Color(0xffff7560)
    : value > base
    ? const Color(0xffa6e57f)
    : Stock.ivory;

class FieldStat extends StatelessWidget {
  const FieldStat.cost(this.number, {super.key, this.reserved = false})
    : cost = true,
      base = number,
      maximum = number,
      headquarters = false;
  const FieldStat.attack(this.number, {super.key, required this.base})
    : maximum = number,
      cost = false,
      reserved = false,
      headquarters = false;
  const FieldStat.defense(
    this.number, {
    super.key,
    required this.base,
    required this.maximum,
    this.headquarters = false,
  }) : cost = false,
       reserved = false;

  final int number, base, maximum;
  final bool cost, headquarters, reserved;
  bool get raised => number > base;
  bool get lowered => number < base;
  bool get wounded => number < maximum;

  @override
  Widget build(BuildContext context) {
    if (cost) {
      return _Number(number, color: reserved ? Stock.black : Stock.ivory);
    }
    final ink = statInk(number, base);
    final wideWound = wounded && number >= 10;
    final value = Stack(
      fit: StackFit.expand,
      children: [
        if (wounded) CustomPaint(painter: _Impact(headquarters)),
        FractionallySizedBox(
          alignment: Alignment.topLeft,
          widthFactor: wideWound ? .92 : 1,
          heightFactor: headquarters
              ? .84
              : wideWound
              ? .9
              : 1,
          child: _Number(number, color: ink),
        ),
        if (raised || lowered && !wounded)
          FractionallySizedBox(
            alignment: raised ? Alignment.topRight : Alignment.bottomRight,
            widthFactor: .32,
            heightFactor: .32,
            child: FittedBox(
              child: Icon(
                raised ? Icons.arrow_drop_up : Icons.arrow_drop_down,
                color: ink,
              ),
            ),
          ),
      ],
    );
    if (headquarters) {
      return CustomPaint(painter: const _Shield(), child: value);
    }
    return DecoratedBox(decoration: Stock.plaque(radius: 6), child: value);
  }
}

/// Two chips cut across the enamel rim, leaving the centre clear for digits.
/// Keep the marks fixed in card coordinates, including during a hit animation.
class _Impact extends CustomPainter {
  const _Impact(this.shield);
  final bool shield;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 34, size.height / 34);
    if (shield) {
      canvas.translate(4, 3);
      canvas.scale(.84);
    }
    final cut = Path()
      ..moveTo(18, 34)
      ..lineTo(25, 29)
      ..lineTo(24, 28)
      ..lineTo(30, 23)
      ..lineTo(29, 21)
      ..lineTo(34, 14)
      ..lineTo(33, 23)
      ..lineTo(31, 26)
      ..lineTo(33, 26)
      ..lineTo(27, 31)
      ..lineTo(28, 32)
      ..close()
      ..moveTo(20, 30)
      ..lineTo(29, 20)
      ..lineTo(25, 26)
      ..close();
    final paint = Paint();
    canvas.drawPath(cut.shift(const Offset(0, 1)), paint..color = Stock.paper);
    canvas.drawPath(cut, paint..color = const Color(0xff92261b));
    canvas.drawPath(
      Path()
        ..moveTo(21, 33)
        ..lineTo(29, 26)
        ..lineTo(27, 26)
        ..lineTo(33, 19)
        ..lineTo(30, 27)
        ..close(),
      paint..color = const Color(0xfff36342),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Impact oldDelegate) => shield != oldDelegate.shield;
}

class _Shield extends CustomPainter {
  const _Shield();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 40, size.height / 34);
    final path = Path()
      ..moveTo(2, 2)
      ..quadraticBezierTo(20, -.5, 38, 2)
      ..lineTo(38, 16)
      ..quadraticBezierTo(38, 25, 20, 33)
      ..quadraticBezierTo(2, 25, 2, 16)
      ..close();
    canvas.drawPath(path, Paint()..color = Stock.ink);
    canvas.drawPath(
      path,
      Paint()
        ..color = Stock.trim
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Shield oldDelegate) => false;
}

class _Number extends StatelessWidget {
  const _Number(this.number, {this.color = Stock.ivory});
  final int number;
  final Color color;
  @override
  Widget build(BuildContext context) => FittedBox(
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
      child: Text(
        '$number',
        style: figures(32, color: color, spacing: 0).copyWith(height: 1.03),
        textScaler: TextScaler.noScaling,
      ),
    ),
  );
}

class OperationBadge extends StatelessWidget {
  const OperationBadge(this.cost, {super.key, required this.available})
    : printed = false;
  const OperationBadge.printed(this.cost, {super.key})
    : printed = true,
      available = true;
  final bool printed, available;
  final int cost;
  @override
  Widget build(BuildContext context) {
    final value = _Number(cost, color: available ? Stock.amber : Stock.ivory);
    return printed
        ? value
        : DecoratedBox(decoration: Stock.plaque(), child: value);
  }
}
