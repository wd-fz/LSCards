import 'dart:math';

import 'package:flutter/foundation.dart';

import '../core/core.dart';
import '../pack/kpack.dart';
import '../pack/official_catalog.dart';
import 'official_store.dart';

/// Keys are generated locally. Neither a file name nor a mod ID from an
/// import is ever used as a path. "active" is the original 1.2.0 slot.
abstract interface class PackShelf {
  Future<Uint8List?> read([String key = 'active']);
  Future<void> write(Uint8List? bytes, [String key = 'active']);
}

/// Only a browser needs to cache the app itself before it can cold-start
/// offline. This signal is independent of the atomic installation result.
abstract interface class OfflinePackShelf implements PackShelf {
  Future<bool> get offlineReady;
}

/// IndexedDB can test the expected index and write all three records in
/// one transaction. Two tabs must not both "win" a read/modify/write race.
abstract interface class AtomicPackShelf implements PackShelf {
  Future<bool> commitLibrary(
    Uint8List? expected,
    Uint8List index, {
    String? file,
    Uint8List? bytes,
    String? obsolete,
  });
}

final class MemoryShelf implements PackShelf {
  final _values = <String, Uint8List>{};
  @override
  Future<Uint8List?> read([String key = 'active']) async => _values[key];
  @override
  Future<void> write(Uint8List? bytes, [String key = 'active']) async {
    if (bytes == null) {
      _values.remove(key);
    } else {
      _values[key] = bytes.asUnmodifiableView();
    }
  }
}

Uint8List _zip(KPack pack) => pack.encode();

