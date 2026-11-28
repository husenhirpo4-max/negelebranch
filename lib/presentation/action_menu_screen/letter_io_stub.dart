// Stub for non-IO platforms (web)
Future<String> saveFileIo(String path, List<int> bytes) async {
  throw UnsupportedError('File IO not supported on this platform');
}
