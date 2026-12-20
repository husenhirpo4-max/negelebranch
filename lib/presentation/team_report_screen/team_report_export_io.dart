import 'dart:typed_data';
import 'dart:ui';
import 'package:share_plus/share_plus.dart';

Future<ShareResult> saveOrShareFile({
  required Uint8List bytes,
  required String fileName,
  required String mimeType,
  required String shareText,
  String? subject,
  String? title,
  Rect? sharePositionOrigin,
}) async {
  final xFile = XFile.fromData(
    bytes,
    mimeType: mimeType,
    name: fileName,
  );

  return SharePlus.instance.share(
    ShareParams(
      files: [xFile],
      fileNameOverrides: [fileName],
      text: shareText.isEmpty ? null : shareText,
      subject: subject,
      title: title,
      sharePositionOrigin: sharePositionOrigin,
    ),
  );
}
