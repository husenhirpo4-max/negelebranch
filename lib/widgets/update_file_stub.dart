/// Web stub — dart:io file operations are not available on Flutter Web.
library;

Future<void> deleteFileIfExists(String path) async {
  // No-op on web
}

Future<String?> validateDownloadedApk(String path) async {
  // Never called on web (guarded by kIsWeb check upstream)
  return 'APK validation not supported on web.';
}
