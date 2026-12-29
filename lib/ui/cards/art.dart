import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../../core/core.dart';
import '../../pack/image_limits.dart';
import '../../pack/kpack.dart';
import '../style.dart';
import 'artwork_image.dart';

const illustrationRatio = 4 / 3;

Future<Uint8List> encodePng(ui.Image image) async {
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  if (data == null) throw const FormatException('PNG encoding failed');
  return Uint8List.sublistView(data);
}

/// Paint at a fixed output resolution, independent of the preview's size,
/// device pixel ratio, and whether the user has scrolled the preview offscreen.
Future<Uint8List> paintPng(CustomPainter painter, Size size) async {
  final recorder = ui.PictureRecorder();
  painter.paint(Canvas(recorder), size);
  final picture = recorder.endRecording();
  try {
    final image = await picture.toImage(
      size.width.round(),
      size.height.round(),
    );
    try {
      return await encodePng(image);
    } finally {
      image.dispose();
    }
  } finally {
    picture.dispose();
  }
}

/// Only the selected atlas cell and camera, without badges or card effects.
Future<Uint8List> illustrationPng(Uint8List bytes, Appearance look) async {
  if (!allowsArtwork(bytes)) throw const FormatException('Image size');
  final codec = await ui.instantiateImageCodecWithSize(
    await artworkBuffer(bytes),
  );
  try {
    final image = (await codec.getNextFrame()).image;
    try {
      return await paintPng(
        _Illustration(image, look.copyWith(ink: 0, vignette: 0), 0, null),
        const Size(1200, 900),
      );
    } finally {
      image.dispose();
    }
  } finally {
    codec.dispose();
  }
}

abstract final class Shaders {
  static ui.FragmentProgram? poster, foil, dissolve;

  static Future<void> load() async {
    Future<ui.FragmentProgram?> read(String name) async {
      try {
        return await ui.FragmentProgram.fromAsset('shaders/$name.frag');
      } on Exception {
        return null;
      }
    }

    final programs = await Future.wait(
      ['poster', 'foil', 'dissolve'].map(read),
    );
    poster = programs[0];
    foil = programs[1];
    dissolve = programs[2];
  }
}

/// The source window is clipped to its own atlas cell. Keeping this computation
/// shared with the workshop prevents panning into a neighboring illustration.
Rect artWindow(Size image, Size output, Appearance look) {
  final w = image.width / look.columns, h = image.height / look.rows;
  final cell = Rect.fromLTWH(
    (look.index % look.columns) * w,
    (look.index ~/ look.columns) * h,
    w,
    h,
  );
  final safe = (look.columns > 1 || look.rows > 1) && w > 12 && h > 12
      ? cell.deflate(3)
      : cell;
  final source =
      applyBoxFit(BoxFit.cover, safe.size, output).source / look.zoom;
  return Alignment(look.x, look.y).inscribe(source, safe);
}

class CardArt extends StatefulWidget {
  const CardArt({
    super.key,
    required this.bytes,
    required this.look,
    required this.kind,
    this.tint = Tone.cyan,
    this.burn = 0,
    this.printed = false,
  });
  final Uint8List? bytes;
  final Appearance look;
  final CardKind kind;
  final Color tint;
  final double burn;
  final bool printed;

  @override
  State<CardArt> createState() => _CardArtState();
}

class _CardArtState extends State<CardArt> {
  ImageStream? _stream;
  ImageInfo? _image;
  // CanvasKit may rasterize after paint returns. Uniform buffers and image
  // samplers must stay alive for as long as the recorded picture is visible.
  ui.FragmentShader? _poster, _dissolve;

  ui.FragmentShader? get _shader => widget.burn > 0
      ? _dissolve ??= Shaders.dissolve?.fragmentShader()
      : widget.look.ink == 0
      ? null
      : _poster ??= Shaders.poster?.fragmentShader();

  late final _listener = ImageStreamListener(
    (info, sync) {
      if (!mounted) {
        info.dispose();
        return;
      }
      _image?.dispose();
      if (sync) {
        _image = info;
      } else {
        setState(() => _image = info);
      }
    },
    onError: (Object error, StackTrace? stack) {
      if (mounted && _image != null) setState(_clear);
    },
  );

  void _clear() {
    _poster?.dispose();
    _dissolve?.dispose();
    _poster = _dissolve = null;
    _image?.dispose();
    _image = null;
  }

  @override
  void initState() {
    super.initState();
    _resolve();
  }

  void _resolve() {
    _stream?.removeListener(_listener);
    // A mod banner may switch from an illustration to the placeholder.
    // In that case there is no replacement stream to detach on disposal.
    _stream = null;
    _clear();
    final bytes = widget.bytes;
    if (bytes == null || !allowsArtwork(bytes)) return;
    _stream = artworkImage(bytes).resolve(ImageConfiguration.empty)
      ..addListener(_listener);
  }

  @override
  void didUpdateWidget(CardArt oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.bytes != widget.bytes) _resolve();
  }

  @override
  void dispose() {
    _stream?.removeListener(_listener);
    _clear();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final image = _image?.image;
    return RepaintBoundary(
      child: CustomPaint(
        painter: image == null
            ? MilitarySymbol(widget.kind, widget.tint)
            : _Illustration(
                image,
                widget.look,
                widget.burn,
                _shader,
                printed: widget.printed,
              ),
        size: Size.infinite,
      ),
    );
  }
}

class _Illustration extends CustomPainter {
  const _Illustration(
    this.image,
    this.look,
    this.burn,
    this.program, {
    this.printed = false,
  });
  final bool printed;

