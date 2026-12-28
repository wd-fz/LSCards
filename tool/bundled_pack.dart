import 'dart:io';

import 'package:lscards/pack/kpack.dart';

/// Full historical catalog for replay verification and expansion tests.
/// The game itself loads only the selected bundles through PackRepository.
KPack expandedCatalog({String directory = 'assets'}) {
  KPack read(String path) =>
      KPack.decode(File('$directory/$path').readAsBytesSync());
  return read('harbor.kpack').withAddons({
    for (final a in FactionAddon.values) a: read('addons/${a.name}.kpack'),
  });
}
