part of 'stage_web.dart';

/// The real widget remains responsible for semantics, layout and taps to
/// advance a replay. Record its face once, without painting a duplicate
/// behind the moving card. Opacity's normal zero optimisation skips recording.
class _SourceOnly extends SingleChildRenderObjectWidget {
  const _SourceOnly({required super.child});
  @override
  RenderObject createRenderObject(BuildContext context) => _SourceBox();
}

class _SourceBox extends RenderProxyBox {
  @override
  bool get alwaysNeedsCompositing => true;

  @override
  void paint(PaintingContext context, Offset offset) {
    layer = context.pushOpacity(
      offset,
      0,
      super.paint,
      oldLayer: layer as OpacityLayer?,
    );
  }
}

/// Only instantiated for an already public order or a triggered counter.
/// The matrix, pivot and fade envelope come from CardShowcase on both paths.
class _Spotlight {
  final _shade = web.HTMLDivElement();
  final web.HTMLCanvasElement _face;
  final BannerPose Function(double) motion;

  _Spotlight(RenderBox viewport, _Tile tile, this.motion) : _face = tile.image {
    final origin = viewport.localToGlobal(Offset.zero);
    final size = viewport.size;
    final rect = Rect.fromCenter(
      center: size.center(Offset.zero),
      width: tile.dst.width,
      height: tile.dst.height,
    );
    _shade
      ..className = 'lscards-showcase'
      ..setAttribute('aria-hidden', 'true');
    _shade.style
      ..position = 'fixed'
      ..pointerEvents = 'none'
      ..overflow = 'hidden'
      ..zIndex = '2147483645'
      ..left = '${origin.dx}px'
      ..top = '${origin.dy}px'
      ..width = '${size.width}px'
      ..height = '${size.height}px'
      ..backgroundColor = 'rgba(5,15,17,.55)'
      ..opacity = '0';
    _face.style
      ..pointerEvents = 'none'
      ..position = 'absolute'
      ..left = '${rect.left}px'
      ..top = '${rect.top}px'
      ..width = '${rect.width}px'
      ..height = '${rect.height}px'
      ..willChange = 'transform';
    _shade.appendChild(_face);
    web.document.body!.appendChild(_shade);
  }

  double? _lastOpacity;
  void show(double t) {
    final pose = motion(t);
    if (pose.opacity == _lastOpacity) return;
    _lastOpacity = pose.opacity;
    _shade.style.opacity = pose.opacity.toString();
    _face.style.transform =
        'translate(${pose.offset.dx}px,${pose.offset.dy}px) matrix3d(${pose.matrix.storage.join(',')})';
  }

  void remove() {
    _shade.remove();
    _face.remove();
    _face.style.willChange = 'auto';
  }
}
