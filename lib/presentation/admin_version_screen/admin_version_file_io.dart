import 'dart:io';

/// Reads file bytes from a local path using dart:io (non-web only).
Future<List<int>> readFileBytesNative(String path) async {
  return await File(path).readAsBytes();
}
