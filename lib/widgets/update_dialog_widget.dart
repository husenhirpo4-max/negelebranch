import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/app_version_service.dart';
import 'open_filex_web.dart' if (dart.library.io) 'open_filex_io.dart';
import 'update_file_stub.dart' if (dart.library.io) 'update_file_io.dart';

/// Shows a non-dismissible (force) or dismissible update dialog.
/// Displays current version, new version, release date, and release notes.
/// If the version has an app_url, "Update Now" opens that URL.
/// Otherwise, downloads and installs the APK.
Future<void> showUpdateDialog(
  BuildContext context, {
  required AppVersionInfo versionInfo,
}) async {
  final forceUpdate = AppVersionService.instance.isForceUpdateRequired(
    versionInfo,
  );
  await showDialog<void>(
    context: context,
    barrierDismissible: !forceUpdate,
    builder: (ctx) =>
        _UpdateDialog(versionInfo: versionInfo, forceUpdate: forceUpdate),
  );
}

/// Legacy overload for backward compatibility
Future<void> showUpdateDialogLegacy(
  BuildContext context, {
  required AppVersionConfig config,
  required bool forceUpdate,
}) async {
  await showDialog<void>(
    context: context,
    barrierDismissible: !forceUpdate,
    builder: (ctx) =>
        _LegacyUpdateDialog(config: config, forceUpdate: forceUpdate),
  );
}

class _UpdateDialog extends StatefulWidget {
  final AppVersionInfo versionInfo;
  final bool forceUpdate;

  const _UpdateDialog({required this.versionInfo, required this.forceUpdate});

  @override
  State<_UpdateDialog> createState() => _UpdateDialogState();
}

class _UpdateDialogState extends State<_UpdateDialog> {
  bool _isUpdating = false;
  double _downloadProgress = 0.0;
  String? _updateError;

  String _formatDate(DateTime dt) {
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return '${months[dt.month - 1]} ${dt.day}, ${dt.year}';
  }

  /// True if this update should open a web app URL (not download APK)
  bool get _isWebUpdate =>
      widget.versionInfo.appUrl.isNotEmpty ||
      _isRocketPreviewUrl(widget.versionInfo.apkUrl);

  /// Returns the URL to open in browser for web-based updates.
  /// Prefers app_url; falls back to apkUrl if it's a rocketpreview.app URL.
  String get _webUpdateUrl {
    if (widget.versionInfo.appUrl.isNotEmpty) {
      return widget.versionInfo.appUrl;
    }
    if (_isRocketPreviewUrl(widget.versionInfo.apkUrl)) {
      return widget.versionInfo.apkUrl;
    }
    return '';
  }

  /// Returns true if the URL is a Rocket.new published app URL (rocketpreview.app).
  /// These URLs serve the app via browser — not a raw APK binary for programmatic install.
  bool _isRocketPreviewUrl(String url) {
    if (url.isEmpty) return false;
    final lower = url.toLowerCase();
    return lower.contains('rocketpreview.app') ||
        lower.contains('builtwithrocket.new') ||
        lower.contains('preview.builtwithrocket');
  }

  Future<void> _doUpdate() async {
    if (_isWebUpdate) {
      await _openAppUrl();
    } else {
      await _downloadAndInstall();
    }
  }

