import 'dart:io';

import 'package:test/test.dart';

void main() {
  test(
    'core cannot import platform libraries, clocks or ambient randomness',
    () {
      final files = Directory('lib/core')
          .listSync(recursive: true)
          .whereType<File>();
      for (final f in files.where((f) => f.path.endsWith('.dart'))) {
        expect(
          f.readAsStringSync(),
          isNot(
            matches(
              RegExp(r'package:flutter|dart:ui|dart:io|DateTime\.now|Random\('),
            ),
          ),
          reason: f.path,
        );
      }
    },
  );
}
