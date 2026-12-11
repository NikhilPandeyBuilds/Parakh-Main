import 'dart:io';
import 'dart:typed_data';
import 'package:path_provider/path_provider.dart';

Future<String> exportBytesFile({
  required Uint8List bytes,
  required String filename,
  required String mimeType,
}) async {
  final dir = await getApplicationDocumentsDirectory();
  final filePath = '${dir.path}/$filename';
  final file = File(filePath);
  await file.writeAsBytes(bytes, flush: true);
  return filePath;
}
