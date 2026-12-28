import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';

enum WorkshopFile {
  artwork(['png', 'jpg', 'jpeg', 'webp'], 8),
  pack(['kpack', 'zip'], 50),
  card(['lscard', 'txt'], 24),
  script(['ls', 'txt'], 1);

  const WorkshopFile(this.extensions, this.maxMiB);
  final List<String> extensions;
  final int maxMiB;
}

final workshopFilesProvider = Provider<WorkshopFiles>(
  (ref) => const DeviceFiles(),
);

abstract interface class WorkshopFiles {
  Future<Uint8List?> pick(WorkshopFile kind);
  Future<bool> save(String fileName, Uint8List bytes);
}

final class DeviceFiles implements WorkshopFiles {
  const DeviceFiles();

  @override
  Future<Uint8List?> pick(WorkshopFile kind) async {
    // Android drops unknown extensions from mixed filters, leaving only
    // ZIP or plain text. Let mobile pickers show unregistered game files.
    // Size checks here and the pack/card decoders still validate the bytes.
    final openDocument =
        !kIsWeb &&
        kind != WorkshopFile.artwork &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS);
    final selected = await FilePicker.pickFile(
      type: openDocument ? FileType.any : FileType.custom,
      allowedExtensions: openDocument ? null : kind.extensions,
    );
    if (selected == null) return null;
    final limit = kind.maxMiB * 1024 * 1024;
    if ((await selected.length() ?? 0) > limit) {
      throw const FormatException('File too large');
    }
    final bytes = await selected.readAsBytes();
    if (bytes.isEmpty || bytes.length > limit) {
      throw const FormatException('Invalid length');
    }
    return bytes;
  }

  @override
  Future<bool> save(String fileName, Uint8List bytes) async {
    final uri = await FilePicker.saveFile(fileName: fileName, bytes: bytes);
    // The default browser download returns null even when it was started.
    return kIsWeb || uri != null;
  }
}
