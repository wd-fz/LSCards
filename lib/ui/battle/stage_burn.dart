part of 'stage_web.dart';

final class _Dissolve {
  final int uid;
  _Dissolve(_Atlas atlas, this.uid) {
    final tile = atlas.tiles[(Plate.art, uid)]!.image;
    final w = tile.width, h = tile.height;
    pixels = _context(tile).getImageData(0, 0, w, h);
    pattern = DissolvePixels(pixels.data.toDart, w, h);
    image = web.HTMLCanvasElement()
      ..width = w
      ..height = h;
  }

  late final web.ImageData pixels;
  late final DissolvePixels pattern;
  late final web.HTMLCanvasElement image;
  late final canvas = _context(image);

  void paint(web.CanvasRenderingContext2D ctx, _Atlas atlas, double t) {
    pattern.advance(t);
    canvas.putImageData(pixels, 0, 0);
    final r = atlas.tiles[(Plate.art, uid)]!.dst;
    ctx.drawImage(image, r.left, r.top, r.width, r.height);
    ctx.globalAlpha = 1 - t;
    atlas.draw(ctx, (Plate.badges, uid), Offset.zero);
    ctx.globalAlpha = 1;
  }
}
