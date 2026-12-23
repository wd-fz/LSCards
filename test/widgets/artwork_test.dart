@TestOn('vm')
library;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lscards/core/core.dart';
import 'package:lscards/pack/kpack.dart';
import 'package:lscards/ui/cards/art.dart';

/// Exercise compiled shaders with the real bundled atlas. The Flutter browser
/// unit-test server does not host application assets. On Web, verify this
/// path against the production build with the workshop and sandbox.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late KPack pack;

  setUpAll(() async {
    final bytes = await rootBundle.load('assets/harbor.kpack');
    pack = KPack.decode(Uint8List.sublistView(bytes));
    await Shaders.load();
  });

  testWidgets('rasterized atlas thumbnails keep distinct colors after paint', (
    t,
  ) async {
    expect(Shaders.poster, isNotNull);
    const key = ValueKey('sample');
    const id = 'tide.scout';
    final data = pack.artwork(id)!;
    await t.pumpWidget(
      const Directionality(textDirection: TextDirection.ltr, child: SizedBox()),
    );
    await t.runAsync(
      () => precacheImage(MemoryImage(data), t.element(find.byType(SizedBox))),
    );
    await t.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: RepaintBoundary(
            key: key,
            child: SizedBox(
              width: 100,
              height: 76,
              child: CardArt(
                bytes: data,
                look: pack.style(id),
                kind: CardKind.infantry,
              ),
            ),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(
      find.byWidgetPredicate(
        (w) => w is CustomPaint && w.painter is MilitarySymbol,
      ),
      findsNothing,
    );
    final colors = await t.runAsync(() async {
      final layer = t.renderObject<RenderRepaintBoundary>(find.byKey(key));
      final surface = await layer.toImage();
      try {
        final pixels = (await surface.toByteData())!;
        return <int>{
          for (int i = 0; i < pixels.lengthInBytes; i += 4) pixels.getUint32(i),
        };
      } finally {
        surface.dispose();
      }
    });
    expect(colors, isNotNull);
    expect(colors!.length, greaterThan(128));
  });
}
