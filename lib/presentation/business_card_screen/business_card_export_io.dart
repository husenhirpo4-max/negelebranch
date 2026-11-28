import 'dart:io';
import 'dart:typed_data';
import 'package:gal/gal.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

/// Exports the Business Card PNG bytes.
/// On iOS/Android: saves directly to Photos/Gallery as a genuine PNG image,
/// then also offers the share sheet so the user can share it.
/// The file is written with a .png extension and image/png MIME type.
Future<void> exportBusinessCardPng(Uint8List bytes, String filename) async {
  final dir = await getTemporaryDirectory();
  // Ensure the filename ends with .png
  final pngFilename = filename.endsWith('.png') ? filename : '$filename.png';
  final file = File('${dir.path}/$pngFilename');
  await file.writeAsBytes(bytes, flush: true);

  // Save to Photos/Gallery using gal (native iOS Photos / Android Gallery)
  try {
    await Gal.putImage(file.path, album: 'Awash Bank');
  } catch (_) {
    // If gallery save fails (e.g. permission denied), fall through to share
  }

  // Also offer share sheet so user can send via WhatsApp, email, etc.
  await Share.shareXFiles([
    XFile(file.path, mimeType: 'image/png'),
  ], text: 'Business Card');
}

Future<void> exportBusinessCardPdf(Uint8List pngBytes, String filename) async {
  // Save PNG and share (PDF generation from PNG on mobile)
  final dir = await getTemporaryDirectory();
  final pngFilename = filename.replaceAll('.pdf', '.png');
  final pngFile = File('${dir.path}/$pngFilename');
  await pngFile.writeAsBytes(pngBytes, flush: true);

  // Save to Photos/Gallery
  try {
    await Gal.putImage(pngFile.path, album: 'Awash Bank');
  } catch (_) {}

  await Share.shareXFiles([
    XFile(pngFile.path, mimeType: 'image/png'),
  ], text: 'Business Card');
}
