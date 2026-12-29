import 'dart:io';

import 'package:lscards/pack/kpack.dart';

import 'test_archives.dart' show testArchive;

/// Tests and authoring tools can still reproduce the historic combined catalog.
KPack expandedCatalog({String directory = 'assets', String? mod}) {
  final file = mod == null ? testArchive('mods/deepshawn.kpack') : File(mod);
  return KPack.decode(File('$directory/harbor.kpack').readAsBytesSync())
      .withMod(KPack.decode(file.readAsBytesSync()))
      .restoredCatalog!;
}
