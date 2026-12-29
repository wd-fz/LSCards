import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lscards/core/core.dart';
import 'package:lscards/deck/deck.dart';
import 'package:lscards/pack/kpack.dart';
import 'package:lscards/pack/official_catalog.dart';
import 'package:lscards/state/official_store.dart';
import 'package:lscards/state/store.dart';
import 'package:test/test.dart';

import '../support/official_fixtures.dart';

void main() {
  late OfficialCatalog catalog;
  late KPack base;
  setUpAll(() async {
    catalog = await OfficialCatalog.verify(catalogBytes());
    base = KPack.decode(File('assets/harbor.kpack').readAsBytesSync());
  });

  test('current directory replaces the cached five mods and refuses a signed rollback', () async {
    final store = MemoryStore();
    await store.put(OfficialStore.cacheKey, utf8.decode(catalogBytes()));
    final live = fakeShop(store, combined: true);
    expect((await live.cached())!.mods, hasLength(5));
    final current = await live.refresh();
    expect(current.mods.single.info.slug, 'deepshawn');
    expect(
      (await fakeShop(store, offline: true).cached())!.digest,
      current.digest,
    );
    await expectLater(
      fakeShop(store).refresh(),
      throwsA(OfficialIssue.rollback),
    );
    expect((await fakeShop(store).cached())!.digest, current.digest);
  });

  test('trusted directory, pinned hosts and numeric versions', () {
    expect(catalog.revision, 1);
    expect(catalog.mods.map((m) => m.info.slug).toSet(), {
      'china',
      'japan',
      'deepshawn',
      'relay',
      'buoy',
    });
    for (final mod in catalog.mods) {
      expect(mod.versions, hasLength(2));
      expect(mod.recommended, same(mod.versions.first));
      expect(mod.info.screenshots, isNotEmpty);
      expect(mod.info.license, isNotEmpty);
      for (final version in mod.versions) {
        expect(
          version.file.url,
          '$officialOrigin/packs/${mod.info.slug}/${version.version}/${mod.info.slug}.kpack',
        );
        expect(version.reviewed, isTrue);
        expect(version.file.sha256, hasLength(64));
        expect(version.file.size, lessThan(25 * 1024 * 1024));
      }
    }
    expect(release(catalog, 'relay').supports('1.17.2'), isFalse);
    expect(release(catalog, 'relay').supports('1.18.0'), isTrue);
    expect(compareVersions('1.10.0', '1.9.9'), isPositive);
    for (final bad in ['1.01.2', '1.2', '1.0.0-alpha', '-1.1.1']) {
      expect(
        () => compareVersions(bad, '1.0.0'),
        throwsA(OfficialIssue.invalidCatalog),
      );
    }
  });

  test(
    'untrusted metadata, tampered signature and oversized catalogs fail closed',
    () async {
      final doc = asJson(readJson(catalogBytes()));
      for (final changes in [
        {'revision': 0},
        {'revision': 2},
        {'mods': []},
        {'signature': null},
        {'signature': base64Encode(Uint8List(64))},
      ]) {
        await expectLater(
          OfficialCatalog.verify(jsonBytes({...doc, ...changes})),
          throwsA(OfficialIssue.signature),
        );
      }
      await expectLater(
        OfficialCatalog.verify(Uint8List(catalogLimit + 1)),
        throwsA(OfficialIssue.invalidCatalog),
      );
      final fromDisk = OfficialVersion.fromReceipt(
        release(catalog, 'relay').toReceipt(),
      );
      var requests = 0;
      final source = OfficialStore(
        MemoryStore(),
        createClient: () {
          requests++;
          throw StateError('should reject before HTTP');
        },
      );
      await expectLater(
        source.download(fromDisk),
        throwsA(OfficialIssue.signature),
      );
      expect(requests, 0);
      final incompatible = OfficialVersion.fromReceipt({
        ...fromDisk.toReceipt(),
        'engine': 3,
      });
      expect(
        incompatible.requireCompatible,
        throwsA(OfficialIssue.incompatible),
      );
      expect(
        () => OfficialVersion.fromReceipt({
          ...fromDisk.toReceipt(),
          'url': 'https://elsewhere.invalid/test',
        }),
        throwsA(OfficialIssue.invalidCatalog),
      );
      expect(
        () => OfficialVersion.fromReceipt({
          ...fromDisk.toReceipt(),
          'slug': '../other',
        }),
        throwsA(OfficialIssue.invalidCatalog),
      );
    },
  );

  test(
    'signed cache survives network failure and never stores bad data',
    () async {
      final local = MemoryStore();
      final service = fakeShop(local);
      expect(await service.cached(), isNull);
      final results = await Future.wait([service.refresh(), service.refresh()]);
      expect(results.last, same(results.first));
      final saved = await local.get(OfficialStore.cacheKey);
      final offline = fakeShop(local, offline: true);
      expect((await offline.cached())!.digest, catalog.digest);
      await expectLater(offline.refresh(), throwsA(OfficialIssue.network));
      var calls = 0;
      final client = OfficialStore(
        local,
        createClient: () => MockClient((request) async {
          calls++;
          final invalid = {
            ...asJson(readJson(catalogBytes())),
            'revision': 1 + catalog.revision,
          };
          return http.Response.bytes(
            jsonBytes(invalid),
            200,
            headers: {'content-type': 'application/json'},
          );
        }),
      );
      await expectLater(client.refresh(), throwsA(OfficialIssue.signature));
      expect(calls, 1, reason: 'Do not fail over on signature errors');
      expect(await local.get(OfficialStore.cacheKey), saved);
      await local.put(OfficialStore.cacheKey, '{}');
      expect(await fakeShop(local).cached(), isNull);
    },
  );

  test('Pages aliases never change what bytes are authorized', () async {
    final urls = <Uri>[];
    final source = OfficialStore(
      MemoryStore(),
      createClient: () => MockClient((req) async {
        urls.add(req.url);
        expect(req.followRedirects, isFalse);
        if (req.url.origin == officialOrigin) return http.Response('down', 503);
        expect(req.url.origin, 'https://lscards-mods.pages.dev');
        return req.url.path == '/catalog.json'
            ? http.Response.bytes(
                catalogBytes(),
                200,
                headers: {'content-type': 'application/json'},
              )
            : http.Response.bytes(releaseBytes('relay'), 200);
      }),
    );
    final remote = await source.refresh();
    expect(source.usingPagesAlias, isTrue);
    double fraction = 0;
    final result = await source.download(
      release(remote, 'relay'),
      progress: (f) => fraction = f,
    );
    expect(fraction, 1);
    expect(result.bytes, releaseBytes('relay'));
    expect(urls, hasLength(3));
    final v = release(catalog, 'relay');
    final data = releaseBytes('relay');
    final file = OfficialDownload.checked(v, data);
    data[0] = 0;
    expect(file.bytes[0], isNot(0));
    expect(() => file.bytes[0] = 0, throwsUnsupportedError);
    await expectLater(
      fakeShop(MemoryStore(), corrupt: true).download(v),
      throwsA(OfficialIssue.checksum),
    );
    final oversized = OfficialStore(
      MemoryStore(),
      createClient: () => MockClient(
        (_) async => http.Response.bytes(Uint8List(v.file.size + 1), 200),
      ),
    );
    await expectLater(oversized.download(v), throwsA(OfficialIssue.length));
    expect(
      () => OfficialDownload.checked(v, Uint8List(100)),
      throwsA(OfficialIssue.length),
    );
  });

  test('stock references hydrate for editing without changing gameplay or cross-play hash', () {
    for (final slug in ['relay', 'buoy']) {
      final before = KPack.decode(releaseBytes(slug, '1.0.0'));
      final compact = download(catalog, slug);
      expect(compact.bytes.length, lessThan(6000));
      final raw = KPack.decode(compact.bytes);
      compact.release.validate(raw);
      final complete = raw.restoreStockAssets(base);
      expect(complete.rulesHash, before.rulesHash);
      for (final key in before.files.keys.where(
        (k) => !k.startsWith('locale/'),
      )) {
        expect(complete.files[key], before.files[key]);
      }
      expect(
        base.withMod(complete).networkRulesHash,
        base.withMod(before).networkRulesHash,
      );
      expect(complete.files.containsKey('assets/stock-files.json'), isFalse);
      expect(KPack.decode(complete.encode()).rulesHash, before.rulesHash);
      for (final ref in [
        'rules/cards.json',
        'assets/art/tide.webp',
        '../other',
      ]) {
        final invalid = raw.change({
          'assets/stock-files.json': jsonBytes({ref: 'bad'}),
        });
        expect(
          () => invalid.restoreStockAssets(base),
          throwsA(OfficialIssue.stock),
        );
      }
      expect(
        () => compact.release.validate(before),
        throwsA(OfficialIssue.archive),
      );
    }
  });

  test('historic assets exactly match signed archive, including the frozen web copy', () async {
    for (final slug in ['china', 'japan', 'deepshawn']) {
      final old = release(catalog, slug, '1.0.0');
      final bytes = releaseBytes(slug, '1.0.0');
      old.file.verify(bytes);
      final pack = KPack.decode(bytes);
      old.validate(pack);
      expect(base.withMod(pack).restoredCatalog, isNotNull);
      final next = release(catalog, slug);
      expect(next.saveSlot, old.saveSlot);
      final other = OfficialVersion.fromReceipt({
        ...next.toReceipt(),
        'rulesHash': '0' * 64,
      });
      expect(other.saveSlot, isNot(old.saveSlot));
      if (slug == 'deepshawn') {
        expect(old.saveSlot, 'web-deepshawn');
        expect(
          old.file.sha256,
          'ebaf3006c0f2fb7407c9cde4955412a56307d814c0aff78c86dbfbb0583767ce',
        );
        final current = await OfficialCatalog.verify(combinedCatalogBytes());
        expect(current.revision, 4);
        expect(current.mods.single.info.slug, slug);
        expect(current.mods.single.versions, hasLength(2));
        final retained = release(current, slug, '1.0.0');
        retained.file.verify(bytes);
        retained.validate(pack);
        final crossplay = Deck.fromCode(
          File('test/fixtures/official/deepshawn.txt').readAsStringSync(),
          base.withMod(pack).rules,
        );
        expect(crossplay.name, '东京巡防');
        expect(crossplay.cards, hasLength(39));
        expect(retained.saveSlot, old.saveSlot);
        expect(release(current, slug).saveSlot, old.saveSlot);
        expect(release(current, slug).file.sha256, next.file.sha256);
      }
    }
  });
}
