import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' show Size;

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lscards/state/desk.dart';
import 'package:lscards/state/mod_download.dart';
import 'package:lscards/state/pack_shelf.dart';
import 'package:lscards/state/store.dart';
import 'package:lscards/ui/editor/mod_workshop.dart';

import '../support/workshop_flow.dart';
import 'harness.dart';

Uint8List source(FactionMod mod) => File('mods/${mod.file}').readAsBytesSync();

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(prepareUi);
  const cn = FactionMod.china, jp = FactionMod.japan;

  test('下载单国包，断网重启后仍可切换，重复点击不创建副本或覆盖编辑', () async {
    final shelf = MemoryShelf();
    var repo = PackRepository(shelf);
    await repo.read();
    for (final mod in FactionMod.values) {
      final bytes = source(mod);
      final calls = <Uri>[];
      ModDownload request() => ModDownload(
        mod,
        open: () => MockClient((r) async {
          calls.add(r.url);
          if (r.url == mod.site) return http.Response('offline', 503);
          return http.Response.bytes(bytes, 200);
        }),
      );
      final before = repo.activeSlot;
      final progress = <int>[];
      final entry = (await repo.download(request(), progress.add))!;
      expect(progress.last, bytes.length);
      expect(repo.activeSlot, before);
      expect(await repo.archive(entry.slot), bytes);
      repo = PackRepository(shelf);
      await repo.read();
      expect((await repo.download(request(), progress.add))!.slot, entry.slot);
      expect(calls, [mod.site, mod.repository]);
      final pack = await repo.select(entry.slot, builtIn: base);
      expect(pack!.rules.cards.length, 407 + entry.cards);
      expect(pack.rules.mainFactions.map((f) => f.id), contains(mod.name));
      expect(entry.cards, mod == cn ? 149 : 48);
      expect(
        pack.rules.cards.values.where((c) => c.collectible),
        hasLength(390 + mod.collectible),
      );
    }
    expect(repo.mods, hasLength(2));
    final entry = repo.mods.first;
    final original = await repo.open(entry.slot);
    await repo.update(entry, original);
    expect(repo.entry(entry.slot).downloadSha, isNull);
    final imported = await repo.add(original);
    expect(imported.downloadSha, isNull);
    final next = await repo.download(
      ModDownload(
        jp,
        open: () =>
            MockClient((r) async => http.Response.bytes(source(jp), 200)),
      ),
      (_) {},
    );
    expect(next!.slot, isNot(anyOf(entry.slot, imported.slot)));
    expect(repo.activeSlot, entry.slot);
    expect(repo.mods, hasLength(4));
    await repo.remove(next.slot);
    expect(repo.mods.any((m) => m.downloadSha == jp.sha), isFalse);
  });

  test('拒绝截断、超长、篡改和错误的下载，保持当前牌库', () async {
    final repo = PackRepository(MemoryShelf());
    await repo.read();
    final entry = await repo.add(await repo.decode(source(jp)));
    await repo.select(entry.slot);
    for (final bytes in [
      Uint8List(3),
      Uint8List(cn.size + 1),
      source(cn)..[30] ^= 1,
    ]) {
      final download = ModDownload(
        cn,
        open: () => MockClient((r) async => http.Response.bytes(bytes, 200)),
      );
      await expectLater(repo.download(download, (_) {}), throwsFormatException);
    }
    expect(repo.mods.single.slot, entry.slot);
    expect(repo.activeSlot, entry.slot);
  });

  test('取消下载不访问后备地址，不写入本地文件', () async {
    final repo = PackRepository(MemoryShelf());
    await repo.read();
    final calls = <Uri>[];
    final ready = Completer<http.Response>();
    final request = ModDownload(
      jp,
      open: () => MockClient((r) {
        calls.add(r.url);
        return ready.future;
      }),
    );
    final task = repo.download(request, (_) {});
    await Future<void>.delayed(Duration.zero);
    request.cancel();
    ready.complete(http.Response('cancelled', 503));
    await expectLater(task, throwsA(isA<http.ClientException>()));
    expect(calls, [jp.site]);
    expect(repo.mods, isEmpty);
  });

  for (final size in [const Size(320, 568), const Size(1280, 800)]) {
    testWidgets('下载失败可重试，下载完成后手动启用 $size', (t) async {
      final repo = PackRepository(MemoryShelf());
      final data = await GameResources.load(
        base,
        MemoryStore(),
        repository: repo,
      );
      var online = false;
      final calls = <Uri>[];
      final bytes = source(jp);
      final workshop = ModWorkshop(
        startDownload: (mod) => ModDownload(
          mod,
          open: () => MockClient((r) async {
            calls.add(r.url);
            return online
                ? http.Response.bytes(bytes, 200)
                : http.Response('', 503);
          }),
        ),
      );
      await mount(t, workshop, data: data, viewport: size);
      await press(t, 'mod-downloads');
      expect(calls, isEmpty);
      expect(find.text('下载'), findsNWidgets(2));
      await capture(t, 'catalog-${size.width.toInt()}');
      await press(t, 'download-JP');
      expect(find.text('重试'), findsOneWidget);
      expect(repo.mods, isEmpty);
      online = true;
      await press(t, 'download-JP');
      expect(repo.mods.single.downloadSha, jp.sha);
      expect(repo.activeSlot, isNull);
      expect(find.textContaining('已下载'), findsOneWidget);
      await capture(t, 'downloaded-${size.width.toInt()}');
      await press(t, 'download-JP');
      expect(repo.activeSlot, repo.mods.single.slot);
      await t.pump(const Duration(seconds: 3));
      await t.pumpAndSettle();
      await press(t, 'use-base');
      expect(repo.activeSlot, isNull);
      await t.pump(const Duration(seconds: 3));
      await t.pumpAndSettle();
      await press(t, 'mod-downloads');
      expect(find.textContaining('已下载'), findsOneWidget);
      expect(calls, [jp.site, jp.repository, jp.site]);
      expect(t.takeException(), isNull);
    });
  }
}
