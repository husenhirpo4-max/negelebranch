import 'dart:io';
import 'dart:typed_data';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

Future<void> saveOrShareFile({
  required Uint8List bytes,
  required String fileName,
  required String mimeType,
  required String shareText,
}) async {
  final tempDir = await getTemporaryDirectory();
  final file = File('${tempDir.path}/$fileName');
  await file.writeAsBytes(bytes, flush: true);

  final xFile = XFile(
    file.path,
    mimeType: mimeType,
    name: fileName,
    length: bytes.length,
  );

  await SharePlus.instance.share(
    ShareParams(
      files: [xFile],
      text: shareText,
      subject: fileName.replaceAll('_', ' ').replaceAll('.png', ''),
    ),
  );
}
