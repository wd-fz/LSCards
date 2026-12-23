import 'dart:js_interop';
import 'dart:typed_data';

import '../pack_shelf.dart';

@JS('LSCardsStorage.read')
external JSPromise<JSUint8Array?> _read();
@JS('LSCardsStorage.write')
external JSPromise<JSAny?> _write(JSUint8Array? bytes);

PackShelf deviceShelf() => _BrowserShelf();

final class _BrowserShelf implements PackShelf {
  @override
  Future<Uint8List?> read() async => (await _read().toDart)?.toDart;
  @override
  Future<void> write(Uint8List? bytes) async {
    await _write(bytes?.toJS).toDart;
  }
}
