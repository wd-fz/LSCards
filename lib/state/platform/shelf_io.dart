import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:path_provider/path_provider.dart';

import '../pack_shelf.dart';

PackShelf deviceShelf() => NativeShelf(getApplicationSupportDirectory);

final class NativeShelf implements AtomicPackShelf {
  NativeShelf(this.directory);
  final Future<Directory> Function() directory;

  // POSIX locks are process-scoped. Serialize in-isolate writers too.
  // A new blob is flushed and renamed before its index becomes visible.
  static Future<void> _lane = Future.value();

  @override
  Future<bool> commitLibrary(
    Uint8List? expected,
    Uint8List index, {
    String? file,
    Uint8List? bytes,
    String? obsolete,
  }) {
    final next = _lane.then((_) async {
      final folder = (await _file(catalogKey)).parent;
      await folder.create(recursive: true);
      final lock = await File.fromUri(folder.uri.resolve('library.lock'))
          .open(mode: FileMode.append);
      try {
        await lock.lock(FileLock.blockingExclusive);
        if (!listEquals(expected, await read(catalogKey))) return false;
        if (file != null) await write(bytes!, file);
        try {
          await write(index, catalogKey);
        } catch (_) {
          if (file != null) await _discard(file);
          rethrow;
        }
        if (obsolete != null) await _discard(obsolete);
        return true;
      } finally {
        await lock.close();
      }
    });
    _lane = next.then<void>((_) {}, onError: (Object _) {});
    return next;
  }

  Future<void> _discard(String key) async {
    try {
      await write(null, key);
    } on FileSystemException {
      // A stale, unreferenced blob can never be selected.
    }
  }

  Future<File> _file(String key) async {
    if (!validShelfKey(key)) throw const FormatException('Unknown slot');
    final folder = await directory();
    final path = key == 'active'
        ? 'active.kpack'
        : key == catalogKey
        ? 'mods/catalog.json'
        : 'mods/$key.kpack';
    return File.fromUri(folder.uri.resolve(path));
  }

  @override
  Future<Uint8List?> read([String key = 'active']) async {
    final file = await _file(key);
    if (!await file.exists()) return null;
    if (await file.length() > 50 * 1024 * 1024) {
      throw const FormatException('Pack too large');
    }
    return file.readAsBytes();
  }

  @override
  Future<void> write(Uint8List? bytes, [String key = 'active']) async {
    final file = await _file(key);
    if (bytes == null) {
      if (await file.exists()) await file.delete();
      return;
    }
    await file.parent.create(recursive: true);
    final staging = File('${file.path}.new');
    try {
      await staging.writeAsBytes(bytes, flush: true);
      await staging.rename(file.path);
    } finally {
      if (await staging.exists()) await staging.delete();
    }
  }
}
