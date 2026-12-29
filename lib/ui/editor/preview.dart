import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import '../../pack/card_draft.dart';
import '../../pack/image_limits.dart';
import '../../pack/kpack.dart';
import '../cards/artwork_image.dart';
import '../cards/battle_card.dart';
import '../style.dart';
import '../words.dart';

Future<void> validateArtwork(Uint8List bytes) async {
  final frame = await _thumbnail(bytes, 128);
  frame.dispose();
}

/// Store just the first frame and cap both dimensions before embedding it.
Future<Uint8List> encodeFactionIcon(Uint8List bytes) async {
  final frame = await _thumbnail(bytes, 256);
  try {
    final data = await frame.toByteData(format: ui.ImageByteFormat.png);
    if (data == null) throw const FormatException('Image encoding');
    return Uint8List.sublistView(data);
  } finally {
    frame.dispose();
  }
}

Future<ui.Image> _thumbnail(Uint8List bytes, int limit) async {
  if (!allowsArtwork(bytes)) {
    throw const FormatException('Image size');
  }
  // ImageDescriptor.width/height are unsupported on the web. This API
  // reports the intrinsic size on both engines and owns the input buffer.
  final codec = await ui.instantiateImageCodecWithSize(
    await artworkBuffer(bytes),
    getTargetSize: (w, h) {
      if (w * h > 16 * 1024 * 1024 || w > 8192 || h > 8192) {
        throw const FormatException('Image dimensions');
      }
      final scale = math.min(1.0, limit / math.max(w, h));
      return ui.TargetImageSize(
        width: math.max(1, (w * scale).round()),
        height: math.max(1, (h * scale).round()),
      );
    },
  );
  try {
    return (await codec.getNextFrame()).image;
  } finally {
    codec.dispose();
  }
}

/// All gestures change the normalized camera, never the underlying bytes.
class CardPreview extends StatefulWidget {
  const CardPreview({
    super.key,
    required this.draft,
    required this.pack,
    required this.description,
    required this.onCamera,
    required this.maxWidth,
  });
  final KPack pack;
  final CardDraft draft;
  final String description;
  final ValueChanged<Appearance> onCamera;
  final double maxWidth;
  @override
  State<CardPreview> createState() => _CardPreviewState();
}

class _CardPreviewState extends State<CardPreview> {
  late Appearance _start;
  late Offset _origin;
  bool _panning = false;
  void _wheel(PointerSignalEvent e) {
    if (e is! PointerScrollEvent || e.scrollDelta.dy == 0) return;
    GestureBinding.instance.pointerSignalResolver.register(e, (_) {
      final look = widget.draft.look;
      final zoom = look.zoom * math.exp(-e.scrollDelta.dy * .002);
      widget.onCamera(look.copyWith(zoom: zoom.clamp(1.0, 4.0)));
    });
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.draft;
    final book = d.definitions == null
        ? widget.pack.rules
        : d.book(widget.pack);
    final hasArt =
        d.image != null ||
        widget.pack.files.containsKey('assets/art/${d.look.art}');
    final face = AspectRatio(
      aspectRatio: BattleCardWidget.ratio,
      child: BattleCardWidget(
        pack: widget.pack,
        card: d.card,
        title: d.title,
        text: book.printed(d.card, widget.description),
        library: book.keywords,
        look: d.look,
        image: d.image,
        tilt: !_panning,
      ),
    );
    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: widget.maxWidth),
        child: Listener(
          key: const ValueKey('live-preview'),
          onPointerSignal: hasArt ? _wheel : null,
          child: MouseRegion(
            cursor: hasArt
                ? (_panning
                      ? SystemMouseCursors.grabbing
                      : SystemMouseCursors.grab)
                : SystemMouseCursors.basic,
            child: GestureDetector(
              onDoubleTap: hasArt
                  ? () => widget.onCamera(d.look.copyWith(x: 0, y: 0, zoom: 1))
                  : null,
              onScaleStart: !hasArt
                  ? null
                  : (s) {
                      _start = d.look;
                      _origin = s.focalPoint;
                      setState(() => _panning = true);
                    },
              onScaleUpdate: !hasArt
                  ? null
                  : (s) {
                      final delta = (s.focalPoint - _origin) / widget.maxWidth;
                      widget.onCamera(
                        _start.copyWith(
                          x: (_start.x - delta.dx * 2).clamp(-1.0, 1.0),
                          y: (_start.y - delta.dy * 2.7).clamp(-1.0, 1.0),
                          zoom: (_start.zoom * s.scale).clamp(1.0, 4.0),
                        ),
                      );
                    },
              onScaleEnd: !hasArt
                  ? null
                  : (_) => setState(() => _panning = false),
              child: face,
            ),
          ),
        ),
      ),
    );
  }
}

class Diagnostics extends StatelessWidget {
  const Diagnostics({
    super.key,
    required this.data,
    required this.current,
    this.onJump,
  });
  final List<Diagnostic> data;
  final ValueChanged<Diagnostic>? onJump;
  final String current;
  @override
  Widget build(BuildContext context) {
    final errors = data.where((d) => d.isError).length;
    final color = errors > 0
        ? Tone.red
        : data.isNotEmpty
        ? Tone.gold
        : Tone.mint;
    return Container(
      decoration: BoxDecoration(
        color: Tone.deep.withValues(alpha: .82),
        border: Border.all(color: Tone.stroke),
        borderRadius: corners,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                data.isEmpty
                    ? Icons.verified_outlined
                    : Icons.warning_amber_rounded,
                color: color,
                size: 18,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  context.tr('editor.status'),
                  style: heading(13, spacing: .2),
                ),
              ),
              Text(
                context.tr(
                  errors > 0
                      ? 'editor.errors'
                      : data.isNotEmpty
                      ? 'editor.warnings'
                      : 'editor.noErrors',
                  errors > 0 ? errors : data.length,
                ),
                key: const ValueKey('lint-count'),
                style: TextStyle(color: color, fontSize: 13),
              ),
            ],
          ),
          if (data.isNotEmpty) ...[
            const SizedBox(height: 7),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 185),
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final d in data)
                      InkWell(
                        onTap: onJump == null ? null : () => onJump!(d),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: Text(
                            [
                              if (d.id != current) d.id,
                              if (d.path.isNotEmpty) '#${d.path}',
                              context.tr('lint.${d.code}'),
                            ].join('  '),
                            key: ValueKey('lint-${d.code}'),
                            style: TextStyle(
                              color: d.isError ? Tone.red : Tone.gold,
                              fontSize: 12.5,
                              height: 1.5,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
