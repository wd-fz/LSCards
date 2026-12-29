import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lscards/pack/kpack.dart';
import 'package:lscards/pack/official_catalog.dart';
import 'package:lscards/state/official_store.dart';
import 'package:lscards/state/pack_shelf.dart';
import 'package:lscards/state/store.dart';

import '../support/official_fixtures.dart';
import 'harness.dart';

http.StreamedResponse response([Uint8List? bytes]) => bytes == null
    ? http.StreamedResponse(const Stream.empty(), 503)
    : http.StreamedResponse(Stream.value(bytes), 200);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late OfficialVersion version;
  late Uint8List bytes;
  setUpAll(() async {
    await prepareUi();
    final current = await OfficialCatalog.verify(combinedCatalogBytes());
    version = release(current, 'deepshawn', '1.0.0');
    bytes = releaseBytes('deepshawn', '1.0.0');
  });

  test('旧单国包已下载的本地副本继续可用，重新编辑不会覆盖原有文件', () async {
    final shelf = MemoryShelf();
    final old = await OfficialCatalog.verify(catalogBytes());
    final entries = <ModEntry>[];
    for (final slug in ['china', 'japan']) {
      final previous = release(old, slug, '1.0.0');
      final data = releaseBytes(slug, '1.0.0');
      final entry = ModEntry.of(
        (slug == 'china' ? 'a' : 'b') * 24,
        (slug == 'china' ? 'c' : 'd') * 24,
        KPack.decode(data),
        downloadSha: previous.file.sha256,
      );
      await shelf.write(data, entry.blob);
      entries.add(entry);
    }
    await shelf.write(
      jsonBytes({
        'version': 1,
        'mods': entries.map((e) => e.toJson()).toList(),
        'active': entries.first.slot,
      }),
      catalogKey,
    );
    final repo = PackRepository(shelf);
    await repo.read(builtIn: base);
    expect(repo.installed, isEmpty);
    expect(repo.activeSlot, entries.first.slot);
    for (final entry in repo.mods) {
      final pack = await repo.select(entry.slot, builtIn: base);
      final cn = entry.slot == entries.first.slot;
      expect(pack!.rules.cards.length, 407 + entry.cards);
      expect(
        pack.rules.mainFactions.map((f) => f.id),
        contains(cn ? 'china' : 'japan'),
      );
      expect(entry.cards, cn ? 149 : 48);
      expect(
        pack.rules.cards.values.where((c) => c.collectible),
        hasLength(390 + (cn ? 130 : 47)),
      );
      expect(
        await repo.archive(entry.slot),
        releaseBytes(cn ? 'china' : 'japan', '1.0.0'),
      );
    }
    final entry = repo.mods.last;
    final original = await repo.open(entry.slot);
    await repo.update(entry, original);
    expect(repo.entry(entry.slot).downloadSha, isNull);
    final imported = await repo.add(original);
    expect(imported.downloadSha, isNull);
    expect(imported.slot, isNot(entry.slot));
    expect(repo.activeSlot, entry.slot);
    expect(repo.mods, hasLength(3));
    final rebooted = PackRepository(shelf);
    await rebooted.read(builtIn: base);
    expect(rebooted.activeSlot, entry.slot);
    expect(rebooted.mods.first.slot, imported.slot);
  });

  test('合包仅使用官方域名和备用域名，显示进度，手动启用，拒绝重复写入', () async {
    final shelf = MemoryShelf();
    final repo = PackRepository(shelf);
    await repo.read();
    final calls = <Uri>[];
    final source = OfficialStore(
      MemoryStore(),
      createClient: () => MockClient.streaming((req, _) async {
        calls.add(req.url);
        return response(calls.length == 1 ? null : bytes);
      }),
    );
    final progress = <double>[];
    final data = await source.download(version, progress: progress.add);
    expect(progress.last, 1.0);
    expect(calls.map((u) => u.host), [
      'cards-mods.wd-fz.org',
      'lscards-mods.pages.dev',
    ]);
    expect(
      calls.every((u) => u.path == '/packs/deepshawn/1.0.0/deepshawn.kpack'),
      isTrue,
    );
    final item = await repo.install(data, base);
    expect(repo.activeSlot, isNull);
    final full = await repo.selectOfficial(item, base);
    expect(full.rules.cards, hasLength(604));
    await expectLater(repo.install(data, base), throwsA(ModIssue.stale));
    expect(repo.installed, hasLength(1));
    final rebooted = PackRepository(shelf);
    await rebooted.read(builtIn: base);
    expect(rebooted.activeSlot, item.slot);
    expect(await rebooted.archive(item.slot), bytes);
  });

  test('截断、超长和篡改的合包不重试且不影响当前牌库', () async {
    final repo = PackRepository(MemoryShelf());
    await repo.read();
    final entry = await repo.add(KPack.decode(releaseBytes('japan', '1.0.0')));
    await repo.select(entry.slot);
    for (final (input, issue) in [
      (Uint8List(3), OfficialIssue.length),
      (Uint8List(bytes.length + 1), OfficialIssue.length),
      (Uint8List.fromList(bytes)..[30] ^= 1, OfficialIssue.checksum),
    ]) {
      var calls = 0;
      final source = OfficialStore(
        MemoryStore(),
        createClient: () => MockClient.streaming((_, _) async {
          calls++;
          return response(input);
        }),
      );
      await expectLater(
        source.download(version).then((data) => repo.install(data, base)),
        throwsA(issue),
      );
      expect(calls, 1);
    }
    expect(repo.mods.single.slot, entry.slot);
    expect(repo.activeSlot, entry.slot);
    expect(repo.installed, isEmpty);
  });

  test('取消合包下载不访问后备地址，不写入本地文件', () async {
    final repo = PackRepository(MemoryShelf());
    await repo.read();
    final calls = <Uri>[];
    final started = Completer<void>();
    final source = OfficialStore(
      MemoryStore(),
      createClient: () => MockClient.streaming((req, _) async {
        calls.add(req.url);
        started.complete();
        await (req as http.AbortableRequest).abortTrigger;
        throw http.RequestAbortedException(req.url);
      }),
    );
    final token = DownloadCancellation();
    final task = source
        .download(version, cancellation: token)
        .then((data) => repo.install(data, base));
    await started.future;
    token.cancel();
    await expectLater(task, throwsA(OfficialIssue.network));
    expect(calls, [Uri.parse(version.file.url)]);
    expect(repo.mods, isEmpty);
    expect(repo.installed, isEmpty);
  });
}
