import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'dart:async';

/// Signature quality enhancement utilities.
/// Handles background removal, transparent crop, noise reduction,
/// and hussienh default signature loading.
class SignatureUtils {
  /// Path to hussienh's default signature asset.
  static const String hussienHSignaturePath =
      'assets/images/53414F94-81ED-4439-A5A8-CFBE2CE72D33-1787034545391.jpg';

  /// Load and process hussienh's default signature from assets.
  /// Extracts only the ink strokes with a fully transparent background.
  /// Returns processed PNG bytes, or null on failure.
  static Future<Uint8List?> loadHussienHDefaultSignature() async {
    try {
      final data = await rootBundle.load(hussienHSignaturePath);
      final rawBytes = data.buffer.asUint8List();

      // ── Pre-crop: keep only the middle signature region ─────────────────
      // The image contains three rows: top line, middle signature, bottom line.
      // Crop to the middle band (22%–82% vertically) to isolate only the
      // genuine middle signature strokes before any background processing.
      // Using a wider range (22%–82%) ensures no bottom stroke is clipped.
      final croppedBytes = await _cropMiddleRegion(rawBytes);
      if (croppedBytes == null) return await processSignatureImage(rawBytes);

      return await processSignatureImage(croppedBytes);
    } catch (e) {
      debugPrint('loadHussienHDefaultSignature error: $e');
      return null;
    }
  }

