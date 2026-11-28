import 'dart:convert';

import 'package:web/web.dart' as web;

void downloadBytesWeb(List<int> bytes, String filename) {
  // Convert bytes to a JS-compatible Uint8Array via base64 data URL
  final base64 = base64Encode(bytes);
  final mimeType = filename.endsWith('.pdf') ? 'application/pdf' : 'image/png';
  final dataUrl = 'data:$mimeType;base64,$base64';

  final anchor = web.document.createElement('a') as web.HTMLAnchorElement;
  anchor.href = dataUrl;
  anchor.download = filename;
  web.document.body?.appendChild(anchor);
  anchor.click();
  web.document.body?.removeChild(anchor);
}
