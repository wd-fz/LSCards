import 'dart:convert';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

import '../core/core.dart';
import '../version.dart';
import 'image_limits.dart';
import 'kpack.dart';

const officialOrigin = 'https://cards-mods.wd-fz.org';
const catalogLimit = 1024 * 1024;
const _reviewKey = 'VR510orwBTEp5h2IeUefMGeXUqjqi0LssAnFqtnkbEQ=';
const _stockRefs = 'assets/stock-files.json';
const _legacyRules =
    'd5f8858b334bbe050cc41c3f7b445b2c814cbc9fecb085dc0d491381316f5ee5';

enum OfficialIssue implements Exception {
  network,
  signature,
  invalidCatalog,
  rollback,
  incompatible,
  length,
  checksum,
  archive,
  stock,
  storage,
  active,
  pending,
  stale,
}

final _version = RegExp(r'^(0|[1-9]\d{0,5})(\.(0|[1-9]\d{0,5})){2}$');
final _hex = RegExp(r'^[a-f0-9]{64}$');
final _slug = RegExp(r'^[a-z][a-z0-9-]{1,39}$');
final _unsafe = RegExp(r'[\x00-\x1f\x7f\u202a-\u202e\u2066-\u2069]');

void _check(bool ok) {
  if (!ok) throw OfficialIssue.invalidCatalog;
}

String _text(Json data, String key, int length, [RegExp? pattern]) {
  final s = data[key] as String;
  _check(
    s.isNotEmpty &&
        s.length <= length &&
        s.trim() == s &&
        !_unsafe.hasMatch(s) &&
        (pattern == null || pattern.hasMatch(s)),
  );
  return s;
}

int _number(Json data, String key, int limit, {int min = 1}) {
  final n = data[key] as int;
  _check(n >= min && n <= limit);
  return n;
}

int compareVersions(String a, String b) {
  _check(_version.hasMatch(a) && _version.hasMatch(b));
  final left = a.split('.');
  final right = b.split('.');
  for (var i = 0; i < 3; i++) {
    final diff = int.parse(left[i]).compareTo(int.parse(right[i]));
    if (diff != 0) return diff;
  }
  return 0;
}

final class OfficialFile {
  const OfficialFile._(this.url, this.size, this.sha256);
  final String url, sha256;
  final int size;

  factory OfficialFile._parse(Json j, {String? path}) {
    final sha = _text(j, 'sha256', 64, _hex);
    final url = '$officialOrigin/${path ?? 'images/$sha.webp'}';
    _check(j['url'] == url);
    return OfficialFile._(
      url,
      _number(j, 'size', path == null ? catalogLimit : 24 * catalogLimit),
      sha,
    );
  }

  void verify(Uint8List bytes) {
    if (bytes.length != size) throw OfficialIssue.length;
    if (hashBytes(bytes) != sha256) throw OfficialIssue.checksum;
  }

  Json toJson() => {'url': url, 'size': size, 'sha256': sha256};
}

final class OfficialInfo {
  const OfficialInfo._(
    this.slug,
    this.id,
    this.title,
    this.author,
    this.summary,
    this.category,
    this.license,
    this.screenshots,
  );
  final String slug, id, title, author, summary, category, license;
  final List<OfficialFile> screenshots;

  factory OfficialInfo._parse(Json j, {bool local = false}) {
    final shots = readList(j['screenshots'], OfficialFile._parse).toList();
    _check((local || shots.isNotEmpty) && shots.length <= 6);
    return OfficialInfo._(
      _text(j, 'slug', 40, _slug),
      _text(j, 'id', 80, CardLinter.identifier),
      _text(j, 'title', 48),
      _text(j, 'author', 48),
      _text(j, 'summary', 600),
      _text(j, 'category', 20),
      _text(j, 'license', 100),
      List.unmodifiable(shots),
    );
  }

  Json toJson() => {
    'slug': slug,
    'id': id,
    'title': title,
    'author': author,
    'summary': summary,
    'category': category,
    'license': license,
    'screenshots': screenshots.map((s) => s.toJson()).toList(),
  };
}

