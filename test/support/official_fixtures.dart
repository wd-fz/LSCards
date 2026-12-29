import 'dart:io';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lscards/pack/official_catalog.dart';
import 'package:lscards/state/official_store.dart';
import 'package:lscards/state/store.dart';

import '../../tool/test_archives.dart' show testArchive;

// Captured signed catalog revision 1. No network, signing test key, or release
// coupling to future changes in LSCards-Mods is required.
Uint8List catalogBytes() =>
    testArchive('test/fixtures/official/catalog.json').readAsBytesSync();

// The signed first combined-only catalog. No package data in either fixture.
Uint8List combinedCatalogBytes() =>
    File('test/fixtures/official/combined.json').readAsBytesSync();

Uint8List releaseBytes(String slug, [String version = '1.0.1']) {
  final folder = version == '1.0.1'
      ? 'test/fixtures/official'
      : {'relay', 'buoy'}.contains(slug)
      ? 'docs/examples'
      : 'mods';
  return testArchive('$folder/$slug.kpack').readAsBytesSync();
}

OfficialVersion release(
  OfficialCatalog catalog,
  String slug, [
  String version = '1.0.1',
]) => catalog.mods
    .singleWhere((e) => e.info.slug == slug)
    .versions
    .singleWhere((v) => v.version == version);

OfficialDownload download(
  OfficialCatalog catalog,
  String slug, [
  String version = '1.0.1',
]) => OfficialDownload.checked(
  release(catalog, slug, version),
  releaseBytes(slug, version),
);

OfficialStore fakeShop(
  LocalStore data, {
  bool offline = false,
  bool combined = false,
  bool corrupt = false,
}) => OfficialStore(
  data,
  createClient: () => MockClient.streaming((request, _) async {
    final segments = request.url.pathSegments;
    if (!offline && segments.first == 'catalog.json') {
      return http.StreamedResponse(
        Stream.fromIterable([
          combined ? combinedCatalogBytes() : catalogBytes(),
        ]),
        200,
        headers: {'content-type': 'application/json'},
      );
    }
    if (!offline &&
        segments.first == 'packs' &&
        (combined
            ? segments[1] == 'deepshawn' && segments[2] == '1.0.0'
            : {'buoy', 'relay'}.contains(segments[1]))) {
      final bytes = releaseBytes(segments[1], segments[2]);
      if (corrupt) bytes[12] ^= 1;
      return http.StreamedResponse(Stream.fromIterable([bytes]), 200);
    }
    return http.StreamedResponse(const Stream.empty(), 503);
  }),
);
