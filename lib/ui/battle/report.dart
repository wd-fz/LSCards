import 'package:material_ui/material_ui.dart';

import '../../core/core.dart';
import '../../pack/kpack.dart';
import '../../state/match_controller.dart';
import '../cards/battle_card.dart';
import '../style.dart';
import '../words.dart';

Future<int?> showBattleReport(
  BuildContext context,
  KPack pack,
  ReplayTimeline replay,
  int step,
) => showDialog<int>(
  context: context,
  builder: (_) => _Report(pack: pack, replay: replay, initial: step),
);

class _Report extends StatefulWidget {
  const _Report({
    required this.pack,
    required this.replay,
    required this.initial,
  });
  final KPack pack;
  final ReplayTimeline replay;
  final int initial;
  @override
  State<_Report> createState() => _ReportState();
}

class _ReportState extends State<_Report> {
  late final report = widget.replay.report;
  late final seats = widget.replay.view(0, Side.a);
  late final aColor = factionColor(widget.pack, seats.me.faction);
  late final bColor = aColor == Tone.cyan ? Tone.orange : Tone.cyan;
  late int step = widget.initial;
  int get last => report.points.length - 1;
  void _seek(int n) => setState(() => step = n);

  @override
  Widget build(BuildContext context) {
    final point = report.points[step];
    final a = point.a, b = point.b;
    final size = MediaQuery.sizeOf(context);
    final narrow = size.width < 550;
    final short = size.height < 610;
    final prev = report.changeFrom(step, forward: false);
    final next = report.changeFrom(step, forward: true);
    final start = report.turnStart(step);
    return Dialog(
      insetPadding: const EdgeInsets.all(12),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 680),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(
                  narrow ? 13 : 24,
                  10,
                  narrow ? 13 : 24,
                  4,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Text(
                          context.tr('report.title'),
                          style: heading(narrow ? 18 : 21),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              point.turn == 0
                                  ? context.tr('history.first')
                                  : context.tr('turn', point.turn),
                              style: heading(15, color: Tone.gold),
                            ),
                          ),
                        ),
                        Text(
                          '$step / $last',
                          key: const ValueKey('report-index'),
                          style: figures(17, color: Tone.secondary),
                        ),
                        IconButton(
                          tooltip: context.tr('close'),
                          onPressed: () => Navigator.pop(context),
                          icon: const Icon(Icons.close),
                        ),
                      ],
                    ),
                    const Divider(),
                    Row(
                      children: [
                        Expanded(
                          child: _seat(
                            Side.a,
                            seats.me.faction,
                            a.defense,
                            narrow,
                          ),
                        ),
                        Text(
                          context.tr('report.goal'),
                          style: const TextStyle(
                            fontSize: 12,
                            color: Tone.secondary,
                          ),
                        ),
                        Expanded(
                          child: _seat(
                            Side.b,
                            seats.opponent.faction,
                            b.defense,
                            narrow,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    _graph(
                      short
                          ? 96
                          : narrow
                          ? 134
                          : 176,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      context.tr('report.line'),
                      style: const TextStyle(
                        fontSize: 12,
                        color: Tone.secondary,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        _jump('prev', prev),
                        _jump('start', start == step ? null : start),
                        _jump('next', next),
                      ],
                    ),
                    const Divider(),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        context.tr('report.through'),
                        style: const TextStyle(color: Tone.dim, fontSize: 12),
                      ),
                    ),
                    const SizedBox(height: 6),
                    for (final (key, left, right) in [
                      ('deploy', a.deployed, b.deployed),
                      ('death', a.lost, b.lost),
                      ('orders', a.orders, b.orders),
                      ('reveal', a.revealed, b.revealed),
                      ('capture', a.captured, b.captured),
                    ])
                      _comparison(key, left, right),
                  ],
                ),
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(
                narrow ? 13 : 24,
                10,
                narrow ? 13 : 24,
                short ? 10 : 18,
              ),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  key: const ValueKey('report-go'),
                  onPressed: () => Navigator.pop(context, step),
                  icon: const Icon(Icons.play_arrow_rounded),
                  label: Text(context.tr('report.go', step)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _jump(String key, int? to) => Flexible(
    child: TextButton(
      key: ValueKey('report-$key'),
      style: TextButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 4),
      ),
      onPressed: to == null ? null : () => _seek(to),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(context.tr('report.$key')),
      ),
    ),
  );

  Widget _seat(Side side, String faction, int health, bool narrow) {
    final left = side == Side.a;
    final color = left ? aColor : bColor;
    final name = context.tr('player.${side.name}');
    return Row(
      textDirection: left ? TextDirection.ltr : TextDirection.rtl,
      children: [
        Text('$health', style: figures(narrow ? 23 : 29, color: color)),
        const SizedBox(width: 7),
        Flexible(
          child: Text(
            narrow ? name : '$name · ${widget.pack.name(faction)}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: heading(narrow ? 13 : 15, color: color),
          ),
        ),
      ],
    );
  }

  Widget _comparison(String key, int left, int right) {
    Widget bar(int n, Color color, bool alignLeft) => Expanded(
      child: Align(
        alignment: alignLeft ? Alignment.centerLeft : Alignment.centerRight,
        child: FractionallySizedBox(
          widthFactor: n / (left + right == 0 ? 1 : left + right),
          child: Container(height: 4, color: color),
        ),
      ),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          SizedBox(
            width: 32,
            child: Text('$left', style: figures(17, color: aColor)),
          ),
          bar(left, aColor, false),
          SizedBox(
            width: 94,
            child: Text(
              context.tr('report.$key'),
              style: const TextStyle(fontSize: 13),
              textAlign: TextAlign.center,
            ),
          ),
          bar(right, bColor, true),
          SizedBox(
            width: 32,
            child: Text(
              '$right',
              style: figures(17, color: bColor),
              textAlign: TextAlign.end,
            ),
          ),
        ],
      ),
    );
  }

  Widget _graph(double height) => SizedBox(
    height: height,
    child: LayoutBuilder(
      builder: (context, c) {
        void jump(Offset at) =>
            _seek((last * at.dx / c.maxWidth).round().clamp(0, last));
        String status(int i) {
          final point = report.points[i];
          final front = context.tr(
            point.front == null
                ? 'battle.neutral'
                : 'player.${point.front!.name}',
          );
          final score = context.tr(
            'report.legend',
            point.a.defense,
            point.b.defense,
            front,
          );
          return "${context.tr('report.location', i)} · $score";
        }

        return Semantics(
          slider: true,
          label: context.tr('report.title'),
          value: status(step),
          increasedValue: step < last ? status(step + 1) : null,
          decreasedValue: step > 0 ? status(step - 1) : null,
          onIncrease: step < last ? () => _seek(step + 1) : null,
          onDecrease: step > 0 ? () => _seek(step - 1) : null,
          child: MouseRegion(
            cursor: SystemMouseCursors.precise,
            child: GestureDetector(
              key: const ValueKey('report-plot'),
              onTapUp: (d) => jump(d.localPosition),
              onHorizontalDragUpdate: (d) => jump(d.localPosition),
              behavior: HitTestBehavior.opaque,
              child: CustomPaint(
                size: c.biggest,
                painter: _DefensePlot(report, step, aColor, bColor),
              ),
            ),
          ),
        );
      },
    ),
  );
}

