/// Web stub for reading file bytes — dart:io is unavailable on web.
/// File bytes are provided directly by file_picker on web (withData: true).
Future<List<int>> readFileBytesNative(String path) async {
  // No-op on web — bytes come from file_picker's withData: true
  return [];
}
