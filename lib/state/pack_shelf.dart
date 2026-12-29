import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show AssetBundle;

import '../core/core.dart';
import '../pack/kpack.dart';
import 'mod_download.dart';

/// Keys are generated locally. Neither a file name nor a mod ID from an
/// import is ever used as a path. "active" is the original 1.2.0 slot.
abstract interface class PackShelf {
  Future<Uint8List?> read([String key = 'active']);
  Future<void> write(Uint8List? bytes, [String key = 'active']);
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

/// The small index is written last. Until that succeeds, all old files and
/// the selected mod remain usable, even if disk space or quota runs out.
final class PackRepository {
  PackRepository(this.shelf, {this.worker = false, this.webAssets});
  final PackShelf shelf;
  final bool worker;

  // A read-only slot outside the random local IDs. Its decks and checkpoints
  // survive switching mods, even if an identical imported copy is deleted.
  static const webSlot = 'web-deepshawn';
  final AssetBundle? webAssets;
  bool get hasWebMod => webAssets != null;
  bool get activeLegacy => _active == _legacy;
  bool _loaded = false, _writing = false;
  Uint8List? _index;
  List<ModEntry> _mods = const [];
  String? _active;
  List<ModEntry> get mods => _mods;
  String? get activeSlot => _active;
  ModEntry entry(String slot) =>
      _mods.where((m) => m.slot == slot).firstOrNull ??
      (throw ModIssue.missing);

  Future<KPack> decode(Uint8List bytes) async =>
      worker ? compute(KPack.decode, bytes) : KPack.decode(bytes);
  Future<Uint8List> encode(KPack pack) async =>
      worker ? compute(_zip, pack) : pack.encode();

  Future<KPack?> read() async {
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
      if (json['version'] != 1 ||
          items.map((e) => e.slot).toSet().length != items.length ||
          items.map((e) => e.blob).toSet().length != items.length ||
          active != null && !items.any((e) => e.slot == active)) {
        throw const FormatException('Invalid mod catalog');
      }
      // 1.13 stored optional bundle switches here. Keep the mod slots only.
      _index = index;
      _mods = List.unmodifiable(items);
      _active = active == null && hasWebMod && json['webMod'] == webSlot
          ? webSlot
          : active;
      _loaded = true;
    }
    return _active == null ? null : await open(_active!);
  }

  Future<Uint8List> archive(String slot) async {
    if (slot == webSlot) {
      final bundle = webAssets;
      if (bundle == null) throw ModIssue.missing;
      try {
        return Uint8List.sublistView(await bundle.load('mods/deepshawn.kpack'));
      } on FlutterError {
        throw const FormatException('Unavailable web mod');
      }
    }
    return await shelf.read(entry(slot).blob) ??
        (throw const FormatException('Missing mod file'));
  }

  Future<KPack> open(String slot) async => decode(await archive(slot));

  Future<void> _commit(
    List<ModEntry> mods,
    String? active, {
    String? file,
    Uint8List? bytes,
    String? obsolete,
  }) async {
    if (!_loaded || _writing) throw ModIssue.stale;
    _writing = true;
    try {
      final next = jsonBytes({
        'version': 1,
        // Older clients only accept local IDs in the active field.
        'active': active == webSlot ? null : active,
        if (active == webSlot) 'webMod': webSlot,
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

  Future<ModEntry> add(KPack pack) async => _add(pack, await encode(pack));

  Future<ModEntry?> download(
    ModDownload request,
    void Function(int) progress,
  ) async {
    final mod = request.mod;
    ModEntry? installed() =>
        _mods.where((e) => e.downloadSha == mod.sha).firstOrNull;
    final existing = installed();
    if (existing != null) return existing;
    final bytes = await request.fetch(progress);
    if (request.cancelled) return null;
    final pack = await decode(bytes);
    if (request.cancelled) return null;
    if (pack.id != 'deepshawn.${mod.name}' ||
        pack.rules.factions.keys.singleOrNull != mod.name) {
      throw const FormatException('Unexpected faction mod');
    }
    // Preserve the verified archive verbatim. Do not select it automatically.
    return installed() ?? await _add(pack, bytes, downloadSha: mod.sha);
  }

  Future<ModEntry> _add(
    KPack pack,
    Uint8List bytes, {
    String? downloadSha,
  }) async {
    final entry = ModEntry.of(_key(), _key(), pack, downloadSha: downloadSha);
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
    final raw = slot == null ? null : await open(slot);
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