Widget finalDefense(BattleReport report, String a, String b) {
  final last = report.points.last;
  return ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: 420),
    child: Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(
              child: Text(
                '$a  ${last.a.defense}',
                style: heading(16, color: Tone.cyan),
              ),
            ),
            Flexible(
              child: Text(
                '$b  ${last.b.defense}',
                style: heading(16, color: Tone.orange),
              ),
            ),
          ],
        ),
        if (report.points.length > 1)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: CustomPaint(
              size: const Size(420, 98),
              painter: _DefensePlot(
                report,
                report.points.length - 1,
                Tone.cyan,
                Tone.orange,
              ),
            ),
          ),
      ],
    ),
  );
}

class _DefensePlot extends CustomPainter {
  const _DefensePlot(this.report, this.step, this.a, this.b);
  final BattleReport report;
  final int step;
  final Color a, b;
  @override
  void paint(Canvas canvas, Size size) {
    final points = report.points;
    final w = size.width, h = size.height - 12;
    final paint = Paint();
    double x(int i) => i * w / (points.length - 1);
    double y(int hp) => h - 6 - (h - 12) * hp / report.peak;
    canvas.drawRect(Offset.zero & size, paint..color = Tone.deep);
    for (var i = 1; i < 4; i++) {
      canvas.drawLine(
        Offset(0, h * i / 4),
        Offset(w, h * i / 4),
        paint..color = Tone.panel,
      );
    }
    for (var i = 1; i < points.length; i++) {
      final color = switch (points[i - 1].front) {
        Side.a => a,
        Side.b => b,
        null => Tone.stroke,
      };
      canvas.drawRect(
        Rect.fromLTRB(x(i - 1), h + 4, x(i), size.height),
        paint..color = color,
      );
      if (points[i - 1].turn != points[i].turn && points.length < 360) {
        canvas.drawLine(
          Offset(x(i), 0),
          Offset(x(i), h),
          paint..color = Tone.panel,
        );
      }
    }
    void plot(Color color, int Function(ReportPoint) value, double offset) {
      final path = Path()..moveTo(0, y(value(points.first)) + offset);
      for (var i = 1; i < points.length; i++) {
        path.lineTo(x(i), y(value(points[i - 1])) + offset);
        path.lineTo(x(i), y(value(points[i])) + offset);
      }
      final shape = Path.from(path)
        ..lineTo(w, h)
        ..lineTo(0, h)
        ..close();
      canvas.drawPath(shape, Paint()..color = color.withValues(alpha: .08));
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = color,
      );
    }

    plot(a, (p) => p.a.defense, -1);
    plot(b, (p) => p.b.defense, 1);
    final marker = x(step);
    canvas.drawLine(
      Offset(marker, 0),
      Offset(marker, size.height),
      paint
        ..color = Tone.paper
        ..strokeWidth = 1.5,
    );
    final selected = points[step];
    for (final (color, dy) in [
      (a, y(selected.a.defense) - 1),
      (b, y(selected.b.defense) + 1),
    ]) {
      final at = Offset(marker, dy);
      canvas.drawCircle(at, 5, paint..color = Tone.paper);
      canvas.drawCircle(at, 3.5, paint..color = color);
    }
  }

  @override
  bool shouldRepaint(_DefensePlot old) =>
      old.step != step || old.report != report || old.a != a || old.b != b;
}
