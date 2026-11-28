import 'dart:io';
import 'dart:typed_data';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

Future<void> saveOrShareFile({
  required Uint8List bytes,
  required String fileName,
  required String mimeType,
  required String shareText,
}) async {
  // Write bytes to a real temp file.
  // For PNG exports the file will have a .png extension and mimeType
  // "image/png", which causes iOS to present "Save Image" / "Save to Photos"
  // in the native share sheet rather than treating it as a generic document.
  final tempDir = await getTemporaryDirectory();
  final file = File('${tempDir.path}/$fileName');
  await file.writeAsBytes(bytes, flush: true);

  final xFile = XFile(
    file.path,
    mimeType: mimeType,
    name: fileName,
    // Explicitly declare bytes length so iOS can display the correct file size
    length: bytes.length,
  );

  await SharePlus.instance.share(
    ShareParams(
      files: [xFile],
      text: shareText,
      // subject is shown as the share sheet title on some iOS versions
      subject: fileName.replaceAll('_', ' ').replaceAll('.png', ''),
    ),
  );
}