  // Soften the colours of the illustrated sheets on the warm card stock.
  // Standalone uploads and the original 4:3 export keep their source colours.
  // dart format off
  static const _matte = ColorFilter.matrix([
    .68, .24, .05, 0, 9,
    .10, .78, .05, 0, 8,
    .10, .24, .55, 0, 7,
      0,   0,   0, 1, 0,
  ]);
  // dart format on
  final ui.FragmentShader? program;
  final ui.Image image;
  final Appearance look;
  final double burn;
  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final bounds = Offset.zero & size;
    final input = Size(image.width.toDouble(), image.height.toDouble());
    final rect = artWindow(input, size, look);
    final shader = program;
    final paint = Paint();
    if (printed && (look.columns > 1 || look.rows > 1)) {
      paint.colorFilter = _matte;
    }
    if (shader == null) {
      canvas.drawImageRect(
        image,
        rect,
        bounds,
        paint
          ..filterQuality = FilterQuality.low
          ..color = Colors.white.withValues(alpha: 1 - burn),
      );
      if (look.vignette > 0 && burn == 0) {
        final shade = Colors.black.withValues(alpha: look.vignette);
        canvas.drawRect(
          bounds,
          Paint()
            ..shader = RadialGradient(
              radius: .75,
              colors: [Colors.transparent, shade],
              stops: const [.4, 1],
            ).createShader(bounds),
        );
      }
      return;
    }
    shader
      ..setFloat(0, size.width)
      ..setFloat(1, size.height)
      ..setFloat(2, rect.left / input.width)
      ..setFloat(3, rect.top / input.height)
      ..setFloat(4, rect.width / input.width)
      ..setFloat(5, rect.height / input.height)
      ..setFloat(6, burn > 0 ? burn : look.ink)
      ..setImageSampler(0, image, filterQuality: FilterQuality.low);
    if (burn == 0) shader.setFloat(7, look.vignette);
    canvas.drawRect(bounds, paint..shader = shader);
  }

  @override
  bool shouldRepaint(_Illustration old) =>
      image != old.image ||
      look != old.look ||
      burn != old.burn ||
      printed != old.printed;
}

class FoilSweep extends StatefulWidget {
  const FoilSweep({super.key});

  @override
  State<FoilSweep> createState() => _FoilSweepState();
}

class _FoilSweepState extends State<FoilSweep>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1450),
    );
    if (_shader != null) _controller.forward();
  }

  final _shader = Shaders.foil?.fragmentShader();

  @override
  Widget build(BuildContext context) {
    final shader = _shader;
    if (shader == null) return const SizedBox.shrink();
    return RepaintBoundary(
      child: CustomPaint(painter: _FoilPainter(_controller, shader)),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    _shader?.dispose();
    super.dispose();
  }
}

class _FoilPainter extends CustomPainter {
  _FoilPainter(this.progress, this.shader) : super(repaint: progress);
  final Animation<double> progress;
  final ui.FragmentShader shader;

  @override
  void paint(Canvas canvas, Size size) {
    if (progress.value <= 0 || progress.value >= 1 || size.isEmpty) return;
    shader
      ..setFloat(0, size.width)
      ..setFloat(1, size.height)
      ..setFloat(2, progress.value);
    canvas.drawRect(Offset.zero & size, Paint()..shader = shader);
  }

  @override
  bool shouldRepaint(_FoilPainter old) =>
      old.progress != progress || old.shader != shader;
}

class MilitarySymbol extends CustomPainter {
  const MilitarySymbol(this.kind, this.tint);
  final CardKind kind;
  final Color tint;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(rect, Paint()..color = Color.lerp(Tone.deep, tint, .2)!);
    canvas.save();
    canvas.clipRect(rect);
    final line = Paint()
      ..strokeWidth = 1
      ..color = tint.withValues(alpha: .11);
    for (var i = -size.height; i < size.width; i += 9) {
      canvas.drawLine(Offset(i, 0), Offset(i + size.height, size.height), line);
    }
    final frame = Alignment.center.inscribe(
      applyBoxFit(BoxFit.contain, const Size(120, 80), size * .54).destination,
      rect,
    );
    final p = Paint()
      ..color = tint
      ..style = PaintingStyle.stroke
      ..strokeWidth = frame.width * .05;
    canvas.drawRect(frame, p);
    switch (kind) {
      case CardKind.infantry:
        canvas.drawLine(frame.topLeft, frame.bottomRight, p);
        canvas.drawLine(frame.topRight, frame.bottomLeft, p);
      case CardKind.tank:
        canvas.drawOval(frame.deflate(frame.height * .21), p);
      case CardKind.artillery:
        canvas.drawCircle(
          frame.center,
          frame.height * .17,
          p..style = PaintingStyle.fill,
        );
      case CardKind.fighter || CardKind.bomber:
        canvas.drawPath(
          Path()
            ..moveTo(frame.left, frame.center.dy)
            ..lineTo(frame.center.dx, frame.top)
            ..lineTo(frame.right, frame.center.dy),
          p,
        );
        if (kind == CardKind.bomber) {
          canvas.drawCircle(
            frame.center,
            frame.height * .11,
            p..style = PaintingStyle.fill,
          );
        }
      case CardKind.headquarters:
        canvas.drawLine(frame.centerLeft, frame.centerRight, p);
        canvas.drawLine(
          frame.topLeft,
          frame.bottomLeft + Offset(0, frame.height * .35),
          p,
        );
      case CardKind.order:
        canvas.drawLine(frame.bottomLeft, frame.topRight, p);
      case CardKind.counter:
        canvas.drawLine(frame.topCenter, frame.bottomCenter, p);
        canvas.drawCircle(frame.center, frame.height * .22, p);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(MilitarySymbol old) =>
      old.kind != kind || old.tint != tint;
}
