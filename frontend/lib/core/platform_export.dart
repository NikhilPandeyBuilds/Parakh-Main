import 'dart:typed_data';

import 'platform_export_stub.dart'
    if (dart.library.js_interop) 'platform_export_web.dart'
    if (dart.library.io) 'platform_export_io.dart' as impl;

/// Saves or triggers download of [bytes] as [filename] with [mimeType].
/// Returns the saved file path on native platforms, or a browser download label on Web.
Future<String> exportBytesFile({
  required Uint8List bytes,
  required String filename,
  required String mimeType,
}) {
  return impl.exportBytesFile(
    bytes: bytes,
    filename: filename,
    mimeType: mimeType,
  );
}
