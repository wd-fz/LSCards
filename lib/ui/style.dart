import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show kIsWeb;

import 'package:material_ui/material_ui.dart';

import 'words.dart';

const appVersion = '1.10.0';

enum ScreenSize {
  short,
  narrow,
  medium,
  wide;

  static ScreenSize of(Size size) => size.height < 480
      ? short
      : size.width < 600
      ? narrow
      : size.width >= 1024 && size.height >= 600
      ? wide
      : medium;
}

abstract final class Tone {
  static const outline = Color(0xff75918a);
  static const deep = Color(0xff0d1b1d);
  static const ground = Color(0xff132527);
  static const panel = Color(0xff1c3132);
  static const high = Color(0xff2b4241);
  static const stroke = Color(0xff415450);
  static const paper = Color(0xfff1e8d2);
  static const secondary = Color(0xffb1c3b9);
  static const dim = Color(0xff9db2aa);
  static const gold = Color(0xffedb664);
  static const brass = Color(0xffc79850);
  static const orange = Color(0xffed7440);
  static const red = Color(0xfff28b70);
  static const mint = Color(0xff79dfbd);
  static const cyan = Color(0xff75ccdf);
}

const corners = BorderRadius.all(Radius.circular(5));
const thin = BorderSide(color: Tone.stroke);

TextStyle figures(
  double size, {
  Color color = Tone.paper,
  double spacing = .6,
}) => TextStyle(
  fontFamily: 'Barlow',
  fontFamilyFallback: const ['HarborSans'],
  fontWeight: FontWeight.w700,
  fontSize: size,
  color: color,
  letterSpacing: spacing,
  height: 1.1,
);

TextStyle heading(
  double size, {
  Color color = Tone.paper,
  double spacing = 1,
}) => TextStyle(
  fontFamily: 'HarborSans',
  fontSize: size,
  color: color,
  fontWeight: FontWeight.w800,
  letterSpacing: spacing,
  height: 1.22,
);

ThemeData fieldTheme() {
  const scheme = ColorScheme.dark(
    primary: Tone.gold,
    onPrimary: Tone.deep,
    secondary: Tone.mint,
    onSecondary: Tone.deep,
    surface: Tone.panel,
    onSurface: Tone.paper,
    onSurfaceVariant: Tone.secondary,
    outline: Tone.outline,
    error: Tone.red,
  );
  const shape = RoundedRectangleBorder(
    borderRadius: BorderRadius.all(Radius.circular(8)),
  );
  const edge = BorderSide(color: Tone.outline);
  return ThemeData(
    brightness: Brightness.dark,
    fontFamily: 'HarborSans',
    colorScheme: scheme,
    scaffoldBackgroundColor: Tone.deep,
    dividerColor: Tone.stroke,
    iconTheme: const IconThemeData(color: Tone.paper, size: 21),
    splashFactory: InkRipple.splashFactory,
    dialogTheme: const DialogThemeData(
      backgroundColor: Tone.panel,
      shape: shape,
    ),
    tooltipTheme: const TooltipThemeData(
      waitDuration: Duration(milliseconds: 380),
    ),
    snackBarTheme: const SnackBarThemeData(
      backgroundColor: Tone.paper,
      contentTextStyle: TextStyle(color: Tone.deep, fontFamily: 'HarborSans'),
      behavior: SnackBarBehavior.floating,
    ),
    inputDecorationTheme: const InputDecorationTheme(
      filled: true,
      fillColor: Tone.ground,
      isDense: true,
      contentPadding: EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      border: OutlineInputBorder(borderSide: edge, borderRadius: corners),
      enabledBorder: OutlineInputBorder(
        borderSide: edge,
        borderRadius: corners,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: corners,
        borderSide: BorderSide(color: Tone.gold),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        shape: shape,
        padding: const EdgeInsets.symmetric(horizontal: 18),
        textStyle: heading(15),
        minimumSize: const Size(64, 48),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        shape: shape,
        foregroundColor: Tone.paper,
        side: edge,
        textStyle: heading(14),
        minimumSize: const Size(56, 44),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(shape: shape),
    ),
    chipTheme: const ChipThemeData(
      showCheckmark: false,
      backgroundColor: Tone.ground,
      selectedColor: Tone.high,
      side: edge,
      shape: shape,
    ),
  );
}

void notice(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..clearSnackBars()
    ..showSnackBar(
      SnackBar(
        content: Text(message),
        duration: const Duration(milliseconds: 2500),
      ),
    );
}

Future<bool> ask(
  BuildContext context,
  String title,
  String body, {
  String? confirm,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: Text(c.tr('cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: Text(confirm ?? c.tr('ok')),
          ),
        ],
      ),
    ) ??
    false;

Future<T?> push<T>(BuildContext context, Widget screen) =>
    Navigator.of(context).push<T>(MaterialPageRoute(builder: (_) => screen));

class FieldPage extends StatelessWidget {
  const FieldPage({
    super.key,
    required this.title,
    required this.body,
    this.actions = const [],
    this.onBack,
    this.subtitle,
  });
  final String title;
  final String? subtitle;
  final List<Widget> actions;
  final Widget body;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).height < 530;
    return Scaffold(
      body: MapSurface(
        child: SafeArea(
          child: Column(
            children: [
              Container(
                height: compact ? 48 : 68,
                decoration: const BoxDecoration(
                  color: Color(0xeb0d1b1d),
                  border: Border(bottom: thin),
                ),
                padding: EdgeInsets.symmetric(horizontal: compact ? 6 : 12),
                child: Row(
                  children: [
                    IconButton(
                      tooltip: context.tr('back'),
                      onPressed: onBack ?? () => Navigator.maybePop(context),
                      icon: const Icon(Icons.arrow_back_rounded),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Row(
                        children: [
                          Flexible(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                title,
                                style: heading(compact ? 17 : 21),
                                maxLines: 1,
                              ),
                            ),
                          ),
                          if (subtitle != null &&
                              !RegExp(r"^[A-Z /&]+$").hasMatch(subtitle!) &&
                              MediaQuery.sizeOf(context).width > 720)
                            Padding(
                              padding: const EdgeInsets.only(left: 14),
                              child: Text(
                                subtitle!,
                                style: figures(15, color: Tone.dim, spacing: 2),
                              ),
                            ),
                        ],
                      ),
                    ),
                    ...actions,
                  ],
                ),
              ),
              Expanded(child: body),
            ],
          ),
        ),
      ),
    );
  }
}

