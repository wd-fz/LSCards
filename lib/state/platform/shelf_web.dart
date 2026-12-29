import 'dart:js_interop';
import 'dart:typed_data';

import '../pack_shelf.dart';

@JS('LSCardsStorage.read')
external JSPromise<JSUint8Array?> _read(JSString key);
@JS('LSCardsStorage.write')
external JSPromise<JSAny?> _write(JSUint8Array? bytes, JSString key);
@JS('LSCardsStorage.offlineReady')
external JSPromise<JSBoolean> _offlineReady();
@JS('LSCardsStorage.commit')
external JSPromise<JSBoolean> _commit(
  JSString catalog,
  JSUint8Array? expected,
  JSUint8Array index,
  JSString? file,
  JSUint8Array? bytes,
  JSString? obsolete,
);

PackShelf deviceShelf() => _BrowserShelf();

/// Convert browser quota and IndexedDB failures to an ordinary storage error
/// so the workshop can offer to export the still-live draft.
Future<T> _storage<T>(Future<T> Function() action) async {
  try {
    return await action();
  } catch (_) {
    throw const FormatException('Browser storage unavailable');
  }
}

final class _BrowserShelf implements AtomicPackShelf, OfflinePackShelf {
  @override
  Future<bool> get offlineReady async {
    try {
      return (await _offlineReady().toDart.timeout(const Duration(minutes: 3)))
          .toDart;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<Uint8List?> read([String key = 'active']) =>
      _storage(() async => (await _read(key.toJS).toDart)?.toDart);
  @override
  Future<void> write(Uint8List? bytes, [String key = 'active']) =>
      _storage(() async {
        await _write(bytes?.toJS, key.toJS).toDart;
      });

  @override
  Future<bool> commitLibrary(
    Uint8List? expected,
    Uint8List index, {
    String? file,
    Uint8List? bytes,
    String? obsolete,
  }) => _storage(
    () async => (await _commit(
      catalogKey.toJS,
      expected?.toJS,
      index.toJS,
      file?.toJS,
      bytes?.toJS,
      obsolete?.toJS,
    ).toDart).toDart,
  );
}
