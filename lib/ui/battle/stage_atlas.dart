part of 'stage_web.dart';

web.CanvasRenderingContext2D _context(web.HTMLCanvasElement canvas) =>
    canvas.getContext(
          '2d',
          web.CanvasRenderingContext2DSettings(willReadFrequently: true),
        )!
        as web.CanvasRenderingContext2D;

class _PlateWidget extends SingleChildRenderObjectWidget {
  const _PlateWidget({
    required super.key,
    required super.child,
    required this.signature,
    this.recorded,
  });
  final Object? signature;
  final VoidCallback? recorded;
  @override
  _PlateBox createRenderObject(BuildContext context) => _PlateBox(recorded);
}

/// Flutter tells us when the entire subtree (including nested repaint
/// boundaries, asynchronously loaded images and fonts) needs recompositing.
class _PlateLayer extends OffsetLayer {
  Object revision = Object();
  bool _covered = false;
  // Suppress only the fully obscured compositing work. Flutter still does
  // its layout, input routing and semantics, including for a live drag.
  set covered(bool value) {
    if (_covered == value) return;
    _covered = value;
    markNeedsAddToScene();
  }

  @override
  void addChildrenToScene(ui.SceneBuilder builder) {
    revision = Object();
    if (!_covered) super.addChildrenToScene(builder);
  }

  void record(ui.SceneBuilder builder) => super.addChildrenToScene(builder);
}

class _PlateBox extends RenderRepaintBoundary {
  _PlateBox(this.recorded);
  final VoidCallback? recorded;

  @override
  void paint(PaintingContext context, Offset offset) {
    super.paint(context, offset);
    // Invalidate a changed image even before the new scene is submitted.
    stamp.revision = Object();
    recorded?.call();
  }

  @override
  OffsetLayer updateCompositedLayer({
    required covariant _PlateLayer? oldLayer,
  }) => oldLayer ?? _PlateLayer();
  _PlateLayer get stamp => layer! as _PlateLayer;
}

typedef _Tile = ({web.HTMLCanvasElement image, Object revision, Rect dst});

/// Read only changed tiles, in a single atlas. The full-screen map, layout,
/// hand, UI and action log are never captured. Retain only the current
/// board's visible faces, variants and numbers. Release them on exit.
class _Atlas {
  _Atlas(this.ratio);
  final double ratio;
  final tiles = <Object, _Tile>{};
  bool has(Object id) => tiles.containsKey(id);

  /// Check only already recorded, public pixels. No recording or readback
  /// may be initiated until Flutter has finished rendering a changed tile.
  bool ready(Map<Object, GlobalKey> keys) => _changed(keys).plates.isEmpty;

  ({
    _PlateBox main,
    Map<Object, _PlateBox> plates,
    Map<Object, Object> revisions,
  })
  _changed(Map<Object, GlobalKey> keys) {
    final plates = <Object, _PlateBox>{
      for (final e in keys.entries)
        if (e.value.currentContext?.findRenderObject() case final _PlateBox box
            when box.attached)
          e.key: box,
    };
    plates.remove(Plate.formation);
    final main = plates.remove(Plate.field)!;
    // Moving a card, changing its ancestors or dirtying a sibling can
    // recompose a Flutter layer without changing the face. Use the visual
    // state for stable tiles, and independently track asynchronous art.
    final revisions = <Object, Object>{};
    for (final e in plates.entries) {
      final id = e.key;
      final signature = (keys[id]!.currentWidget! as _PlateWidget).signature;
      final unit = id is (Plate, int) && id.$1 == Plate.resting ? id.$2 : id;
      final art = unit is int
          ? plates[(Plate.art, unit)]?.stamp.revision
          : null;
      revisions[id] = signature == null || id is String
          ? e.value.stamp.revision
          : (signature, e.value.size, art);
    }
    plates.removeWhere(
      (id, _) =>
          id is (Plate, int) &&
          id.$1 == Plate.art &&
          !revisions.containsKey((Plate.badges, id.$2)),
    );
    // The moment an action is accepted, exhausted cards lose their ready
    // border. An inactive face and damage numbers can be recorded at rest.
    // Reuse them only with the same public state, art, typography and size.
    for (final id in plates.keys) {
      if (id is int || id == Plate.label) {
        final spare = id is int
            ? tiles[(Plate.resting, id)]
            : tiles[(
                Plate.damage,
                (keys[id]?.currentWidget as _PlateWidget?)?.signature,
              )];
        if (spare != null && spare.revision == revisions[id]) tiles[id] = spare;
      }
    }
    tiles.removeWhere((id, _) => !plates.containsKey(id));
    plates.removeWhere((id, box) => tiles[id]?.revision == revisions[id]);
    return (main: main, plates: plates, revisions: revisions);
  }

