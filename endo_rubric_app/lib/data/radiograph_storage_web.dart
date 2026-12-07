import 'dart:convert';
import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Stores radiograph image bytes in memory + best-effort browser storage on Web.
class RadiographStorage {
  static const _kPrefix = 'msa_web_radio_';
  static final Map<String, Uint8List> _memoryCache = <String, Uint8List>{};

  static Future<String> savePickedImage({
    required XFile picked,
    required String examId,
  }) async {
    final bytes = await picked.readAsBytes();
    final isPng = (picked.mimeType ?? '').toLowerCase().contains('png') ||
        picked.name.toLowerCase().endsWith('.png');
    final ext = isPng ? '.png' : '.jpg';
    final key = 'web_radio_${examId}_${DateTime.now().millisecondsSinceEpoch}$ext';

    _memoryCache[key] = bytes;

    // Best-effort persistence across browser reloads (silently skipped if quota is full).
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('$_kPrefix$key', base64Encode(bytes));
    } catch (_) {}

    return key;
  }

  static Future<Uint8List?> readBytes(String storedPath) async {
    if (storedPath.isEmpty) return null;

    final cached = _memoryCache[storedPath];
    if (cached != null) return cached;

    try {
      final prefs = await SharedPreferences.getInstance();
      final encoded = prefs.getString('$_kPrefix$storedPath');
      if (encoded != null && encoded.isNotEmpty) {
        final bytes = base64Decode(encoded);
        _memoryCache[storedPath] = bytes;
        return bytes;
      }
    } catch (_) {}

    return null;
  }

  static Future<void> removeStored(String storedPath) async {
    if (storedPath.isEmpty) return;
    _memoryCache.remove(storedPath);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('$_kPrefix$storedPath');
    } catch (_) {}
  }

  /// Frees Safari localStorage quota once the image is safely on Google Drive,
  /// while keeping it in memory for the current session preview.
  static Future<void> releaseLocalCacheAfterUpload(String storedPath) async {
    if (storedPath.isEmpty) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('$_kPrefix$storedPath');
    } catch (_) {}
  }
}
