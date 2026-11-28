import 'dart:io';
import 'dart:typed_data';

/// Deletes a file at [path] if it exists. No-op if file is missing.
Future<void> deleteFileIfExists(String path) async {
  try {
    final f = File(path);
    if (await f.exists()) await f.delete();
  } catch (_) {}
}

/// Validates that the file at [path] is a real APK (ZIP/PK magic bytes).
/// Returns null if valid, or an error message string if invalid.
Future<String?> validateDownloadedApk(String path) async {
  try {
    final file = File(path);
    if (!await file.exists()) {
      return 'Downloaded file not found. Please try again.';
    }

    final fileSize = await file.length();
    if (fileSize == 0) {
      return 'Downloaded file is empty. The download may have failed. Please try again.';
    }

    final raf = await file.open();
    final header = Uint8List(8);
    await raf.readInto(header);
    await raf.close();

    // APK files are ZIP archives — magic bytes: PK\x03\x04
    if (header[0] == 0x50 &&
        header[1] == 0x4B &&
        header[2] == 0x03 &&
        header[3] == 0x04) {
      return null; // valid
    }

    if (header[0] == 0x3C ||
        (header[0] == 0x48 &&
            header[1] == 0x54 &&
            header[2] == 0x54 &&
            header[3] == 0x50) ||
        (header[0] == 0xEF && header[1] == 0xBB && header[2] == 0xBF)) {
      return 'Update package is temporarily unavailable. '
          'The server returned a web page instead of an APK file. '
          'Please try again later or contact your administrator.';
    }

    return 'The downloaded file does not appear to be a valid APK. '
        'Please contact your administrator to verify the update package.';
  } catch (e) {
    return 'Could not verify the downloaded file. Please try again.';
  }
}
