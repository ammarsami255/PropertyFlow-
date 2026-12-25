import 'dart:typed_data';

import 'package:share_plus/share_plus.dart';

/// Non-web implementation using `share_plus` with in-memory `XFile.fromData`
/// (no `dart:io` File writes needed).
Future<bool> saveExportedFile({
  required Uint8List bytes,
  required String fileName,
  required String mimeType,
}) async {
  final file = XFile.fromData(
    bytes,
    mimeType: mimeType,
    name: fileName,
  );
  final result = await SharePlus.instance.share(
    ShareParams(
      files: [file],
      fileNameOverrides: [fileName],
      title: fileName,
    ),
  );
  return result.status != ShareResultStatus.dismissed;
}
