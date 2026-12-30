import 'dart:js_interop';

import 'selection.dart';

@JS('LSCardsAim')
external _Guide? get _guide;

extension type _Guide(JSObject _) implements JSObject {
  external void draw(
    double x,
    double y,
    double u,
    double v,
    double clearance,
    String holes,
  );
  external void clear();
  external JSFunction? get caption;
}

void browserLabel(String text) {
  final guide = _guide;
  guide?.caption?.callAsFunction(guide, text.toJS);
}

/// Old cached pages and embedded Flutter builds may not have the SVG layer.
/// In that case the regular Flutter draggable and painter remain available.
void Function(Sight?)? get browserAim {
  final guide = _guide;
  if (guide == null) return null;
  Object? lastStamps;
  String holes = '';
  return (sight) {
    if (sight == null) {
      lastStamps = null;
      guide.clear();
    } else {
      if (!identical(lastStamps, sight.stamps)) {
        lastStamps = sight.stamps;
        holes = sight.stamps
            .map((r) => 'M${r.left} ${r.top}H${r.right}V${r.bottom}H${r.left}Z')
            .join();
      }
      guide.draw(
        sight.from.dx,
        sight.from.dy,
        sight.to.dx,
        sight.to.dy,
        sight.clearance,
        holes,
      );
    }
  };
}
