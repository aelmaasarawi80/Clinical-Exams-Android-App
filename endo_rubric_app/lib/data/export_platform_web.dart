import 'dart:typed_data';
import 'dart:ui';

import 'package:share_plus/share_plus.dart';

Future<Uint8List?> readPickedFileBytes(String? path) async => null;

Future<String?> readPickedFileString(String? path) async => null;

Future<String> shareExportedBytes({
  required Uint8List bytes,
  required String fileName,
  required String mimeType,
  required String subject,
  Rect? sharePositionOrigin,
}) async {
  await Share.shareXFiles(
    [XFile.fromData(bytes, name: fileName, mimeType: mimeType)],
    subject: subject,
    fileNameOverrides: [fileName],
    sharePositionOrigin: sharePositionOrigin,
  );
  return fileName;
}
