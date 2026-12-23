import 'package:flutter/foundation.dart';

import '../pack/kpack.dart';

/// The storage adapter only sees an opaque ZIP, never a platform File or a
/// caller-supplied path. A null write restores the packaged edition.
abstract interface class PackShelf {
  Future<Uint8List?> read();
  Future<void> write(Uint8List? bytes);
}

final class MemoryShelf implements PackShelf {
  Uint8List? _bytes;
  @override
  Future<Uint8List?> read() async => _bytes;
  @override
  Future<void> write(Uint8List? bytes) async {
    _bytes = bytes?.asUnmodifiableView();
  }
}

Uint8List _zip(KPack pack) => pack.encode();

/// Use a worker isolate for native disk operations. Flutter's compute stays on
/// the main event loop on the web, where all files are already in memory.
final class PackRepository {
  PackRepository(this.shelf, {this.worker = false});
  final PackShelf shelf;
  final bool worker;

  Future<KPack> decode(Uint8List bytes) async =>
      worker ? compute(KPack.decode, bytes) : KPack.decode(bytes);
  Future<Uint8List> encode(KPack pack) async =>
      worker ? compute(_zip, pack) : pack.encode();

  Future<KPack?> read() async {
    final bytes = await shelf.read();
    return bytes == null ? null : await decode(bytes);
  }

  Future<void> save(KPack? pack) async =>
      shelf.write(pack == null ? null : await encode(pack));
}
