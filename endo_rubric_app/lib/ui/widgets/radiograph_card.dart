import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../theme/app_theme.dart';

/// Card for attaching ONE composite image containing all case radiographs.
class RadiographCard extends StatelessWidget {
  final String examId;
  final String localPath;
  final String driveUrl;
  final bool needsUpload;
  final ValueChanged<String> onImageAttached;
  final VoidCallback onImageRemoved;

  const RadiographCard({
    super.key,
    required this.examId,
    required this.localPath,
    required this.driveUrl,
    required this.needsUpload,
    required this.onImageAttached,
    required this.onImageRemoved,
  });

  Future<void> _pickImage(BuildContext context, ImageSource source) async {
    try {
      final picker = ImagePicker();
      final picked = await picker.pickImage(
        source: source,
        maxWidth: 1920,
        maxHeight: 1920,
        imageQuality: 82,
      );
      if (picked == null) return;

      final docs = await getApplicationDocumentsDirectory();
      final radioDir = Directory(p.join(docs.path, 'radiographs'));
      if (!await radioDir.exists()) {
        await radioDir.create(recursive: true);
      }

      final ext = p.extension(picked.path).isNotEmpty ? p.extension(picked.path) : '.jpg';
      final destPath = p.join(
        radioDir.path,
        '${examId}_${DateTime.now().millisecondsSinceEpoch}$ext',
      );
      await File(picked.path).copy(destPath);
      onImageAttached(destPath);
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not attach radiograph: $e')),
        );
      }
    }
  }

  void _openFullscreen(BuildContext context, File localFile) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => Scaffold(
          backgroundColor: Colors.black,
          appBar: AppBar(
            backgroundColor: Colors.black,
            foregroundColor: Colors.white,
            title: const Text('Case Radiographs'),
          ),
          body: Center(
            child: InteractiveViewer(
              minScale: 0.7,
              maxScale: 5.0,
              child: Image.file(localFile, fit: BoxFit.contain),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final hasLocalFile = localPath.isNotEmpty && File(localPath).existsSync();
    final hasDrive = driveUrl.isNotEmpty;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: AppTheme.navy.withOpacity(0.08),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.medical_information_outlined, color: AppTheme.navy),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Case Radiographs (Composite Image)',
                        style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
                      ),
                      Text(
                        'Upload one image showing all radiographs taken for this case',
                        style: TextStyle(fontSize: 12.5, color: Color(0xFF64748B)),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            if (hasLocalFile) ...[
              GestureDetector(
                onTap: () => _openFullscreen(context, File(localPath)),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Stack(
                    children: [
                      Image.file(
                        File(localPath),
                        width: double.infinity,
                        height: 220,
                        fit: BoxFit.cover,
                      ),
                      Positioned(
                        right: 10,
                        bottom: 10,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                          decoration: BoxDecoration(
                            color: Colors.black.withOpacity(0.68),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.zoom_in, color: Colors.white, size: 16),
                              SizedBox(width: 4),
                              Text(
                                'Tap to zoom',
                                style: TextStyle(color: Colors.white, fontSize: 12),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 10),
            ],
            if (hasDrive || hasLocalFile)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Row(
                  children: [
                    Icon(
                      needsUpload
                          ? Icons.cloud_upload_outlined
                          : (hasDrive ? Icons.cloud_done_outlined : Icons.phone_android),
                      size: 18,
                      color: needsUpload
                          ? AppTheme.warning
                          : (hasDrive ? AppTheme.success : AppTheme.navy),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        needsUpload
                            ? 'Saved on device — will upload to Google Drive on next sync'
                            : (hasDrive
                                ? 'Uploaded to Google Drive'
                                : 'Saved locally on device'),
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: needsUpload
                              ? AppTheme.warning
                              : (hasDrive ? AppTheme.success : AppTheme.navy),
                        ),
                      ),
                    ),
                    if (hasLocalFile || hasDrive)
                      TextButton.icon(
                        onPressed: onImageRemoved,
                        icon: const Icon(Icons.delete_outline, size: 18, color: AppTheme.danger),
                        label: const Text('Remove', style: TextStyle(color: AppTheme.danger)),
                      ),
                  ],
                ),
              ),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () => _pickImage(context, ImageSource.camera),
                    icon: const Icon(Icons.camera_alt_outlined),
                    label: Text(hasLocalFile || hasDrive ? 'Retake Photo' : 'Take Photo'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _pickImage(context, ImageSource.gallery),
                    icon: const Icon(Icons.photo_library_outlined),
                    label: Text(hasLocalFile || hasDrive ? 'Replace File' : 'From Gallery'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