  /// Crop the image to the middle vertical band (22%–82%) to remove the
  /// top line and bottom line, keeping only the genuine middle signature.
  /// The wider range (22%–82%) ensures no genuine bottom strokes are clipped.
  static Future<Uint8List?> _cropMiddleRegion(Uint8List inputBytes) async {
    try {
      final codec = await ui.instantiateImageCodec(inputBytes);
      final frame = await codec.getNextFrame();
      final image = frame.image;

      final width = image.width;
      final height = image.height;

      // Middle band: skip top 22% and bottom 18% — wider to preserve all strokes
      final startY = (height * 0.22).round();
      final endY = (height * 0.82).round();
      final cropH = endY - startY;

      if (cropH <= 0) return null;

      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);

      final srcRect = Rect.fromLTWH(
        0,
        startY.toDouble(),
        width.toDouble(),
        cropH.toDouble(),
      );
      final dstRect = Rect.fromLTWH(0, 0, width.toDouble(), cropH.toDouble());

      canvas.drawImageRect(
        image,
        srcRect,
        dstRect,
        Paint()..filterQuality = FilterQuality.high,
      );

      final picture = recorder.endRecording();
      final croppedImage = await picture.toImage(width, cropH);
      final croppedData = await croppedImage.toByteData(
        format: ui.ImageByteFormat.png,
      );

      if (croppedData == null) return null;
      return croppedData.buffer.asUint8List();
    } catch (e) {
      debugPrint('_cropMiddleRegion error: $e');
      return null;
    }
  }

  /// Process a signature image:
  /// 1. Flood-fill background removal from all edges (catches all connected bg)
  /// 2. Luminance-based removal for remaining light pixels
  /// 3. Noise reduction — remove isolated pixels
  /// 4. Auto-crop to ink bounding box with generous margin (20px)
  ///
  /// Works on both captured pad signatures and photo-based signatures.
  static Future<Uint8List?> processSignatureImage(Uint8List inputBytes) async {
    try {
      // Decode the image
      final codec = await ui.instantiateImageCodec(inputBytes);
      final frame = await codec.getNextFrame();
      final image = frame.image;

      final byteData = await image.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      );
      if (byteData == null) return inputBytes;

      final pixels = byteData.buffer.asUint8List();
      final width = image.width;
      final height = image.height;

      // Create a mutable copy of pixels
      final processed = Uint8List.fromList(pixels);

      // ── Step 1: Detect background color from corners ─────────────────────
      final bgColor = _detectBackgroundColor(pixels, width, height);
      final bgR = bgColor[0];
      final bgG = bgColor[1];
      final bgB = bgColor[2];

      // ── Step 2: Flood-fill background removal from all 4 edges ──────────
      // This removes all connected background regions touching the border.
      // Tolerance: how close a pixel must be to bg color to be considered bg.
      const int floodTolerance = 40;
      final visited = List<bool>.filled(width * height, false);

      // Seed pixels: all border pixels that are "background-like"
      final queue = <int>[];
      for (int x = 0; x < width; x++) {
        _tryAddFloodSeed(
          pixels,
          x,
          0,
          width,
          height,
          bgR,
          bgG,
          bgB,
          floodTolerance,
          visited,
          queue,
        );
        _tryAddFloodSeed(
          pixels,
          x,
          height - 1,
          width,
          height,
          bgR,
          bgG,
          bgB,
          floodTolerance,
          visited,
          queue,
        );
      }
      for (int y = 1; y < height - 1; y++) {
        _tryAddFloodSeed(
          pixels,
          0,
          y,
          width,
          height,
          bgR,
          bgG,
          bgB,
          floodTolerance,
          visited,
          queue,
        );
        _tryAddFloodSeed(
          pixels,
          width - 1,
          y,
          width,
          height,
          bgR,
          bgG,
          bgB,
          floodTolerance,
          visited,
          queue,
        );
      }

      // BFS flood fill
      while (queue.isNotEmpty) {
        final idx = queue.removeLast();
        final px = idx % width;
        final py = idx ~/ width;
        // Make this pixel transparent
        final pxIdx = idx * 4;
        processed[pxIdx + 3] = 0;

        // Check 4-connected neighbors
        for (final offset in [
          [-1, 0],
          [1, 0],
          [0, -1],
          [0, 1],
        ]) {
          final nx = px + (offset[0]);
          final ny = py + (offset[1]);
          if (nx < 0 || nx >= width || ny < 0 || ny >= height) continue;
          final nIdx = ny * width + nx;
          if (visited[nIdx]) continue;
          _tryAddFloodSeed(
            pixels,
            nx,
            ny,
            width,
            height,
            bgR,
            bgG,
            bgB,
            floodTolerance,
            visited,
            queue,
          );
        }
      }

      // ── Step 3: Luminance-based removal for remaining light pixels ───────
      // Any pixel with high luminance that wasn't caught by flood fill
      // (e.g., interior white areas) is also made transparent.
      // Use a high threshold (200) to catch all paper/white areas.
      const int luminanceThreshold = 200;

      for (int i = 0; i < processed.length; i += 4) {
        if (processed[i + 3] == 0) continue; // Already transparent

        final r = processed[i];
        final g = processed[i + 1];
        final b = processed[i + 2];
        final luminance = (0.299 * r + 0.587 * g + 0.114 * b).round();

        if (luminance >= luminanceThreshold) {
          // Fully transparent
          processed[i + 3] = 0;
        } else if (luminance >= luminanceThreshold - 40) {
          // Smooth edge: partial transparency
          final alpha = ((luminanceThreshold - luminance) * 255 ~/ 40).clamp(
            0,
            255,
          );
          processed[i + 3] = alpha;
          // Darken ink slightly for clarity
          processed[i] = (r * 0.8).round().clamp(0, 255);
          processed[i + 1] = (g * 0.8).round().clamp(0, 255);
          processed[i + 2] = (b * 0.8).round().clamp(0, 255);
        } else {
          // Ink pixel — darken for better contrast
          processed[i] = (r * 0.75).round().clamp(0, 255);
          processed[i + 1] = (g * 0.75).round().clamp(0, 255);
          processed[i + 2] = (b * 0.75).round().clamp(0, 255);
          processed[i + 3] = 255;
        }
      }

      // ── Step 4: Noise reduction — remove isolated single pixels ─────────
      _removeNoise(processed, width, height);

      // ── Step 5: Find ink bounding box ────────────────────────────────────
      int minX = width, minY = height, maxX = 0, maxY = 0;
      bool foundInk = false;

      for (int y = 0; y < height; y++) {
        for (int x = 0; x < width; x++) {
          final idx = (y * width + x) * 4;
          final alpha = processed[idx + 3];
          if (alpha > 20) {
            if (x < minX) minX = x;
            if (x > maxX) maxX = x;
            if (y < minY) minY = y;
            if (y > maxY) maxY = y;
            foundInk = true;
          }
        }
      }

      if (!foundInk) return inputBytes;

      // Add generous margin around ink to prevent any clipping
      const int margin = 20;
      minX = (minX - margin).clamp(0, width);
      minY = (minY - margin).clamp(0, height);
      maxX = (maxX + margin).clamp(0, width);
      maxY = (maxY + margin).clamp(0, height);

      final cropW = maxX - minX;
      final cropH = maxY - minY;

      if (cropW <= 0 || cropH <= 0) return inputBytes;

      // ── Step 6: Render cropped transparent image ─────────────────────────
      final processedPng = await _pixelsToRawPng(processed, width, height);
      final processedCodec = await ui.instantiateImageCodec(processedPng);
      final processedFrame = await processedCodec.getNextFrame();
      final processedImage = processedFrame.image;

      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);

      final srcRect = Rect.fromLTWH(
        minX.toDouble(),
        minY.toDouble(),
        cropW.toDouble(),
        cropH.toDouble(),
      );
      final dstRect = Rect.fromLTWH(0, 0, cropW.toDouble(), cropH.toDouble());

      canvas.drawImageRect(
        processedImage,
        srcRect,
        dstRect,
        Paint()..filterQuality = FilterQuality.high,
      );

      final picture = recorder.endRecording();
      final croppedImage = await picture.toImage(cropW, cropH);
      final croppedData = await croppedImage.toByteData(
        format: ui.ImageByteFormat.png,
      );

      if (croppedData == null) return inputBytes;
      return croppedData.buffer.asUint8List();
    } catch (e) {
      debugPrint('processSignatureImage error: $e');
      return inputBytes;
    }
  }

  /// Try to add a pixel to the flood-fill queue if it's background-like.
  static void _tryAddFloodSeed(
    Uint8List pixels,
    int x,
    int y,
    int width,
    int height,
    int bgR,
    int bgG,
    int bgB,
    int tolerance,
    List<bool> visited,
    List<int> queue,
  ) {
    final idx = y * width + x;
    if (visited[idx]) return;
    final pxIdx = idx * 4;
    if (pxIdx + 3 >= pixels.length) return;

    final r = pixels[pxIdx];
    final g = pixels[pxIdx + 1];
    final b = pixels[pxIdx + 2];

    // Check if pixel is close to background color
    final dist = ((r - bgR).abs() + (g - bgG).abs() + (b - bgB).abs()) ~/ 3;
    // Also accept any very light/white pixel regardless of bg color
    final luminance = (0.299 * r + 0.587 * g + 0.114 * b).round();

    if (dist <= tolerance || luminance >= 210) {
      visited[idx] = true;
      queue.add(idx);
    }
  }

  /// Detect the dominant background color from image corners.
  static List<int> _detectBackgroundColor(
    Uint8List pixels,
    int width,
    int height,
  ) {
    final corners = [
      [0, 0],
      [width - 1, 0],
      [0, height - 1],
      [width - 1, height - 1],
      [width ~/ 2, 0],
      [0, height ~/ 2],
      [width - 1, height ~/ 2],
      [width ~/ 2, height - 1],
    ];

    int totalR = 0, totalG = 0, totalB = 0, count = 0;
    for (final corner in corners) {
      final x = corner[0].clamp(0, width - 1);
      final y = corner[1].clamp(0, height - 1);
      final idx = (y * width + x) * 4;
      if (idx + 3 < pixels.length) {
        totalR += pixels[idx];
        totalG += pixels[idx + 1];
        totalB += pixels[idx + 2];
        count++;
      }
    }

    if (count == 0) return [255, 255, 255];
    return [totalR ~/ count, totalG ~/ count, totalB ~/ count];
  }

  /// Remove isolated noise pixels (single pixels surrounded by transparent).
  static void _removeNoise(Uint8List pixels, int width, int height) {
    for (int y = 1; y < height - 1; y++) {
      for (int x = 1; x < width - 1; x++) {
        final idx = (y * width + x) * 4;
        if (pixels[idx + 3] < 20) continue; // Already transparent

        // Count opaque neighbors
        int opaqueNeighbors = 0;
        for (int dy = -1; dy <= 1; dy++) {
          for (int dx = -1; dx <= 1; dx++) {
            if (dx == 0 && dy == 0) continue;
            final nIdx = ((y + dy) * width + (x + dx)) * 4;
            if (nIdx >= 0 &&
                nIdx + 3 < pixels.length &&
                pixels[nIdx + 3] > 20) {
              opaqueNeighbors++;
            }
          }
        }

        // Isolated pixel (0-1 opaque neighbors) → remove as noise
        if (opaqueNeighbors <= 1) {
          pixels[idx + 3] = 0;
        }
      }
    }
  }

  /// Convert raw RGBA pixels to PNG bytes via canvas.
  static Future<Uint8List> _pixelsToRawPng(
    Uint8List pixels,
    int width,
    int height,
  ) async {
    final completer = Completer<ui.Image>();
    ui.decodeImageFromPixels(
      pixels,
      width,
      height,
      ui.PixelFormat.rgba8888,
      (img) => completer.complete(img),
    );
    final img = await completer.future;
    final byteData = await img.toByteData(format: ui.ImageByteFormat.png);
    return byteData!.buffer.asUint8List();
  }
}
