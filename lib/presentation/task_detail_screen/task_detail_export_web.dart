import 'dart:typed_data';
import 'package:web/web.dart' as web;
import 'dart:js_interop';

Future<void> downloadTaskScreenshot({
  required Uint8List pngBytes,
  required String fileName,
}) async {
  final jsBytes = pngBytes.toJS;
  final blob = web.Blob([jsBytes].toJS, web.BlobPropertyBag(type: 'image/png'));
  final url = web.URL.createObjectURL(blob);
  final anchor = web.document.createElement('a') as web.HTMLAnchorElement;
  anchor.href = url;
  anchor.download = fileName;
  anchor.click();
  web.URL.revokeObjectURL(url);
}

Future<String?> saveTaskScreenshotToTemp({
  required Uint8List pngBytes,
  required String fileName,
}) async {
  // Web: trigger download directly, no temp path needed
  await downloadTaskScreenshot(pngBytes: pngBytes, fileName: fileName);
  return null;
}