final _keyPattern = RegExp(r'^[0-9a-f]{24}$');
String _key() {
  final random = Random.secure();
  return List.generate(
    12,
    (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ).join();
}

const _legacy = 'legacy';
const catalogKey = 'mods-v1';
bool validShelfKey(String key) =>
    key == 'active' || key == catalogKey || _keyPattern.hasMatch(key);

/// The local slot identifies saves; the portable pack ID belongs to the
/// author. Two imports of the same .kpack must never share a storage slot.
final class ModEntry {
  const ModEntry._(
    this.slot,
    this.blob,
    this.profile,
    this.cards,
    this.factions,
    this.downloadSha,
  );
  factory ModEntry.of(
    String slot,
    String blob,
    KPack pack, {
    String? downloadSha,
  }) => ModEntry._(
    slot,
    blob,
    ModProfile.read(pack),
    pack.rules.cards.length,
    pack.rules.factions.length,
    downloadSha,
  );
  // Imports and edits are independent copies even if they reuse an author's ID.
  final String? downloadSha;
  final String slot, blob;
  final ModProfile profile;
  final int cards, factions;
  bool get legacy => slot == _legacy;

  Json toJson() => {
    'slot': slot,
    'blob': blob,
    'id': profile.id,
    'title': profile.title,
    'author': profile.author,
    'version': profile.version,
    'summary': profile.summary,
    'cards': cards,
    'factions': factions,
    if (downloadSha != null) 'downloadSha': downloadSha,
  };

  factory ModEntry.fromJson(Json j) {
    final slot = j['slot'] as String;
    final blob = j['blob'] as String;
    if (!(slot == _legacy || _keyPattern.hasMatch(slot)) ||
        !(blob == 'active' && slot == _legacy || _keyPattern.hasMatch(blob))) {
      throw const FormatException('Invalid mod slot');
    }
    return ModEntry._(
      slot,
      blob,
      ModProfile(
        id: j['id'] as String,
        title: j['title'] as String,
        author: j['author'] as String,
        version: j['version'] as String,
        summary: j['summary'] as String,
      ),
      j['cards'] as int,
      j['factions'] as int,
      j['downloadSha'] as String?,
    );
  }
}

/// Each version is an immutable blob. It is deliberately not a ModEntry:
/// the editor can only change or delete its own random personal slots.
final class OfficialInstall {
  const OfficialInstall._(this.release, this.blob);
  final OfficialVersion release;
  final String blob;
  String get key => release.key;
  String get slot => release.saveSlot;

  Json toJson() => {'blob': blob, ...release.toReceipt()};
  factory OfficialInstall._read(Json value) {
    final blob = value['blob'] as String;
    if (!_keyPattern.hasMatch(blob)) throw const FormatException('Bad blob');
    return OfficialInstall._(OfficialVersion.fromReceipt(value), blob);
  }
}

/// The small index is written last. Until that succeeds, all old files and
/// the selected mod remain usable, even if disk space or quota runs out.
final class PackRepository {
  PackRepository(this.shelf, {this.worker = false});

  final PackShelf shelf;
  final bool worker;

  // Keep the historical save namespace without bundling a mod. A pre-store
  // browser may have only a switch, with no archive in IndexedDB.
  static const webSlot = 'web-deepshawn';
  bool _needsWebRestore = false;
  bool get needsWebRestore => _needsWebRestore;

  bool get activeLegacy => _active == _legacy;
  bool _loaded = false, _writing = false;
  Uint8List? _index;
  List<ModEntry> _mods = const [];
  String? _active;
  List<ModEntry> get mods => _mods;
  List<OfficialInstall> _installed = const [];
  List<OfficialInstall> get installed => _installed;
  OfficialInstall? _activeInstall;
  OfficialInstall? get activeInstall => _activeInstall;
  OfficialInstall? installedVersion(String key) =>
      _installed.where((v) => v.key == key).firstOrNull;
  String? get activeSlot => _active;
  ModEntry entry(String slot) =>
      _mods.where((m) => m.slot == slot).firstOrNull ??
      (throw ModIssue.missing);

  Future<KPack> decode(Uint8List bytes) async =>
      worker ? compute(KPack.decode, bytes) : KPack.decode(bytes);
  Future<Uint8List> encode(KPack pack) async =>
      worker ? compute(_zip, pack) : pack.encode();

  Future<KPack?> read({KPack? builtIn}) async {
    if (!_loaded) {
      final index = await shelf.read(catalogKey);
      if (index == null) {
        final old = await shelf.read();
        _loaded = true;
        if (old == null) return null;
        final pack = await decode(old);
        _mods = [ModEntry.of(_legacy, 'active', pack)];
        _active = _legacy;
        return pack;
      }
      final json = asJson(readJson(index));
      final items = readList(json['mods'], ModEntry.fromJson).toList();
      final active = json['active'] as String?;
      final releases = readList(
        json['official'] ?? const [],
        OfficialInstall._read,
      ).toList();
      final chosen = json['activeOfficial'] as String?;
      var selected = releases.where((v) => v.key == chosen).firstOrNull;
      if (json['version'] != 1 ||
          items.map((e) => e.slot).toSet().length != items.length ||
          releases.map((e) => e.key).toSet().length != releases.length ||
          {
                ...items.map((e) => e.blob),
                ...releases.map((e) => e.blob),
              }.length !=
              items.length + releases.length ||
          chosen != null && (selected == null || active != null) ||
          active != null && !items.any((e) => e.slot == active)) {
        throw const FormatException('Invalid mod catalog');
      }
      // 1.13 stored optional bundle switches here. Keep the mod slots only.
      _index = index;
      _mods = List.unmodifiable(items);
      _installed = List.unmodifiable(releases);
      if (selected == null && active == null && json['webMod'] == webSlot) {
        // Only an existing compatible install can be restored automatically.
        // A new download always requires a visit to the official store.
        final matches = releases.where(
          (v) => v.slot == webSlot && v.release.compatible,
        );
        selected =
            matches.where((v) => v.key == json['webChoice']).firstOrNull ??
            matches.firstOrNull;
        _needsWebRestore = selected == null;
      }
      _needsWebRestore =
          _needsWebRestore ||
          (json['restoreWeb'] == true && selected?.slot != webSlot);
      _activeInstall = selected;
      _active = selected?.slot ?? active;
      _loaded = true;
    }
    if (_active == null) return null;
    return open(_active!, builtIn: builtIn);
  }

  Future<Uint8List> _stored(OfficialInstall item) async {
    if (installedVersion(item.key)?.blob != item.blob) throw ModIssue.stale;
    item.release.requireCompatible();
    final bytes = await shelf.read(item.blob);
    if (bytes == null) throw OfficialIssue.archive;
    item.release.file.verify(bytes);
    return bytes;
  }

  Future<Uint8List> archive(String slot) async {
    final current = _activeInstall;
    if (current != null && current.slot == slot) return _stored(current);
    if (slot == webSlot) throw ModIssue.missing;
    return await shelf.read(entry(slot).blob) ??
        (throw const FormatException('Missing mod file'));
  }

  Future<KPack> open(String slot, {KPack? builtIn}) async {
    final current = _activeInstall;
    if (current != null && current.slot == slot) {
      return openOfficial(current, builtIn: builtIn);
    }
    return decode(await archive(slot));
  }

  Future<KPack> _validated(
    OfficialVersion release,
    Uint8List bytes,
    KPack? base,
  ) async {
    try {
      final pack = await decode(bytes);
      release.validate(pack);
      return base == null ? pack : pack.restoreStockAssets(base);
    } on OfficialIssue {
      rethrow;
    } catch (_) {
      throw OfficialIssue.archive;
    }
  }

  Future<KPack> openOfficial(OfficialInstall item, {KPack? builtIn}) async =>
      _validated(item.release, await _stored(item), builtIn);

  Future<OfficialInstall> install(OfficialDownload download, KPack base) async {
    final release = download.release;
    release.requireCompatible(download: true);
    final pack = await _validated(release, download.bytes, base);
    final combined = base.withMod(pack);
    for (final id in pack.appearances.keys) {
      final art = combined.style(id).art;
      if (art.isNotEmpty && !combined.files.containsKey('assets/art/$art')) {
        throw OfficialIssue.archive;
      }
    }
    // Validation can take a while. Append to the *current* library, never
    // replay a stale selection captured at the beginning of a download.
    if (installedVersion(release.key) != null) throw ModIssue.stale;
    final item = OfficialInstall._(release, _key());
    await _commit(
      _mods,
      _active,
      file: item.blob,
      bytes: download.bytes,
      installs: [item, ..._installed],
    );
    return item;
  }

  Future<KPack> selectOfficial(OfficialInstall item, KPack base) async {
    final expected = _index;
    final mod = await openOfficial(item, builtIn: base);
    final combined = base.withMod(mod);
    if (!identical(expected, _index)) throw ModIssue.stale;
    if (item.key != _activeInstall?.key) {
      await _commit(_mods, item.slot, activation: item);
    }
    return combined;
  }

  Future<void> uninstall(OfficialInstall item) async {
    if (_activeInstall?.key == item.key) throw OfficialIssue.active;
    if (installedVersion(item.key)?.blob != item.blob) throw ModIssue.stale;
    await _commit(
      _mods,
      _active,
      obsolete: item.blob,
      installs: _installed.where((i) => i.key != item.key).toList(),
    );
  }

  Future<void> _commit(
    List<ModEntry> mods,
    String? active, {
    String? file,
    Uint8List? bytes,
    String? obsolete,
    List<OfficialInstall>? installs,
    OfficialInstall? activation,
  }) async {
    if (!_loaded || _writing) throw ModIssue.stale;
    _writing = true;
    try {
      final releases = installs ?? _installed;
      final selected =
          activation ?? (active == _active ? _activeInstall : null);
      final restore = _needsWebRestore && selected?.slot != webSlot;
      final next = jsonBytes({
        'version': 1,
        // Older clients only accept local IDs in the active field.
        'active': active == webSlot || selected != null ? null : active,
        if (restore) 'restoreWeb': true,
        if (releases.isNotEmpty)
          'official': releases.map((i) => i.toJson()).toList(),
        if (selected != null) 'activeOfficial': selected.key,
        'mods': mods.map((m) => m.toJson()).toList(),
      });
      if (next.length > 2 * 1024 * 1024) {
        throw const FormatException('Mod catalog too large');
      }
      if (shelf case final AtomicPackShelf atomic) {
        final written = await atomic.commitLibrary(
          _index,
          next,
          file: file,
          bytes: bytes,
          obsolete: obsolete,
        );
        if (!written) throw ModIssue.stale;
      } else {
        if (file != null) await shelf.write(bytes!, file);
        try {
          if (!listEquals(_index, await shelf.read(catalogKey))) {
            throw ModIssue.stale;
          }
          await shelf.write(next, catalogKey);
        } catch (_) {
          if (file != null) await _cleanup(file);
          rethrow;
        }
      }
      _index = next;
      _mods = List.unmodifiable(mods);
      _installed = List.unmodifiable(releases);
      _activeInstall = selected;
      _needsWebRestore = restore;
      _active = active;
      if (shelf is! AtomicPackShelf && obsolete != null) {
        await _cleanup(obsolete);
      }
    } finally {
      _writing = false;
    }
  }

  Future<void> _cleanup(String key) async {
    try {
      await shelf.write(null, key);
    } on Exception {
      // An unreferenced file is harmless. A committed edit must not be retried.
    }
  }

  Future<ModEntry> add(KPack pack) async {
    final bytes = await encode(pack);
    final entry = ModEntry.of(_key(), _key(), pack);
    await _commit([entry, ..._mods], _active, file: entry.blob, bytes: bytes);
    return entry;
  }

  Future<void> update(ModEntry old, KPack pack) async {
    final bytes = await encode(pack);
    if (entry(old.slot).blob != old.blob) throw ModIssue.stale;
    final fresh = ModEntry.of(old.slot, _key(), pack);
    await _commit(
      [
        for (final m in _mods)
          if (m.slot == old.slot) fresh else m,
      ],
      _active,
      file: fresh.blob,
      bytes: bytes,
      obsolete: old.blob,
    );
  }

  Future<KPack?> select(String? slot, {KPack? builtIn}) async {
    final expected = _index;
    final raw = slot == null ? null : await open(slot, builtIn: builtIn);
    if (!identical(expected, _index)) throw ModIssue.stale;
    final pack = raw == null ? null : builtIn?.withMod(raw) ?? raw;
    if (slot != _active) await _commit(_mods, slot);
    return pack;
  }

  Future<void> remove(String slot) async {
    final old = entry(slot);
    await _commit(
      _mods.where((m) => m.slot != slot).toList(),
      slot == _active ? null : _active,
      obsolete: old.blob,
    );
  }
}
