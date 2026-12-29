import 'dart:io';

import 'package:lscards/pack/kpack.dart';

/// Tooling and tests use the very same file a player imports in the workshop.
KPack expandedCatalog({
  String directory = 'assets',
  String mod = 'mods/deepshawn.kpack',
}) {
  KPack read(String path) => KPack.decode(File(path).readAsBytesSync());
  return read('$directory/harbor.kpack').withMod(read(mod)).restoredCatalog!;
}
