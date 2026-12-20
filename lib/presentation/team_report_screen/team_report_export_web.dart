import 'dart:typed_data';
import 'dart:js_interop';
import 'package:web/web.dart' as web;

Future<void> saveOrShareFile({
  required Uint8List bytes,
  required String fileName,
  required String mimeType,
  required String shareText,
}) async {
  final options = web.BlobPropertyBag()..type = mimeType;
  final blob = web.Blob([bytes.toJS].toJS, options);
  final url = web.URL.createObjectURL(blob);

  final anchor = web.document.createElement('a') as web.HTMLAnchorElement
    ..href = url
    ..download = fileName
    ..style.display = 'none';

  web.document.body?.appendChild(anchor);
  anchor.click();
  anchor.remove();

  Future.delayed(const Duration(seconds: 1), () {
    web.URL.revokeObjectURL(url);
  });
}