/// A local receipt can restore an installation but cannot authorize downloads.
/// Only a verified catalog or the exact legacy web asset can do that.
final class OfficialVersion {
  const OfficialVersion._(
    this.info,
    this.version,
    this.minClient,
    this.engine,
    this.cards,
    this.collectible,
    this.factions,
    this.rulesHash,
    this.notes,
    this.file,
    this.reviewed,
  );

  final OfficialInfo info;
  final String version, minClient, rulesHash, notes;
  final int engine, cards, collectible, factions;
  final OfficialFile file;
  final bool reviewed;
  String get key => '${info.slug}@$version';
  bool supports(String client) =>
      engine <= 2 && compareVersions(client, minClient) >= 0;
  bool get compatible => supports(appVersion);

  /// Cosmetic revisions share a save namespace. Rule changes keep the old
  /// saves in their own namespace so rolling back restores the old match.
  String get saveSlot =>
      info.slug == 'deepshawn' &&
          info.id == 'deepshawn' &&
          rulesHash == _legacyRules
      ? 'web-deepshawn'
      : 'official-${hashJson([info.slug, info.id, rulesHash])}';

  static const legacyWeb = OfficialVersion._(
    OfficialInfo._(
      'deepshawn',
      'deepshawn',
      '中国与日本',
      'DeepShawn',
      '177 张可组牌 · 5 套预组 · 含中日对战训练',
      '合集',
      'AGPL-3.0-only',
      [],
    ),
    '1.0.0',
    '1.17.2',
    1,
    197,
    177,
    2,
    _legacyRules,
    '首发原包，保留完整素材。',
    OfficialFile._(
      '$officialOrigin/packs/deepshawn/1.0.0/deepshawn.kpack',
      5967857,
      'ebaf3006c0f2fb7407c9cde4955412a56307d814c0aff78c86dbfbb0583767ce',
    ),
    true,
  );

  factory OfficialVersion._parse(
    OfficialInfo info,
    Json j, {
    required bool reviewed,
  }) {
    final version = _text(j, 'version', 24, _version);
    final cards = _number(j, 'cards', 100000);
    return OfficialVersion._(
      info,
      version,
      _text(j, 'minClient', 24, _version),
      _number(j, 'engine', 9999),
      cards,
      _number(j, 'collectible', cards, min: 0),
      _number(j, 'factions', 1024, min: 0),
      _text(j, 'rulesHash', 64, _hex),
      _text(j, 'notes', 600),
      OfficialFile._parse(
        j,
        path: 'packs/${info.slug}/$version/${info.slug}.kpack',
      ),
      reviewed,
    );
  }

  factory OfficialVersion.fromReceipt(Json j) => OfficialVersion._parse(
    OfficialInfo._parse(j, local: true),
    j,
    reviewed: false,
  );

  Json toReceipt() => {
    ...info.toJson(),
    'version': version,
    'minClient': minClient,
    'engine': engine,
    'cards': cards,
    'collectible': collectible,
    'factions': factions,
    'rulesHash': rulesHash,
    'notes': notes,
    ...file.toJson(),
  };

  void requireCompatible({bool download = false}) {
    if (download && !reviewed) throw OfficialIssue.signature;
    if (!compatible) throw OfficialIssue.incompatible;
  }

  void validate(KPack pack) {
    requireCompatible();
    final profile = ModProfile.read(pack)..validate();
    final value = profile.version;
    final normalized = value.split('.').length == 2 ? '$value.0' : value;
    if (pack.id != info.id ||
        profile.author != info.author ||
        profile.title != info.title ||
        normalized != version ||
        pack.manifest['engine'] != engine ||
        pack.rulesHash != rulesHash ||
        pack.rules.cards.length != cards ||
        pack.rules.factions.length != factions ||
        pack.rules.cards.values.where((c) => c.collectible).length !=
            collectible) {
      throw OfficialIssue.archive;
    }
    for (final e in pack.files.entries) {
      if (e.key.startsWith('assets/art/') && !allowsArtwork(e.value)) {
        throw OfficialIssue.archive;
      }
    }
  }
}

