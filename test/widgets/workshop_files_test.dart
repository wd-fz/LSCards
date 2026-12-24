import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lscards/state/workshop_files.dart';

final class _Picker extends FilePickerPlatform {
  late FileType mode;
  List<String>? filters;

  @override
  Future<PlatformFile?> pickFile({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    int compressionQuality = 0,
    AndroidOptions androidOptions = const AndroidOptions(),
    DarwinOptions darwinOptions = const DarwinOptions(),
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    WebOptions webOptions = const WebOptions(),
  }) async {
    mode = type;
    filters = allowedExtensions;
    return null;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _Picker picker;
  const files = DeviceFiles();

  setUp(() {
    final before = FilePickerPlatform.instance;
    final target = debugDefaultTargetPlatformOverride;
    FilePickerPlatform.instance = picker = _Picker();
    addTearDown(() {
      FilePickerPlatform.instance = before;
      debugDefaultTargetPlatformOverride = target;
    });
  });

  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    test('$platform allows unregistered mod and card file types', () async {
      debugDefaultTargetPlatformOverride = platform;
      for (final kind in [WorkshopFile.pack, WorkshopFile.card]) {
        expect(await files.pick(kind), isNull);
        expect(picker.mode, kIsWeb ? FileType.custom : FileType.any);
        expect(picker.filters, kIsWeb ? kind.extensions : isNull);
      }
      expect(await files.pick(WorkshopFile.artwork), isNull);
      expect(picker.mode, FileType.custom);
      expect(picker.filters, WorkshopFile.artwork.extensions);
    });
  }

  test('desktop retains extension filters for each kind of file', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    for (final kind in WorkshopFile.values) {
      expect(await files.pick(kind), isNull);
      expect(picker.mode, FileType.custom);
      expect(picker.filters, kind.extensions);
    }
  });
}