  /// Open the new application URL in the browser / WebView
  Future<void> _openAppUrl() async {
    final appUrl = _webUpdateUrl;
    if (appUrl.isEmpty) {
      setState(() => _updateError = 'Application URL is not available.');
      return;
    }

    setState(() {
      _isUpdating = true;
      _updateError = null;
    });

    try {
      final uri = Uri.parse(appUrl);
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
        // Close the dialog after launching
        if (mounted) Navigator.of(context).pop();
      } else {
        setState(() {
          _isUpdating = false;
          _updateError = 'Could not open the update URL. Please try again.';
        });
      }
    } catch (e) {
      debugPrint('_openAppUrl error: $e');
      if (mounted) {
        setState(() {
          _isUpdating = false;
          _updateError = 'Failed to open update URL. Please try again.';
        });
      }
    }
  }

  Future<void> _downloadAndInstall() async {
    if (kIsWeb) return; // APK install is Android-only

    final apkUrl = widget.versionInfo.apkUrl;
    if (apkUrl.isEmpty) {
      setState(() => _updateError = 'Download URL is not available.');
      return;
    }

    // ── Guard: rocketpreview.app URLs must be opened in browser, not downloaded ──
    if (_isRocketPreviewUrl(apkUrl)) {
      await _openAppUrl();
      return;
    }

    // ── Guard: reject known non-APK URLs ──────────────────────────────────
    if (_isWebAppUrl(apkUrl)) {
      setState(
        () => _updateError =
            'Update package is temporarily unavailable. '
            'The configured URL does not point to a valid APK file. '
            'Please contact your administrator.',
      );
      return;
    }

    setState(() {
      _isUpdating = true;
      _downloadProgress = 0.0;
      _updateError = null;
    });

    try {
      final dir = await getTemporaryDirectory();
      final savePath =
          '${dir.path}/daily_activity_v${widget.versionInfo.versionName}.apk';

      final dio = Dio();

      // ── Step 1: HEAD request to verify content-type before downloading ──
      try {
        final headResp = await dio.head(
          apkUrl,
          options: Options(
            receiveTimeout: const Duration(seconds: 30),
            headers: {'Cache-Control': 'no-cache'},
            followRedirects: true,
            maxRedirects: 5,
          ),
        );
        final contentType =
            headResp.headers.value('content-type')?.toLowerCase() ?? '';
        if (_isHtmlContentType(contentType)) {
          if (mounted) {
            setState(() {
              _isUpdating = false;
              _updateError =
                  'Update package is temporarily unavailable. '
                  'The server returned a web page instead of an APK file. '
                  'Please try again later or contact your administrator.';
            });
          }
          return;
        }
      } catch (_) {
        // HEAD not supported by all servers — proceed to full download with validation
      }

      // ── Step 2: Download the APK ─────────────────────────────────────────
      await dio.download(
        apkUrl,
        savePath,
        onReceiveProgress: (received, total) {
          if (total > 0 && mounted) {
            setState(() => _downloadProgress = received / total);
          }
        },
        options: Options(
          receiveTimeout: const Duration(minutes: 10),
          headers: {'Cache-Control': 'no-cache'},
          followRedirects: true,
          maxRedirects: 5,
        ),
      );

      if (!mounted) return;

      // ── Step 3: Validate the downloaded file is a real APK ───────────────
      final validationError = await validateDownloadedApk(savePath);
      if (validationError != null) {
        // Delete the invalid file so it doesn't get installed
        await deleteFileIfExists(savePath);

        if (mounted) {
          setState(() {
            _isUpdating = false;
            _updateError = validationError;
          });
        }
        return;
      }

      // ── Step 4: Launch Android package installer ─────────────────────────
      await openApkFile(savePath);
    } catch (e) {
      debugPrint('APK download/install error: $e');
      if (mounted) {
        setState(() {
          _isUpdating = false;
          _updateError =
              'Download failed. Please check your connection and try again.';
        });
      }
      return;
    }

    if (mounted) {
      setState(() {
        _isUpdating = false;
        _downloadProgress = 1.0;
      });
    }
  }

  /// Returns true if the URL looks like a web app / preview URL (not an APK).
  /// IMPORTANT: File size is NEVER used to determine APK validity.
  /// Only URL structure and content-type are checked.
  bool _isWebAppUrl(String url) {
    final lower = url.toLowerCase();
    // Reject Rocket.new editor/preview URLs (these serve HTML, not APK binaries)
    if (lower.contains('builtwithrocket.new')) return true;
    if (lower.contains('preview.builtwithrocket')) return true;
    if (lower.contains('rocketpreview.app')) return true;
    // Reject URLs that clearly return HTML pages
    if (lower.endsWith('.html') || lower.endsWith('.htm')) return true;
    return false;
  }

  /// Returns true if the content-type header indicates HTML/JSON (not APK).
  bool _isHtmlContentType(String contentType) {
    return contentType.contains('text/html') ||
        contentType.contains('application/json') ||
        contentType.contains('text/plain') ||
        contentType.contains('text/javascript');
  }

  @override
  Widget build(BuildContext context) {
    final releaseNoteLines = widget.versionInfo.releaseNotes
        .split('\n')
        .where((l) => l.trim().isNotEmpty)
        .toList();

    return PopScope(
      canPop: !widget.forceUpdate,
      child: Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        elevation: 8,
        child: Container(
          constraints: const BoxConstraints(maxWidth: 380),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            color: Colors.white,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // ── Header ──
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 24),
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    colors: [Color(0xFFFF8C00), Color(0xFFE65100)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
                ),
                child: Column(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.white.withAlpha(40),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.system_update_rounded,
                        color: Colors.white,
                        size: 40,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      widget.forceUpdate
                          ? 'Required Update'
                          : 'New Version Available',
                      style: GoogleFonts.inter(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      widget.versionInfo.appName,
                      style: GoogleFonts.inter(
                        fontSize: 13,
                        color: Colors.white.withAlpha(220),
                      ),
                    ),
                  ],
                ),
              ),

              // ── Body ──
              Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Version + date info card
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF5F5F5),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Column(
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Column(
                                  children: [
                                    Text(
                                      'Current Version',
                                      style: GoogleFonts.inter(
                                        fontSize: 11,
                                        color: const Color(0xFF9E9E9E),
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      AppVersionService.currentVersionName,
                                      style: GoogleFonts.inter(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w600,
                                        color: const Color(0xFF616161),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.all(6),
                                decoration: const BoxDecoration(
                                  color: Color(0xFFFF8C00),
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(
                                  Icons.arrow_forward_rounded,
                                  color: Colors.white,
                                  size: 14,
                                ),
                              ),
                              Expanded(
                                child: Column(
                                  children: [
                                    Text(
                                      'New Version',
                                      style: GoogleFonts.inter(
                                        fontSize: 11,
                                        color: const Color(0xFF9E9E9E),
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      widget.versionInfo.versionName,
                                      style: GoogleFonts.inter(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w700,
                                        color: const Color(0xFFFF8C00),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const Icon(
                                Icons.calendar_today_rounded,
                                size: 12,
                                color: Color(0xFF9E9E9E),
                              ),
                              const SizedBox(width: 4),
                              Text(
                                'Released: ${_formatDate(widget.versionInfo.createdAt)}',
                                style: GoogleFonts.inter(
                                  fontSize: 11,
                                  color: const Color(0xFF9E9E9E),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Web update info
                    if (_isWebUpdate) ...[
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFE8F5E9),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: const Color(0xFFA5D6A7)),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.open_in_browser_rounded,
                              color: Color(0xFF2E7D32),
                              size: 16,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Tap "Update Now" to open the new version of the application.',
                                style: GoogleFonts.inter(
                                  fontSize: 12,
                                  color: const Color(0xFF2E7D32),
                                  fontWeight: FontWeight.w500,
                                  height: 1.4,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                    ],

                    // Force update warning
                    if (widget.forceUpdate) ...[
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFF3E0),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: const Color(0xFFFF8C00)),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.warning_amber_rounded,
                              color: Color(0xFFFF8C00),
                              size: 16,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Your Daily Activity application version is outdated. Please update to continue using the application.',
                                style: GoogleFonts.inter(
                                  fontSize: 12,
                                  color: const Color(0xFFE65100),
                                  fontWeight: FontWeight.w500,
                                  height: 1.4,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                    ],

                    // Release notes
                    if (releaseNoteLines.isNotEmpty) ...[
                      Text(
                        'What\'s New:',
                        style: GoogleFonts.inter(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: const Color(0xFF424242),
                        ),
                      ),
                      const SizedBox(height: 8),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxHeight: 120),
                        child: SingleChildScrollView(
                          child: Column(
                            children: releaseNoteLines
                                .map(
                                  (line) => Padding(
                                    padding: const EdgeInsets.only(bottom: 4),
                                    child: Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        const Padding(
                                          padding: EdgeInsets.only(top: 5),
                                          child: Icon(
                                            Icons.check_circle_rounded,
                                            color: Color(0xFFFF8C00),
                                            size: 13,
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        Expanded(
                                          child: Text(
                                            line.replaceAll(
                                              RegExp(r'^[-•*]\s*'),
                                              '',
                                            ),
                                            style: GoogleFonts.inter(
                                              fontSize: 13,
                                              color: const Color(0xFF616161),
                                              height: 1.4,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                )
                                .toList(),
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                    ] else ...[
                      Text(
                        'A new version of Daily Activity is available. Please update your application to continue using the latest features and improvements.',
                        style: GoogleFonts.inter(
                          fontSize: 13,
                          color: const Color(0xFF616161),
                          height: 1.5,
                        ),
                      ),
                      const SizedBox(height: 14),
                    ],

                    // Download progress bar (APK only)
                    if (_isUpdating && !_isWebUpdate) ...[
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                'Downloading update...',
                                style: GoogleFonts.inter(
                                  fontSize: 12,
                                  color: const Color(0xFF616161),
                                ),
                              ),
                              Text(
                                '${(_downloadProgress * 100).toStringAsFixed(0)}%',
                                style: GoogleFonts.inter(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: const Color(0xFFFF8C00),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(4),
                            child: LinearProgressIndicator(
                              value: _downloadProgress,
                              backgroundColor: const Color(0xFFE0E0E0),
                              valueColor: const AlwaysStoppedAnimation<Color>(
                                Color(0xFFFF8C00),
                              ),
                              minHeight: 6,
                            ),
                          ),
                          const SizedBox(height: 14),
                        ],
                      ),
                    ],

                    // Error message
                    if (_updateError != null) ...[
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFEBEE),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: const Color(0xFFEF9A9A)),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.error_outline_rounded,
                              color: Color(0xFFE53935),
                              size: 16,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                _updateError!,
                                style: GoogleFonts.inter(
                                  fontSize: 12,
                                  color: const Color(0xFFE53935),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                    ],

                    // Update Now button
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: _isUpdating ? null : _doUpdate,
                        icon: _isUpdating
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : Icon(
                                _isWebUpdate
                                    ? Icons.open_in_browser_rounded
                                    : Icons.download_rounded,
                                size: 18,
                              ),
                        label: Text(
                          _isUpdating
                              ? (_isWebUpdate ? 'Opening...' : 'Downloading...')
                              : 'Update Now',
                          style: GoogleFonts.inter(
                            fontWeight: FontWeight.w700,
                            fontSize: 15,
                            letterSpacing: 0.5,
                          ),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFFFF8C00),
                          foregroundColor: Colors.white,
                          disabledBackgroundColor: const Color(
                            0xFFFF8C00,
                          ).withAlpha(150),
                          disabledForegroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                          elevation: 2,
                        ),
                      ),
                    ),

                    // Later button (only if not force update)
                    if (!widget.forceUpdate) ...[
                      const SizedBox(height: 10),
                      SizedBox(
                        width: double.infinity,
                        child: TextButton(
                          onPressed: _isUpdating
                              ? null
                              : () => Navigator.of(context).pop(),
                          child: Text(
                            'Later',
                            style: GoogleFonts.inter(
                              color: const Color(0xFF9E9E9E),
                              fontSize: 14,
                              letterSpacing: 0.5,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Legacy dialog for backward compatibility
class _LegacyUpdateDialog extends StatelessWidget {
  final AppVersionConfig config;
  final bool forceUpdate;

  const _LegacyUpdateDialog({required this.config, required this.forceUpdate});

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !forceUpdate,
      child: Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        elevation: 8,
        child: Container(
          constraints: const BoxConstraints(maxWidth: 360),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            color: Colors.white,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 24),
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    colors: [Color(0xFFFF8C00), Color(0xFFE65100)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
                ),
                child: Column(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.white.withAlpha(40),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.system_update_rounded,
                        color: Colors.white,
                        size: 40,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'New Update Available',
                      style: GoogleFonts.inter(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Version ${config.latestVersion}',
                      style: GoogleFonts.inter(
                        fontSize: 13,
                        color: Colors.white.withAlpha(220),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      config.updateDescription,
                      style: GoogleFonts.inter(
                        fontSize: 14,
                        color: const Color(0xFF424242),
                        height: 1.5,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    if (forceUpdate) ...[
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFF3E0),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: const Color(0xFFFF8C00)),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.warning_amber_rounded,
                              color: Color(0xFFFF8C00),
                              size: 16,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Update required to continue using the app.',
                                style: GoogleFonts.inter(
                                  fontSize: 12,
                                  color: const Color(0xFFE65100),
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 20),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: config.apkDownloadUrl.isNotEmpty
                            ? () async {
                                try {
                                  final uri = Uri.parse(config.apkDownloadUrl);
                                  if (await canLaunchUrl(uri)) {
                                    await launchUrl(
                                      uri,
                                      mode: LaunchMode.externalApplication,
                                    );
                                  }
                                } catch (_) {}
                              }
                            : null,
                        icon: const Icon(Icons.download_rounded, size: 18),
                        label: Text(
                          'Update Now',
                          style: GoogleFonts.inter(
                            fontWeight: FontWeight.w700,
                            fontSize: 15,
                          ),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFFFF8C00),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                          elevation: 2,
                        ),
                      ),
                    ),
                    if (!forceUpdate) ...[
                      const SizedBox(height: 10),
                      SizedBox(
                        width: double.infinity,
                        child: TextButton(
                          onPressed: () => Navigator.of(context).pop(),
                          child: Text(
                            'Later',
                            style: GoogleFonts.inter(
                              color: const Color(0xFF9E9E9E),
                              fontSize: 14,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