class MapSurface extends StatelessWidget {
  const MapSurface({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      const RepaintBoundary(
        child: kIsWeb ? _TerrainBitmap() : CustomPaint(painter: _Topography()),
      ),
      child,
    ],
  );
}

/// On the web a retained display list can still replay thousands of line
/// segments for every pointer movement. Rasterize only when the size changes.
class _TerrainBitmap extends StatefulWidget {
  const _TerrainBitmap();
  @override
  State<_TerrainBitmap> createState() => _TerrainBitmapState();
}

class _TerrainBitmapState extends State<_TerrainBitmap> {
  Size? _size;
  ui.Image? _bitmap;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (_, bounds) {
      final size = bounds.biggest;
      if (!size.isFinite || size.isEmpty) return const SizedBox.shrink();
      if (size != _size) {
        _size = size;
        final scale = math.min(1.0, 1920 / size.longestSide);
        final rec = ui.PictureRecorder();
        final canvas = Canvas(rec)..scale(scale);
        const _Topography().paint(canvas, size);
        final picture = rec.endRecording();
        _bitmap?.dispose();
        _bitmap = picture.toImageSync(
          (size.width * scale).ceil(),
          (size.height * scale).ceil(),
        );
        picture.dispose();
      }
      return RawImage(
        image: _bitmap,
        fit: BoxFit.fill,
        filterQuality: FilterQuality.low,
      );
    },
  );

  @override
  void dispose() {
    _bitmap?.dispose();
    super.dispose();
  }
}

class _Topography extends CustomPainter {
  const _Topography();
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const RadialGradient(
          colors: [Color(0xff2b4240), Tone.ground, Tone.deep],
          radius: .9,
          center: Alignment(.25, -.3),
        ).createShader(rect),
    );
    final ink = Paint()
      ..color = const Color(0x149fb8a0)
      ..style = PaintingStyle.stroke
      ..strokeWidth = .8;
    for (double x = 0; x < size.width; x += 58) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), ink);
    }
    for (double y = 0; y < size.height; y += 58) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), ink);
    }
    canvas.save();
    canvas.clipRect(rect);
    ink.color = const Color(0x0fc5d4a9);
    for (final center in [
      Offset(0, size.height * .75),
      Offset(size.width * .94, size.height * .04),
      Offset(size.width * .57, size.height * 1.28),
    ]) {
      for (var n = 1; n < 36; n++) {
        final path = Path();
        for (var i = 0; i <= 168; i++) {
          final angle = i * 2 * math.pi / 168;
          final r =
              n *
              14 *
              (1 +
                  .18 * math.cos(3 * angle) +
                  .05 * math.sin(7 * angle + n * .09) +
                  .029 * math.sin(13 * angle + n * .12));
          final x = center.dx + math.cos(angle) * r * 1.16;
          final y = center.dy + math.sin(angle) * r * .8;
          if (i == 0) {
            path.moveTo(x, y);
          } else {
            path.lineTo(x, y);
          }
        }
        canvas.drawPath(path..close(), ink);
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Topography oldDelegate) => false;
}

class CommandMark extends StatelessWidget {
  const CommandMark({super.key, this.size = 38, this.color = Tone.gold});
  final double size;
  final Color color;
  @override
  Widget build(BuildContext context) => SizedBox(
    width: size,
    height: size,
    child: CustomPaint(painter: _MarkPainter(color)),
  );
}

class _MarkPainter extends CustomPainter {
  const _MarkPainter(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 48);
    final fill = Paint()..color = color;
    canvas.drawPath(
      Path()
        ..moveTo(24, 2)
        ..lineTo(29, 14)
        ..lineTo(24, 11)
        ..lineTo(19, 14)
        ..close(),
      fill,
    );
    for (final side in [-1, 1]) {
      canvas.save();
      canvas.translate(24, 0);
      canvas.scale(side.toDouble(), 1);
      canvas.drawPath(
        Path()
          ..moveTo(0, 16)
          ..lineTo(23, 7)
          ..lineTo(18, 18)
          ..lineTo(0, 25)
          ..close(),
        fill,
      );
      canvas.drawPath(
        Path()
          ..moveTo(0, 29)
          ..lineTo(15, 23)
          ..lineTo(10, 34)
          ..lineTo(0, 42)
          ..close(),
        fill,
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_MarkPainter oldDelegate) => oldDelegate.color != color;
}
