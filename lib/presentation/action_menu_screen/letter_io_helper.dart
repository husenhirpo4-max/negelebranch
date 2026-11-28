import 'dart:io';

Future<String> saveFileIo(String path, List<int> bytes) async {
  final file = File(path);
  await file.writeAsBytes(bytes);
  return file.path;
}
