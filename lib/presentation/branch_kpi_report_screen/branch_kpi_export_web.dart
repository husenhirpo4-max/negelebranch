import 'dart:typed_data';
import 'package:web/web.dart' as web;
import 'dart:js_interop';

Future<void> saveOrShareFile({
  required Uint8List bytes,
  required String fileName,
  required String mimeType,
  required String shareText,
}) async {
  final jsBytes = bytes.toJS;
  // BlobPropertyBag is a JS interop extension type — named Dart params are NOT
  // supported on its constructor. Construct with no args, then set 'type' via
  // the JS property accessor to correctly set the MIME type on the Blob.
  final options = web.BlobPropertyBag(type: mimeType);
  final blob = web.Blob([jsBytes].toJS, options);
  final url = web.URL.createObjectURL(blob);
  final anchor = web.document.createElement('a') as web.HTMLAnchorElement;
  anchor.href = url;
  anchor.download = fileName;
  anchor.click();
  web.URL.revokeObjectURL(url);
}
