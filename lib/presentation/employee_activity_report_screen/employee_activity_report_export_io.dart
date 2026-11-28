import 'dart:typed_data';
import 'package:share_plus/share_plus.dart';

Future<void> saveOrShareEmployeeFile({
  required Uint8List bytes,
  required String fileName,
  required String mimeType,
  required String shareText,
}) async {
  final xFile = XFile.fromData(bytes, mimeType: mimeType, name: fileName);
  await SharePlus.instance.share(ShareParams(files: [xFile], text: shareText));
}
