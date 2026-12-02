import 'dart:io';

import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Persists and resolves local radiograph files safely across Android and iOS.
///
/// On iOS, re-signing or updating the app (such as weekly Sideloadly/AltStore
/// refreshes) can change the sandbox container UUID in absolute paths.
/// Resolving by filename inside the current Documents/radiographs directory
/// ensures locally saved radiographs remain accessible and uploadable.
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

  /// Resolves a stored radiograph path even if the iOS sandbox UUID changed.
  static Future<File?> resolveFile(String storedPath) async {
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
}
