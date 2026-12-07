import 'dart:io';
import 'dart:typed_data';
import 'dart:ui';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

Future<Uint8List?> readPickedFileBytes(String? path) async {
  if (path == null || path.isEmpty) return null;
  return File(path).readAsBytes();
}

Future<String?> readPickedFileString(String? path) async {
  if (path == null || path.isEmpty) return null;
  return File(path).readAsString();
}

Future<String> shareExportedBytes({
  required Uint8List bytes,
  required String fileName,
  required String mimeType,
  required String subject,
  Rect? sharePositionOrigin,
}) async {
  final dir = await getTemporaryDirectory();
  final filePath = p.join(dir.path, fileName);
  final file = File(filePath);
  await file.writeAsBytes(bytes, flush: true);

  await Share.shareXFiles(
    [XFile(filePath, mimeType: mimeType)],
    subject: subject,
    sharePositionOrigin: sharePositionOrigin,
  );
  return filePath;
}
