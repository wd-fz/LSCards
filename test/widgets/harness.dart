import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lscards/main.dart';
import 'package:lscards/pack/kpack.dart';
import 'package:lscards/state/desk.dart';
import 'package:lscards/state/store.dart';
import 'package:lscards/state/workshop_files.dart';
import 'package:lscards/ui/cards/art.dart';
import 'package:lscards/ui/style.dart';
import 'package:lscards/ui/words.dart';
import 'package:material_ui/material_ui.dart';

import '../../tool/bundled_pack.dart';

late KPack base;
late GameResources resources;

Future<void> prepareUi({bool expanded = false}) async {
  base = expanded
      ? expandedCatalog()
      : KPack.decode(File('assets/harbor.kpack').readAsBytesSync());
  final store = MemoryStore();
  await store.put('sound', 'off');
  await store.put('fast', 'on');
  resources = await GameResources.load(base, store);
  await Shaders.load();
  for (final entry in {
    'NotoMono': 'NotoMono-Regular.ttf',
    'HarborSans': 'HarborSans.otf',
    'HarborTitle': 'HarborTitle.otf',
    'HarborKeywords': 'HarborKeywords.otf',
    'Barlow': 'BarlowCondensed-Bold.ttf',
    'MaterialIcons': 'MaterialIcons-Regular.otf',
  }.entries) {
    final loader = FontLoader(entry.key)
      ..addFont(
        rootBundle.load(
          '${entry.key == 'MaterialIcons' ? 'fonts' : 'assets/fonts'}/${entry.value}',
        ),
      );
    await loader.load();
  }
}

const frameKey = ValueKey('review-frame');
Finder by(String id) => find.byKey(ValueKey(id));
void size(WidgetTester t, Size viewport) {
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = viewport;
  addTearDown(() {
    t.view.resetPhysicalSize();
    t.view.resetDevicePixelRatio();
  });
}

Future<void> mount(
  WidgetTester t,
  Widget? screen, {
  GameResources? data,
  WorkshopFiles? files,
  Size viewport = const Size(1280, 800),
}) async {
  size(t, viewport);
  final app = data ?? resources;
  await t.pumpWidget(
    ProviderScope(
      overrides: [
        resourcesProvider.overrideWithValue(app),
        if (files != null) workshopFilesProvider.overrideWithValue(files),
      ],
      child: RepaintBoundary(
        key: frameKey,
        child: screen == null
            ? const LSCards()
            : MaterialApp(
                debugShowCheckedModeBanner: false,
                theme: fieldTheme(),
                home: screen,
                builder: (context, child) => Words(
                  pack: app.initial.pack,
                  base: app.base,
                  child: child!,
                ),
              ),
      ),
    ),
  );
  await t.pumpAndSettle();
  if (const bool.fromEnvironment('CAPTURE')) {
    final context = t.element(find.byType(Scaffold).first);
    await t.runAsync(() async {
      await precacheImage(const AssetImage('assets/field-map.webp'), context);
      for (final e in app.initial.pack.files.entries.where(
        (e) => e.key.startsWith('assets/art/'),
      )) {
        if (!context.mounted) return;
        await precacheImage(MemoryImage(e.value), context);
      }
    });
  }
  await t.pumpAndSettle();
}

Future<void> capture(WidgetTester t, String name) async {
  if (!const bool.fromEnvironment('CAPTURE')) return;
  await t.pump();
  await t.runAsync(() async {
    final target = t.renderObject<RenderRepaintBoundary>(find.byKey(frameKey));
    final image = await target.toImage();
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    final file = File('build/review/$name.png');
    file.parent.createSync(recursive: true);
    file.writeAsBytesSync(data!.buffer.asUint8List());
    image.dispose();
  });
}

Future<void> click(WidgetTester t, String key) async {
  await t.tap(by(key));
  await t.pumpAndSettle();
}

Future<TestGesture> beginDrag(
  WidgetTester t,
  String key, {
  ui.PointerDeviceKind kind = ui.PointerDeviceKind.touch,
}) async {
  final gesture = await t.startGesture(t.getCenter(by(key)), kind: kind);
  await gesture.moveBy(const Offset(0, -25));
  await t.pump();
  await t.pump(const Duration(milliseconds: 160));
  return gesture;
}

Future<void> releaseOn(
  WidgetTester t,
  TestGesture gesture,
  String target, {
  bool settle = true,
}) async {
  await gesture.moveTo(t.getCenter(by(target)));
  await t.pump();
  await gesture.up();
  if (settle) await t.pumpAndSettle();
}

Future<void> dragTo(
  WidgetTester t,
  String source,
  String target, {
  ui.PointerDeviceKind kind = ui.PointerDeviceKind.touch,
  bool settle = true,
}) async {
  await releaseOn(
    t,
    await beginDrag(t, source, kind: kind),
    target,
    settle: settle,
  );
}

Future<GameResources> boot(
  WidgetTester t, {
  Size viewport = const Size(1280, 800),
}) async {
  final store = MemoryStore();
  await store.put('sound', 'off');
  await store.put('fast', 'on');
  final data = await GameResources.load(base, store);
  await mount(t, null, viewport: viewport, data: data);
  return data;
}

Future<void> back(WidgetTester t) async {
  await t.binding.handlePopRoute();
  await t.pumpAndSettle();
}

Future<void> tapText(WidgetTester t, String label) async {
  await t.tap(find.text(label).last);
  await t.pumpAndSettle();
}
