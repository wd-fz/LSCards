import 'dart:io';
import 'dart:typed_data';

import 'package:lscards/core/core.dart';
import 'package:lscards/pack/kpack.dart';

import 'sound_bank.dart';

/// Rebuild from text sources. The pack itself holds the three original PNGs
/// to avoid duplicating them in the repo. An optional argument replaces them.
void main(List<String> args) {
  final output = File('assets/harbor.kpack');
  final files = <String, Uint8List>{};
  if (args.isEmpty && output.existsSync()) {
    final previous = KPack.decode(output.readAsBytesSync());
    files.addAll(
      Map.fromEntries(
        previous.files.entries.where((e) => e.key.startsWith('assets/art/')),
      ),
    );
  } else if (args.isNotEmpty && args.single != '--no-art') {
    for (final name in ['harbor', 'tide', 'ridge']) {
      files['assets/art/$name.png'] = File('${args.single}/$name.png')
          .readAsBytesSync();
    }
  }
  files.addAll(soundBank());
  Object? source(String name) =>
      readJson(File('content/$name.json').readAsBytesSync());
  files['assets/training.json'] = jsonBytes(source('training'));
  final pack = KPack.create(
    id: 'harbor',
    rules: RuleBook.fromJson({
      'cards': source('cards'),
      'factions': source('factions'),
    }),
    locales: {'zh_CN': asJson(source('zh_CN')).cast<String, String>()},
    appearances: asJson(source('appearance'))
        .map((k, v) => MapEntry(k, Appearance.fromJson(asJson(v)))),
    assets: files,
  );
  final bytes = pack.encode();
  final verified = KPack.decode(bytes);
  if (verified.rulesHash != pack.rulesHash ||
      verified.cosmeticHash != pack.cosmeticHash) {
    throw StateError('Pack did not round-trip');
  }
  output.parent.createSync(recursive: true);
  output.writeAsBytesSync(bytes, flush: true);
  stdout.writeln(
    '${pack.rules.cards.length} cards, ${pack.files.length} files, ${bytes.length} bytes',
  );
  stdout.writeln(canonicalJson(pack.manifest));
}
