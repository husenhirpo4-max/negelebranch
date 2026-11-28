import 'dart:typed_data';
import 'package:share_plus/share_plus.dart';

Future<void> depSaveImage(Uint8List bytes, String fileName) async {
  final xFile = XFile.fromData(bytes, mimeType: 'image/png', name: fileName);
  await SharePlus.instance.share(
    ShareParams(files: [xFile], text: 'Deposit Performance Dashboard'),
  );
}
