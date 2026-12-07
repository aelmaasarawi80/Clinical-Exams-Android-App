import 'dart:io';
import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Persists and resolves local radiograph files safely on Android and iOS.
///
/// On iOS, re-signing or updating the app can change the sandbox container UUID
/// in absolute paths. Resolving by filename inside Documents/radiographs keeps
/// locally saved radiographs accessible and uploadable.
class RadiographStorage {
  static Future<Directory> _radiographsDir() async {
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory(p.join(docs.path, 'radiographs'));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  /// Copies a picked image into persistent app storage and returns its path.
  static Future<String> savePickedImage({
    required XFile picked,
    required String examId,
  }) async {
    final radioDir = await _radiographsDir();
    final rawExt = p.extension(picked.path).toLowerCase();
    final ext = (rawExt.isNotEmpty && rawExt.length <= 5) ? rawExt : '.jpg';
    final destPath = p.join(
      radioDir.path,
      '${examId}_${DateTime.now().millisecondsSinceEpoch}$ext',
    );
    await picked.saveTo(destPath);
    return destPath;
  }

  static Future<File?> _resolveFile(String storedPath) async {
    if (storedPath.isEmpty) return null;

    final direct = File(storedPath);
    if (await direct.exists()) {
      return direct;
    }

    final fileName = p.basename(storedPath);
    if (fileName.isEmpty) return null;

    final radioDir = await _radiographsDir();
    final relocated = File(p.join(radioDir.path, fileName));
    if (await relocated.exists()) {
      return relocated;
    }

    return null;
  }

  /// Reads raw bytes for a stored radiograph path (returns null if unavailable).
  static Future<Uint8List?> readBytes(String storedPath) async {
    final file = await _resolveFile(storedPath);
    if (file == null) return null;
    return file.readAsBytes();
  }

  /// Removes a locally cached radiograph file if present.
  static Future<void> removeStored(String storedPath) async {
    final file = await _resolveFile(storedPath);
    if (file != null && await file.exists()) {
      try {
        await file.delete();
      } catch (_) {}
    }
  }

  /// No-op on native mobile where disk space is plentiful.
  static Future<void> releaseLocalCacheAfterUpload(String storedPath) async {}
}
