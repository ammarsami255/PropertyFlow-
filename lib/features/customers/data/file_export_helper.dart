import 'dart:typed_data';

import 'file_export_helper_stub.dart'
    if (dart.library.js_interop) 'file_export_helper_web.dart' as impl;

/// Saves or shares exported file bytes across Web, mobile, and desktop.
///
/// Returns `true` when the download/share action completed, or `false` if the
/// user dismissed the share sheet.
Future<bool> saveExportedFile({
  required Uint8List bytes,
  required String fileName,
  required String mimeType,
}) {
  return impl.saveExportedFile(
    bytes: bytes,
    fileName: fileName,
    mimeType: mimeType,
  );
}
