import 'dart:typed_data';
import 'package:web/web.dart' as web;
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

Future<void> saveOrShareFile({
  required Uint8List bytes,
  required String fileName,
  required String mimeType,
  required String shareText,
}) async {
  final jsBytes = bytes.toJS;
  final blobOptions = web.BlobPropertyBag(type: mimeType);
  final blob = web.Blob([jsBytes].toJS, blobOptions);

  if (mimeType == 'image/png') {
    try {
      final fileOptions = web.FilePropertyBag(type: mimeType);
      final jsFile = web.File([jsBytes].toJS, fileName, fileOptions);

      final shareData = JSObject();
      shareData.setProperty('files'.toJS, [jsFile as JSAny].toJS);
      shareData.setProperty('title'.toJS, shareText.toJS);

      final nav = web.window.navigator as JSObject;

      final canShareFn = nav.getProperty<JSAny?>('canShare'.toJS);
      if (canShareFn != null && canShareFn is JSFunction) {
        final canShare = canShareFn.callAsFunction(nav, shareData);
        final canShareBool = canShare?.dartify();
        if (canShareBool == true) {
          final shareFn = nav.getProperty<JSAny?>('share'.toJS);
          if (shareFn != null && shareFn is JSFunction) {
            final promise = shareFn.callAsFunction(nav, shareData);
            if (promise != null && promise is JSPromise) {
              await promise.toDart;
            }
            return;
          }
        }
      }
    } catch (_) {}
  }

  final url = web.URL.createObjectURL(blob);
  final anchor = web.document.createElement('a') as web.HTMLAnchorElement;
  anchor.href = url;
  anchor.download = fileName;
  anchor.click();
  web.URL.revokeObjectURL(url);
}
