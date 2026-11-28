import 'package:flutter/material.dart';

/// Stub implementation for Flutter Web — dart:io is unavailable on web.
/// This file is selected by the conditional import when dart.library.io is absent.
Widget buildFileImage(
  String path, {
  double? height,
  double? width,
  BoxFit? fit,
  Color? color,
  String? semanticLabel,
}) {
  // File-path images are not supported on web — return an empty placeholder.
  return SizedBox(height: height, width: width);
}