extension StockAssets on KPack {
  /// Rehydrate only byte-identical art and sounds. Never accept arbitrary
  /// asset paths or supply rules, locale, history or executable content.
  KPack restoreStockAssets(KPack base) {
    final refs = files[_stockRefs];
    if (refs == null) return this;
    final edits = <String, Uint8List?>{_stockRefs: null};
    for (final e in asJson(readJson(refs)).entries) {
      final data = base.files[e.key];
      if (!(e.key.startsWith('assets/art/') ||
              e.key.startsWith('assets/sfx/')) ||
          files.containsKey(e.key) ||
          data == null ||
          hashBytes(data) != e.value) {
        throw OfficialIssue.stock;
      }
      edits[e.key] = data;
    }
    return change(edits);
  }
}

final class OfficialMod {
  OfficialMod._(this.info, List<OfficialVersion> releases)
    : versions = List.unmodifiable(releases);
  final OfficialInfo info;
  final List<OfficialVersion> versions;

  OfficialVersion? get recommended =>
      versions.where((v) => v.compatible).firstOrNull;

  factory OfficialMod._parse(Json j) {
    final info = OfficialInfo._parse(j);
    final versions = readList(
      j['versions'],
      (row) => OfficialVersion._parse(info, row, reviewed: true),
    ).toList();
    _check(versions.isNotEmpty && versions.length <= 200);
    for (var i = 1; i < versions.length; i++) {
      _check(compareVersions(versions[i - 1].version, versions[i].version) > 0);
    }
    return OfficialMod._(info, versions);
  }

  /// Include retained versions even if a future catalog omits a listing.
  /// Unverified receipts can only be used to open local files.
  static List<OfficialMod> library(
    OfficialCatalog? remote,
    Iterable<OfficialVersion> installed,
  ) {
    final entries = {
      for (final m in remote?.mods ?? <OfficialMod>[]) m.info.slug: m,
    };
    for (final v in installed) {
      final m = entries[v.info.slug];
      if (m != null && m.versions.any((e) => e.key == v.key)) continue;
      final releases = [...?m?.versions, v]
        ..sort((a, b) => compareVersions(b.version, a.version));
      entries[v.info.slug] = OfficialMod._(m?.info ?? v.info, releases);
    }
    return entries.values.toList();
  }
}

final class OfficialCatalog {
  OfficialCatalog._(this.revision, this.mods, this.digest);
  final int revision;
  final List<OfficialMod> mods;
  final String digest;

  void requireSuccessorOf(OfficialCatalog? previous) {
    if (previous != null &&
        (revision < previous.revision ||
            (revision == previous.revision && digest != previous.digest))) {
      throw OfficialIssue.rollback;
    }
  }

  static Future<OfficialCatalog> verify(Uint8List bytes) async {
    try {
      final map = asJson(readJson(bytes, limit: catalogLimit));
      final encoded = map.remove('signature');
      if (encoded is! String || encoded.length != 88) {
        throw OfficialIssue.signature;
      }
      final payload = jsonBytes(map);
      final signature = base64Decode(encoded);
      if (signature.length != 64 ||
          base64Encode(signature) != encoded ||
          !await Ed25519().verify(
            payload,
            signature: Signature(
              signature,
              publicKey: SimplePublicKey(
                base64Decode(_reviewKey),
                type: KeyPairType.ed25519,
              ),
            ),
          )) {
        throw OfficialIssue.signature;
      }
      if (map['format'] != 1) throw OfficialIssue.incompatible;
      final revision = _number(map, 'revision', 0x7fffffff);
      final mods = readList(map['mods'], OfficialMod._parse).toList();
      _check(
        mods.isNotEmpty &&
            mods.length <= 500 &&
            mods.map((m) => m.info.slug).toSet().length == mods.length &&
            mods.map((m) => m.info.id).toSet().length == mods.length,
      );
      return OfficialCatalog._(
        revision,
        List.unmodifiable(mods),
        hashBytes(payload),
      );
    } on OfficialIssue {
      rethrow;
    } catch (_) {
      throw OfficialIssue.invalidCatalog;
    }
  }
}
