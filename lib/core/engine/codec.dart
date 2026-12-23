import 'dart:convert';

import 'package:crypto/crypto.dart';

typedef Json = Map<String, Object?>;

Json asJson(Object? object) => object as Json;

Iterable<T> readList<T>(Object? input, T Function(Json) decode) =>
    (input as List<Object?>).map((value) => decode(asJson(value)));

List<String> strings(Object? input) => (input as List<Object?>).cast<String>();

// Object keys are unordered. Array order, including trigger order, is significant.
String canonicalJson(Object? value) => jsonEncode(_canonical(value));

Object? _canonical(Object? value) {
  if (value is Json) {
    final keys = value.keys.toList()..sort();
    return {for (final key in keys) key: _canonical(value[key])};
  }
  if (value is List<Object?>) return value.map(_canonical).toList();
  if (value == null || value is String || value is bool || value is int) {
    return value;
  }
  if (value is double && value.isFinite) {
    return value == value.truncate() ? value.truncate() : value;
  }
  throw FormatException('Unsupported JSON value: ${value.runtimeType}');
}

String hashJson(Object? value) =>
    sha256.convert(utf8.encode(canonicalJson(value))).toString();

String hashBytes(List<int> bytes) => sha256.convert(bytes).toString();

T? enumOrNull<T extends Enum>(List<T> values, Object? name) =>
    name == null ? null : values.byName(name as String);
