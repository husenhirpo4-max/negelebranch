import 'dart:typed_data';
import 'dart:io';
import 'package:path_provider/path_provider.dart';

Future<void> downloadTaskScreenshot({
  required Uint8List pngBytes,
  required String fileName,
}) async {
  final dir = await getApplicationDocumentsDirectory();
  final file = File('${dir.path}/$fileName');
  await file.writeAsBytes(pngBytes);
}

Future<String?> saveTaskScreenshotToTemp({
  required Uint8List pngBytes,
  required String fileName,
}) async {
  final dir = await getTemporaryDirectory();
  final file = File('${dir.path}/$fileName');
  await file.writeAsBytes(pngBytes);
  return file.path;
}
