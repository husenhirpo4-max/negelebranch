import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

Future<void> saveOrShareFile({
  required Uint8List bytes,
  required String fileName,
  required String mimeType,
  required String shareText,
}) async {
  final jsBytes = bytes.toJS;
  final blobOptions = web.BlobPropertyBag(type: mimeType);
  final blob = web.Blob([jsBytes].toJS, blobOptions);

  // ── iOS / mobile Safari: Web Share API with a real PNG File ─────────────
  // navigator.share({ files: [file] }) opens the native iOS share sheet so
  // the user can tap "Save Image" / "Save to Photos".
  // We only attempt this for image/png — other MIME types use direct download.
  if (mimeType == 'image/png') {
    try {
      final fileOptions = web.FilePropertyBag(type: mimeType);
      final jsFile = web.File([jsBytes].toJS, fileName, fileOptions);

      // Build share data object: { files: [jsFile], title: shareText }
      final shareData = JSObject();
      shareData.setProperty('files'.toJS, [jsFile as JSAny].toJS);
      shareData.setProperty('title'.toJS, shareText.toJS);

      final nav = web.window.navigator as JSObject;

      // Check if canShare is available and returns true for this data
      final canShareFn = nav.getProperty<JSAny?>('canShare'.toJS);
      if (canShareFn != null && canShareFn.isA<JSFunction>()) {
        final fn = canShareFn as JSFunction;
        final canShare = fn.callAsFunction(nav, shareData);
        final canShareBool = canShare?.dartify();
        if (canShareBool == true) {
          // Invoke navigator.share(shareData) — returns a Promise
          final shareFn = nav.getProperty<JSAny?>('share'.toJS);
          if (shareFn != null && shareFn.isA<JSFunction>()) {
            final sFn = shareFn as JSFunction;
            final promise = sFn.callAsFunction(nav, shareData);
            if (promise != null && promise.isA<JSPromise>()) {
              await (promise as JSPromise).toDart;
            }
            return; // native share sheet opened — done
          }
        }
      }
    } catch (_) {
      // Web Share API not supported or user cancelled — fall through
    }
  }

  // ── Desktop / unsupported browsers: anchor download ─────────────────────
  final url = web.URL.createObjectURL(blob);
  final anchor = web.document.createElement('a') as web.HTMLAnchorElement;
  anchor.href = url;
  anchor.download = fileName;
  anchor.click();
  web.URL.revokeObjectURL(url);
}