  Future<void> update(Map<Object, GlobalKey> keys) async {
    final (:main, :plates, :revisions) = _changed(keys);
    if (plates.isEmpty) return;
    final limit = (main.size.width * ratio).ceil();
    final regions =
        <Object, ({Rect src, Rect dst, Object revision, double margin})>{};
    var x = 0, y = 0, height = 0, width = 0;
    for (final e in plates.entries) {
      final id = e.key, box = e.value;
      final margin = switch (id) {
        Plate.banner => 44.0,
        (Plate.art || Plate.badges, _) => 0.0,
        _ => 7.0,
      };
      final w = ((box.size.width + 2 * margin) * ratio).ceil();
      final h = ((box.size.height + 2 * margin) * ratio).ceil();
      if (w <= 0 || h <= 0) throw StateError('Empty tile');
      if (x + w > limit) {
        x = 0;
        y = height;
      }
      final src = Rect.fromLTWH(
        x.toDouble(),
        y.toDouble(),
        w.toDouble(),
        h.toDouble(),
      );
      Offset relative(Object to) {
        final base = keys[to]!.currentContext!.findRenderObject()! as RenderBox;
        return box.localToGlobal(Offset.zero) - base.localToGlobal(Offset.zero);
      }

      final delta = id is (Plate, int) && id.$1 == Plate.art
          ? relative((Plate.badges, id.$2))
          : id is String
          ? relative(Plate.field)
          : Offset.zero;
      final offset = delta - Offset(margin, margin);
      regions[id] = (
        src: src,
        dst: offset & Size(w / ratio, h / ratio),
        revision: revisions[id]!,
        margin: margin,
      );
      x += w;
      width = math.max(x, width);
      height = math.max(height, y + h);
    }
    if (width * height > 5000000 || width > 4096 || height > 4096) {
      throw StateError('Texture capacity');
    }
    final builder = ui.SceneBuilder();
    for (final e in regions.entries) {
      final src = e.value.src;
      final margin = e.value.margin * ratio;
      final matrix = Matrix4.identity()
        ..translateByDouble(src.left + margin, src.top + margin, 0, 1)
        ..scaleByDouble(ratio, ratio, 1, 1);
      builder
        ..pushClipRect(src, clipBehavior: Clip.hardEdge)
        ..pushTransform(matrix.storage);
      plates[e.key]!.stamp.record(builder);
      builder
        ..pop()
        ..pop();
    }
    final scene = builder.build();
    try {
      final snapshot = scene.toImageSync(width, height);
      try {
        final bytes = (await snapshot.toByteData(
          format: ui.ImageByteFormat.rawStraightRgba,
        ))!;
        final pixels = web.ImageData(
          Uint8ClampedList.view(
            bytes.buffer,
            bytes.offsetInBytes,
            bytes.lengthInBytes,
          ).toJS,
          width,
          height.toJS,
        );
        for (final e in regions.entries) {
          final src = e.value.src;
          final tile = web.HTMLCanvasElement()
            ..width = src.width.toInt()
            ..height = src.height.toInt();
          _context(tile)
              .putImageData(pixels, -src.left.toInt(), -src.top.toInt());
          tiles[e.key] = (
            image: tile,
            revision: e.value.revision,
            dst: e.value.dst,
          );
        }
      } finally {
        snapshot.dispose();
      }
    } finally {
      scene.dispose();
    }
  }

  void draw(web.CanvasRenderingContext2D ctx, Object id, Offset point) {
    final (:image, :dst, revision: _) = tiles[id]!;
    ctx.drawImage(
      image,
      point.dx + dst.left,
      point.dy + dst.top,
      dst.width,
      dst.height,
    );
  }
}
