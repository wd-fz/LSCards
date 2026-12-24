import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

import '../pack_shelf.dart';

PackShelf deviceShelf() => NativeShelf(getApplicationSupportDirectory);

final class NativeShelf implements PackShelf {
  NativeShelf(this.directory);
  final Future<Directory> Function() directory;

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
