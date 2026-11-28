import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:signature/signature.dart';

/// Full-screen signature capture pad.
/// Works with finger, stylus, Apple Pencil, mouse, and trackpad.
/// Returns Uint8List PNG bytes (transparent background, auto-cropped to ink)
/// when saved, or null if cancelled.
class SignatureCaptureScreen extends StatefulWidget {
  const SignatureCaptureScreen({super.key});

  @override
  State<SignatureCaptureScreen> createState() => _SignatureCaptureScreenState();
}

class _SignatureCaptureScreenState extends State<SignatureCaptureScreen> {
  late final SignatureController _controller;
  bool _hasSignature = false;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _controller = SignatureController(
      penStrokeWidth: 2.5,
      penColor: const Color(0xFF1A1A1A),
      // CRITICAL: transparent background so the white canvas is NOT saved
      exportBackgroundColor: Colors.transparent,
      exportPenColor: const Color(0xFF1A1A1A),
    );
    _controller.addListener(() {
      final hasPoints = _controller.isNotEmpty;
      if (hasPoints != _hasSignature) {
        setState(() => _hasSignature = hasPoints);
      }
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// Export the signature with transparent background and auto-crop to the
  /// actual ink bounding box so no white rectangle is saved.
  Future<Uint8List?> _exportTransparentCropped() async {
    // Export at high resolution with transparent background
    final rawBytes = await _controller.toPngBytes(height: 400, width: 800);
    if (rawBytes == null) return null;

    // Decode the image to find the actual ink bounding box
    final codec = await ui.instantiateImageCodec(rawBytes);
    final frame = await codec.getNextFrame();
    final image = frame.image;

    final byteData = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    if (byteData == null) {
      return image.toByteData(format: ui.ImageByteFormat.png).then((bd) {
        if (bd == null) return null;
        return bd.buffer.asUint8List();
      });
    }

    final pixels = byteData.buffer.asUint8List();
    final width = image.width;
    final height = image.height;

    // Find bounding box of non-transparent pixels (actual ink strokes)
    int minX = width, minY = height, maxX = 0, maxY = 0;
    bool foundInk = false;

    for (int y = 0; y < height; y++) {
      for (int x = 0; x < width; x++) {
        final idx = (y * width + x) * 4;
        final alpha = pixels[idx + 3];
        if (alpha > 10) {
          // Non-transparent pixel = ink stroke
          if (x < minX) minX = x;
          if (x > maxX) maxX = x;
          if (y < minY) minY = y;
          if (y > maxY) maxY = y;
          foundInk = true;
        }
      }
    }

    if (!foundInk) return rawBytes;

    // Add a small transparent margin around the ink (8px on each side)
    const margin = 8;
    minX = (minX - margin).clamp(0, width);
    minY = (minY - margin).clamp(0, height);
    maxX = (maxX + margin).clamp(0, width);
    maxY = (maxY + margin).clamp(0, height);

    final cropW = maxX - minX;
    final cropH = maxY - minY;

    if (cropW <= 0 || cropH <= 0) return rawBytes;

    // Draw the cropped region onto a new canvas with transparent background
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);

    // Paint only the cropped ink region
    final srcRect = Rect.fromLTWH(
      minX.toDouble(),
      minY.toDouble(),
      cropW.toDouble(),
      cropH.toDouble(),
    );
    final dstRect = Rect.fromLTWH(0, 0, cropW.toDouble(), cropH.toDouble());

    canvas.drawImageRect(image, srcRect, dstRect, Paint());

    final picture = recorder.endRecording();
    final croppedImage = await picture.toImage(cropW, cropH);
    final croppedData = await croppedImage.toByteData(
      format: ui.ImageByteFormat.png,
    );

    if (croppedData == null) return rawBytes;
    return croppedData.buffer.asUint8List();
  }

  Future<void> _onSave() async {
    if (!_controller.isNotEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please sign before saving.'),
          backgroundColor: Color(0xFFE65100),
        ),
      );
      return;
    }

    setState(() => _isSaving = true);

    try {
      final bytes = await _exportTransparentCropped();
      if (bytes == null) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Failed to capture signature. Please try again.'),
              backgroundColor: Color(0xFFE65100),
            ),
          );
        }
        return;
      }
      if (mounted) Navigator.of(context).pop(bytes);
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  void _onClear() {
    _controller.clear();
    setState(() => _hasSignature = false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0A1628),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0A1628),
        elevation: 0,
        title: Text(
          'Sign Here',
          style: GoogleFonts.notoSerif(
            color: Colors.white,
            fontWeight: FontWeight.w700,
            fontSize: 18,
          ),
        ),
        iconTheme: const IconThemeData(color: Colors.white),
        leading: IconButton(
          icon: const Icon(Icons.close_rounded),
          onPressed: () => Navigator.of(context).pop(null),
        ),
      ),
      body: Column(
        children: [
          // Instructions
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
            color: const Color(0xFF0A1628),
            child: Text(
              'Sign in the white area below using your finger, stylus, or mouse.',
              style: GoogleFonts.notoSerif(
                color: const Color(0xFFFFE0B2),
                fontSize: 13,
              ),
              textAlign: TextAlign.center,
            ),
          ),

          // Signature pad — white background for usability while signing;
          // the white background is NOT exported (transparent export above).
          Expanded(
            child: Container(
              margin: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: _hasSignature
                      ? const Color(0xFF2E7D32)
                      : const Color(0xFFD1D5DB),
                  width: 2,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withAlpha(40),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: Signature(
                  controller: _controller,
                  backgroundColor: Colors.white,
                  width: double.infinity,
                  height: double.infinity,
                ),
              ),
            ),
          ),

          // Hint text
          if (!_hasSignature)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(
                '✍  Draw your signature above',
                style: GoogleFonts.notoSerif(
                  color: const Color(0xFF9CA3AF),
                  fontSize: 13,
                ),
              ),
            ),

          // Action buttons
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            child: Row(
              children: [
                // Clear button
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _isSaving ? null : _onClear,
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                    label: Text(
                      'Clear',
                      style: GoogleFonts.notoSerif(fontWeight: FontWeight.w700),
                    ),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      side: const BorderSide(color: Color(0xFFFF8C00)),
                      foregroundColor: const Color(0xFFFF8C00),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                // Save button
                Expanded(
                  flex: 2,
                  child: ElevatedButton.icon(
                    onPressed: (_hasSignature && !_isSaving) ? _onSave : null,
                    icon: _isSaving
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.check_rounded, size: 18),
                    label: Text(
                      _isSaving ? 'Saving...' : 'Save Signature',
                      style: GoogleFonts.notoSerif(fontWeight: FontWeight.w700),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF2E7D32),
                      foregroundColor: Colors.white,
                      disabledBackgroundColor: const Color(0xFFD1D5DB),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
