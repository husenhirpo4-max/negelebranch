import 'dart:typed_data';
import 'package:web/web.dart' as web;
import 'dart:js_interop';

Future<void> exportTaskAssignmentPng({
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

Future<void> exportTaskAssignmentHtml({
  required String htmlContent,
  required String fileName,
}) async {
  final bytes = Uint8List.fromList(htmlContent.codeUnits);
  final jsBytes = bytes.toJS;
  final blob = web.Blob([jsBytes].toJS, web.BlobPropertyBag(type: 'text/html'));
  final url = web.URL.createObjectURL(blob);
  final anchor = web.document.createElement('a') as web.HTMLAnchorElement;
  anchor.href = url;
  anchor.download = fileName;
  anchor.click();
  web.URL.revokeObjectURL(url);
}
