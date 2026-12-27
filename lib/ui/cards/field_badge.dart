import 'package:material_ui/material_ui.dart';

import '../style.dart';
import 'stock.dart';

/// Dark enamel number plaques. Only changed values use a coloured backing.
/// A corner arrow also conveys the change when colour is hard to distinguish.
class FieldStat extends StatelessWidget {
  const FieldStat.cost(this.number, {super.key, this.reserved = false})
    : cost = true,
      raised = false,
      wounded = false,
      headquarters = false;
  const FieldStat.attack(this.number, {super.key, this.raised = false})
    : cost = false,
      reserved = false,
      wounded = false,
      headquarters = false;
  const FieldStat.defense(
    this.number, {
    super.key,
    this.raised = false,
    this.wounded = false,
    this.headquarters = false,
  }) : cost = false,
       reserved = false;

  final int? number;
  final bool cost, raised, wounded, headquarters, reserved;

  @override
  Widget build(BuildContext context) {
    if (cost) {
      return _Number(number, color: reserved ? Stock.black : Stock.ivory);
    }
    final color = wounded
        ? const Color(0xff812c25)
        : raised
        ? const Color(0xff305625)
        : Stock.ink;
    final value = Stack(
      fit: StackFit.expand,
      children: [
        Padding(
          padding: EdgeInsets.only(bottom: headquarters ? 4 : 0),
          child: _Number(number),
        ),
        if (wounded || raised)
          FractionallySizedBox(
            alignment: wounded ? Alignment.bottomRight : Alignment.topRight,
            widthFactor: .36,
            heightFactor: .36,
            child: FittedBox(
              child: Icon(
                wounded ? Icons.arrow_drop_down : Icons.arrow_drop_up,
                color: Stock.ivory,
              ),
            ),
          ),
      ],
    );
    if (headquarters) return CustomPaint(painter: _Shield(color), child: value);
    return DecoratedBox(
      decoration: Stock.plaque(color: color, radius: 6),
      child: value,
    );
  }
}

class _Shield extends CustomPainter {
  const _Shield(this.color);
  final Color color;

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
    canvas.drawPath(path, Paint()..color = color);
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
  bool shouldRepaint(_Shield oldDelegate) => color != oldDelegate.color;
}

class _Number extends StatelessWidget {
  const _Number(this.number, {this.color = Stock.ivory});
  final int? number;
  final Color color;
  @override
  Widget build(BuildContext context) => FittedBox(
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
      child: Text(
        number == null ? '–' : '$number',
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
