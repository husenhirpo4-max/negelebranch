import 'dart:typed_data';
import 'dart:js_interop';
import 'package:web/web.dart' as web;
import 'package:flutter/material.dart';

/// Web implementation: open document in new tab using signed URL
Future<void> openInfoDocument({
  required BuildContext context,
  required String signedUrl,
  required String fileName,
  required String fileType,
}) async {
  // Open in new browser tab — signed URL is temporary and not exposed in UI
  web.window.open(signedUrl, '_blank');
}

/// Web implementation: trigger browser download using signed URL
Future<void> downloadInfoDocumentFile({
  required BuildContext context,
  required Uint8List bytes,
  required String fileName,
  required String fileType,
}) async {
  final jsBytes = bytes.toJS;
  final blobOptions = web.BlobPropertyBag(type: _mimeForType(fileType));
  final blob = web.Blob([jsBytes].toJS, blobOptions);
  final url = web.URL.createObjectURL(blob);
  final anchor = web.document.createElement('a') as web.HTMLAnchorElement;
  anchor.href = url;
  anchor.download = fileName;
  anchor.click();
  web.URL.revokeObjectURL(url);
}

String _mimeForType(String fileType) {
  switch (fileType.toLowerCase()) {
    case 'pdf':
      return 'application/pdf';
    case 'xls':
      return 'application/vnd.ms-excel';
    case 'xlsx':
      return 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';
    case 'png':
      return 'image/png';
    case 'jpg':
    case 'jpeg':
      return 'image/jpeg';
    default:
      return 'application/octet-stream';
  }
}
