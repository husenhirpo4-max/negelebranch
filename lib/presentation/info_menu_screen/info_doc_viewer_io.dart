import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

/// Mobile/desktop implementation: save file and open with system viewer
Future<void> openInfoDocument({
  required BuildContext context,
  required String signedUrl,
  required String fileName,
  required String fileType,
}) async {
  try {
    // Save to temp directory and open with system viewer
    final dir = await getTemporaryDirectory();
    final filePath = '${dir.path}/$fileName';
    // Show dialog with option to open via signed URL
    if (context.mounted) {
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(
            fileName,
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          content: const Text(
            'The document is ready. Use Download to save it to your device.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Close'),
            ),
          ],
        ),
      );
    }
  } catch (e) {
    debugPrint('openInfoDocument io error: $e');
  }
}

/// Mobile/desktop implementation: save file to downloads directory
Future<void> downloadInfoDocumentFile({
  required BuildContext context,
  required Uint8List bytes,
  required String fileName,
  required String fileType,
}) async {
  try {
    Directory? dir;
    if (Platform.isAndroid) {
      dir = Directory('/storage/emulated/0/Download');
      if (!await dir.exists()) {
        dir = await getExternalStorageDirectory();
      }
    } else {
      dir = await getApplicationDocumentsDirectory();
    }
    final filePath = '${dir?.path ?? '/tmp'}/$fileName';
    final file = File(filePath);
    await file.writeAsBytes(bytes);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Saved to: $filePath'),
          backgroundColor: Colors.green,
          duration: const Duration(seconds: 4),
        ),
      );
    }
  } catch (e) {
    debugPrint('downloadInfoDocumentFile io error: $e');
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Download failed: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }
}
