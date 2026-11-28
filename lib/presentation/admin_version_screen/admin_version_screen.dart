import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:file_picker/file_picker.dart';
import '../../services/app_version_service.dart';
import 'admin_version_file_stub.dart'
    if (dart.library.io) 'admin_version_file_io.dart';

class AdminVersionScreen extends StatefulWidget {
  const AdminVersionScreen({super.key});

  @override
  State<AdminVersionScreen> createState() => _AdminVersionScreenState();
}

class _AdminVersionScreenState extends State<AdminVersionScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  // Form fields
  final _formKey = GlobalKey<FormState>();
  final _versionNameController = TextEditingController();
  final _versionCodeController = TextEditingController();
  final _releaseNotesController = TextEditingController();
  final _apkUrlController = TextEditingController();
  final _appUrlController = TextEditingController();
  final _minVersionController = TextEditingController();
  bool _forceUpdate = false;
  bool _isSaving = false;
  bool _isUploading = false;
  bool _isValidatingUrl = false;
  double _uploadProgress = 0.0;
  String? _errorMessage;
  String? _successMessage;

  // History
  List<AppVersionInfo> _versionHistory = [];
  bool _isLoadingHistory = false;

  // Latest version info
  AppVersionInfo? _latestVersion;
  AppVersionInfo? _currentActiveVersion;

  /// True only when the logged-in user is hussienh
  bool get _isHussienh => AppVersionService.instance.isAuthorizedUser;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _loadData();
  }

  @override
  void dispose() {
    _tabController.dispose();
    _versionNameController.dispose();
    _versionCodeController.dispose();
    _releaseNotesController.dispose();
    _apkUrlController.dispose();
    _appUrlController.dispose();
    _minVersionController.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    setState(() => _isLoadingHistory = true);
    try {
      final latest = await AppVersionService.instance.fetchLatestVersion();
      final active = await AppVersionService.instance
          .fetchCurrentActiveVersion();
      final history = await AppVersionService.instance.fetchVersionHistory();
      if (mounted) {
        setState(() {
          _latestVersion = latest;
          _currentActiveVersion = active;
          _versionHistory = history;
          _isLoadingHistory = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoadingHistory = false);
    }
  }

  Future<void> _saveVersion() async {
    if (!_isHussienh) {
      setState(() {
        _errorMessage =
            'Access Denied. Only hussienh is authorized to publish application updates.';
      });
      return;
    }

    if (!_formKey.currentState!.validate()) return;

    // Validate app URL if provided
    final appUrl = _appUrlController.text.trim();
    if (appUrl.isNotEmpty) {
      setState(() => _isValidatingUrl = true);
      final isValid = _isValidUrl(appUrl);
      setState(() => _isValidatingUrl = false);
      if (!isValid) {
        setState(
          () => _errorMessage =
              'The Application URL is not a valid URL. Please check and try again.',
        );
        return;
      }
    }

    // Guard: reject Rocket.new preview URLs as APK download URL
    final apkUrl = _apkUrlController.text.trim();
    if (apkUrl.isNotEmpty && AppVersionService.isWebAppUrl(apkUrl)) {
      setState(() {
        _errorMessage =
            'The APK Download URL appears to be a web application URL '
            '(e.g. a Rocket.new preview page), not an APK binary.\n\n'
            'Please provide a direct link to the .apk file stored in '
            'Supabase storage. The web application URL should be entered '
            'in the "Application URL" field above instead.';
      });
      return;
    }

    setState(() {
      _isSaving = true;
      _errorMessage = null;
      _successMessage = null;
    });

    final versionCode = int.tryParse(_versionCodeController.text.trim()) ?? 0;
    final minVersion = int.tryParse(_minVersionController.text.trim()) ?? 1;

    final info = AppVersionInfo(
      id: '',
      appName: 'Daily Activity',
      versionCode: versionCode,
      versionName: _versionNameController.text.trim(),
      apkDownloadUrl: apkUrl,
      appUrl: appUrl,
      releaseNotes: _releaseNotesController.text.trim(),
      forceUpdate: _forceUpdate,
      minimumSupportedVersion: minVersion,
      createdAt: DateTime.now(),
    );

    try {
      final success = await AppVersionService.instance.insertVersion(info);
      if (mounted) {
        setState(() {
          _isSaving = false;
          if (success) {
            _successMessage =
                'Version ${info.versionName} (code: $versionCode) published successfully!';
            _versionNameController.clear();
            _versionCodeController.clear();
            _releaseNotesController.clear();
            _apkUrlController.clear();
            _appUrlController.clear();
            _minVersionController.clear();
            _forceUpdate = false;
          } else {
            _errorMessage = 'Failed to save version. Please try again.';
          }
        });
        if (success) _loadData();
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isSaving = false;
          _errorMessage = e.toString().replaceFirst('Exception: ', '');
        });
      }
    }
  }

  bool _isValidUrl(String url) {
    try {
      final uri = Uri.parse(url);
      return uri.hasScheme &&
          (uri.scheme == 'http' || uri.scheme == 'https') &&
          uri.host.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  Future<void> _pickAndUploadApk() async {
    if (!_isHussienh) {
      setState(() {
        _errorMessage =
            'Access Denied. Only hussienh is authorized to publish application updates.';
      });
      return;
    }

    setState(() {
      _isUploading = true;
      _uploadProgress = 0.0;
      _errorMessage = null;
      _successMessage = null;
    });

    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['apk'],
        withData: true,
      );

      if (result == null || result.files.isEmpty) {
        setState(() => _isUploading = false);
        return;
      }

      final file = result.files.first;

      // Validate file type
      if (!file.name.toLowerCase().endsWith('.apk')) {
        setState(() {
          _isUploading = false;
          _errorMessage = 'Invalid file type. Please select an .apk file.';
        });
        return;
      }

      // Try bytes first (web), then File.readAsBytes (mobile/desktop)
      List<int> bytes;
      if (file.bytes != null && file.bytes!.isNotEmpty) {
        bytes = file.bytes!;
      } else if (!kIsWeb && file.path != null) {
        bytes = await _readFileBytes(file.path!);
      } else {
        setState(() {
          _isUploading = false;
          _errorMessage = 'Could not read file bytes. Please try again.';
        });
        return;
      }

      if (bytes.isEmpty) {
        setState(() {
          _isUploading = false;
          _errorMessage =
              'File appears to be empty. Please select a valid APK.';
        });
        return;
      }

      // Validate file size: max 100 MB
      const maxBytes = 100 * 1024 * 1024; // 100 MB
      if (bytes.length > maxBytes) {
        final sizeMb = (bytes.length / (1024 * 1024)).toStringAsFixed(1);
        setState(() {
          _isUploading = false;
          _errorMessage =
              'File too large: ${sizeMb}MB. Maximum allowed size is 100MB.';
        });
        return;
      }

      setState(() => _uploadProgress = 0.3);

      final fileName = file.name.isNotEmpty ? file.name : 'daily-activity.apk';
      final publicUrl = await AppVersionService.instance.uploadApkToStorage(
        fileBytes: bytes,
        fileName: fileName,
      );

      setState(() => _uploadProgress = 1.0);

      if (publicUrl != null) {
        setState(() {
          _apkUrlController.text = publicUrl;
          _isUploading = false;
          _uploadProgress = 0.0;
          final sizeMb = (bytes.length / (1024 * 1024)).toStringAsFixed(2);
          _successMessage =
              'APK uploaded successfully! Size: ${sizeMb}MB. URL auto-filled below.';
        });
      } else {
        setState(() {
          _isUploading = false;
          _uploadProgress = 0.0;
          _errorMessage = 'Upload failed. Could not get public URL.';
        });
      }
    } catch (e) {
      setState(() {
        _isUploading = false;
        _uploadProgress = 0.0;
        _errorMessage = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Future<List<int>> _readFileBytes(String path) async {
    return await readFileBytesNative(path);
  }

  Future<void> _confirmRollback(AppVersionInfo version) async {
    if (!_isHussienh) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            const Icon(Icons.history_rounded, color: Color(0xFFFF8C00)),
            const SizedBox(width: 8),
            Text(
              'Confirm Rollback',
              style: GoogleFonts.inter(fontWeight: FontWeight.w700),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Roll back to version ${version.versionName} (code: ${version.versionCode})?',
              style: GoogleFonts.inter(fontSize: 13),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFFFFF3E0),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: const Color(0xFFFF8C00)),
              ),
              child: Text(
                'This will make v${version.versionName} the active version. '
                'All users will be prompted to update to this version. '
                'No employee, activity, or report data will be affected.',
                style: GoogleFonts.inter(
                  fontSize: 12,
                  color: const Color(0xFF5D4037),
                  height: 1.4,
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton.icon(
            onPressed: () => Navigator.pop(ctx, true),
            icon: const Icon(Icons.history_rounded, size: 16),
            label: const Text('Confirm Rollback'),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFFF8C00),
              foregroundColor: Colors.white,
            ),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      final success = await AppVersionService.instance.rollbackToVersion(
        version.id,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              success
                  ? 'Rolled back to v${version.versionName} successfully!'
                  : 'Rollback failed. Please try again.',
            ),
            backgroundColor: success ? Colors.green : Colors.red,
          ),
        );
        if (success) _loadData();
      }
    }
  }

  Future<void> _confirmDelete(AppVersionInfo version) async {
    if (!_isHussienh) return;

    final isCurrentActive = _currentActiveVersion?.id == version.id;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            const Icon(Icons.delete_rounded, color: Colors.red),
            const SizedBox(width: 8),
            Text(
              'Delete Version',
              style: GoogleFonts.inter(fontWeight: FontWeight.w700),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Delete version ${version.versionName} (code: ${version.versionCode})?',
              style: GoogleFonts.inter(fontSize: 13),
            ),
            const SizedBox(height: 10),
            if (isCurrentActive)
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFEBEE),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.red.shade300),
                ),
                child: Text(
                  '⚠️ This is the CURRENT ACTIVE version. '
                  'Deleting it will automatically activate the previous valid version.',
                  style: GoogleFonts.inter(
                    fontSize: 12,
                    color: Colors.red.shade700,
                    height: 1.4,
                  ),
                ),
              )
            else
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.grey.shade100,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  'This action cannot be undone. Version history record will be removed.',
                  style: GoogleFonts.inter(
                    fontSize: 12,
                    color: Colors.grey.shade700,
                    height: 1.4,
                  ),
                ),
              ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton.icon(
            onPressed: () => Navigator.pop(ctx, true),
            icon: const Icon(Icons.delete_rounded, size: 16),
            label: const Text('Delete'),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            ),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      final result = await AppVersionService.instance.deleteVersion(version.id);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              result['message'] ??
                  (result['success'] == true
                      ? 'Version deleted successfully'
                      : 'Failed to delete version'),
            ),
            backgroundColor: result['success'] == true
                ? Colors.green
                : Colors.red,
          ),
        );
        if (result['success'] == true) _loadData();
      }
    }
  }

  Future<void> _setCurrentVersion(AppVersionInfo version) async {
    if (!_isHussienh) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          'Set as Current Version',
          style: GoogleFonts.inter(fontWeight: FontWeight.w700),
        ),
        content: Text(
          'Set v${version.versionName} (code: ${version.versionCode}) as the current active version?',
          style: GoogleFonts.inter(fontSize: 13),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFFF8C00),
              foregroundColor: Colors.white,
            ),
            child: const Text('Set Current'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      final success = await AppVersionService.instance.setCurrentVersion(
        version.id,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              success
                  ? 'v${version.versionName} is now the current active version!'
                  : 'Failed to set current version.',
            ),
            backgroundColor: success ? Colors.green : Colors.red,
          ),
        );
        if (success) _loadData();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_isHussienh) {
      return Scaffold(
        appBar: AppBar(
          title: Text(
            'Version Management',
            style: GoogleFonts.inter(fontWeight: FontWeight.w700),
          ),
          backgroundColor: const Color(0xFFFF8C00),
          foregroundColor: Colors.white,
        ),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(
                  Icons.lock_outline_rounded,
                  size: 64,
                  color: Color(0xFFBDBDBD),
                ),
                const SizedBox(height: 20),
                Text(
                  'Access Denied',
                  style: GoogleFonts.inter(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF424242),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'Only hussienh is authorized to manage application versions.',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.inter(
                    fontSize: 14,
                    color: const Color(0xFF757575),
                    height: 1.5,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: const Color(0xFFF5F5F5),
      appBar: AppBar(
        title: Text(
          'App Version Management',
          style: GoogleFonts.inter(
            fontWeight: FontWeight.w700,
            fontSize: 17,
            color: Colors.white,
          ),
        ),
        backgroundColor: const Color(0xFFFF8C00),
        foregroundColor: Colors.white,
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            onPressed: _loadData,
            tooltip: 'Refresh',
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: Colors.white,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white70,
          labelStyle: GoogleFonts.inter(
            fontWeight: FontWeight.w600,
            fontSize: 13,
          ),
          tabs: const [
            Tab(text: 'Publish Update'),
            Tab(text: 'Version History'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [_buildPublishTab(), _buildHistoryTab()],
      ),
    );
  }

  Widget _buildPublishTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildCurrentVersionCard(),
            const SizedBox(height: 20),
            Text(
              'Publish New Version',
              style: GoogleFonts.inter(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: const Color(0xFF212121),
              ),
            ),
            const SizedBox(height: 16),
            _buildLabel('Version Name *  (e.g. 1.1.0)'),
            const SizedBox(height: 6),
            TextFormField(
              controller: _versionNameController,
              decoration: _inputDecoration(
                hint: 'e.g. 1.1.0',
                icon: Icons.tag_rounded,
              ),
              validator: (v) => (v == null || v.trim().isEmpty)
                  ? 'Version name is required'
                  : null,
            ),
            const SizedBox(height: 14),
            _buildLabel('Version Code *  (integer, must be > current)'),
            const SizedBox(height: 6),
            TextFormField(
              controller: _versionCodeController,
              keyboardType: TextInputType.number,
              decoration: _inputDecoration(
                hint: 'e.g. 2',
                icon: Icons.numbers_rounded,
              ),
              validator: (v) {
                if (v == null || v.trim().isEmpty) {
                  return 'Version code is required';
                }
                final code = int.tryParse(v.trim());
                if (code == null || code <= 0) {
                  return 'Enter a valid positive integer';
                }
                return null;
              },
            ),
            const SizedBox(height: 14),

            // ── NEW: Application URL field ──────────────────────────────
            _buildLabel('Application URL (for web app updates)'),
            const SizedBox(height: 4),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xFFE8F5E9),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: const Color(0xFFA5D6A7)),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.info_outline_rounded,
                    color: Color(0xFF2E7D32),
                    size: 16,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Enter the new Rocket application URL (e.g. https://preview.builtwithrocket.new/apk-81w4?rk_owner=true&p=c). Existing users will be redirected to this URL when they tap "Update Now".',
                      style: GoogleFonts.inter(
                        fontSize: 11,
                        color: const Color(0xFF2E7D32),
                        height: 1.4,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            TextFormField(
              controller: _appUrlController,
              keyboardType: TextInputType.url,
              decoration: _inputDecoration(
                hint: 'https://preview.builtwithrocket.new/apk-...',
                icon: Icons.open_in_browser_rounded,
              ),
            ),
            const SizedBox(height: 14),

            // ── END: Application URL field ──────────────────────────────
            _buildLabel('APK File (max 100 MB)'),
            const SizedBox(height: 6),
            _buildApkUploadSection(),
            const SizedBox(height: 14),
            _buildLabel('APK Download URL (optional if using App URL above)'),
            const SizedBox(height: 6),
            TextFormField(
              controller: _apkUrlController,
              keyboardType: TextInputType.url,
              decoration: _inputDecoration(
                hint: 'https://...daily-activity-v1.1.0.apk',
                icon: Icons.link_rounded,
              ),
            ),
            const SizedBox(height: 14),
            _buildLabel('Release Notes'),
            const SizedBox(height: 6),
            TextFormField(
              controller: _releaseNotesController,
              maxLines: 5,
              decoration: _inputDecoration(
                hint: '- Bug fixes\n- Performance improvement\n- New features',
                icon: Icons.description_outlined,
              ),
            ),
            const SizedBox(height: 14),
            _buildLabel('Minimum Supported Version Code'),
            const SizedBox(height: 6),
            TextFormField(
              controller: _minVersionController,
              keyboardType: TextInputType.number,
              decoration: _inputDecoration(
                hint: 'e.g. 1 (leave blank to use 1)',
                icon: Icons.shield_outlined,
              ),
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFFE0E0E0)),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.lock_outline_rounded,
                    color: Color(0xFFFF8C00),
                    size: 20,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Force Update',
                          style: GoogleFonts.inter(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: const Color(0xFF212121),
                          ),
                        ),
                        Text(
                          _forceUpdate
                              ? 'Users cannot use the app until they update.'
                              : 'Users can skip the update and continue.',
                          style: GoogleFonts.inter(
                            fontSize: 12,
                            color: const Color(0xFF757575),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Switch(
                    value: _forceUpdate,
                    onChanged: (v) => setState(() => _forceUpdate = v),
                    activeThumbColor: const Color(0xFFFF8C00),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            if (_errorMessage != null)
              _buildMessage(_errorMessage!, isError: true),
            if (_successMessage != null)
              _buildMessage(_successMessage!, isError: false),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: (_isSaving || _isValidatingUrl)
                    ? null
                    : _saveVersion,
                icon: (_isSaving || _isValidatingUrl)
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.publish_rounded, size: 18),
                label: Text(
                  _isValidatingUrl
                      ? 'Validating URL...'
                      : (_isSaving ? 'Publishing...' : 'Publish New Version'),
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
            const SizedBox(height: 32),
          ],
        ),
      ),
    );
  }

  Widget _buildApkUploadSection() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: const Color(0xFFFF8C00),
          style: BorderStyle.solid,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.cloud_upload_outlined,
                color: Color(0xFFFF8C00),
                size: 20,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Upload APK to app-releases bucket (max 100 MB)',
                  style: GoogleFonts.inter(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: const Color(0xFF424242),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Select your .apk file (up to 100 MB). The download URL will be auto-filled after upload.',
            style: GoogleFonts.inter(
              fontSize: 12,
              color: const Color(0xFF757575),
              height: 1.4,
            ),
          ),
          const SizedBox(height: 12),
          if (_isUploading && _uploadProgress > 0) ...[
            LinearProgressIndicator(
              value: _uploadProgress,
              backgroundColor: Colors.grey.shade200,
              valueColor: const AlwaysStoppedAnimation<Color>(
                Color(0xFFFF8C00),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Uploading APK... ${(_uploadProgress * 100).toInt()}%',
              style: GoogleFonts.inter(
                fontSize: 12,
                color: const Color(0xFFFF8C00),
              ),
            ),
            const SizedBox(height: 8),
          ],
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: _isUploading ? null : _pickAndUploadApk,
              icon: _isUploading
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.upload_file_rounded, size: 18),
              label: Text(
                _isUploading ? 'Uploading APK...' : 'Upload APK',
                style: GoogleFonts.inter(
                  fontWeight: FontWeight.w600,
                  fontSize: 14,
                ),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFFF8C00),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
                elevation: 1,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCurrentVersionCard() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF3E0),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFFF8C00)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.info_outline_rounded,
                color: Color(0xFFFF8C00),
                size: 20,
              ),
              const SizedBox(width: 8),
              Text(
                'Version Status',
                style: GoogleFonts.inter(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: const Color(0xFF5D4037),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          _buildVersionRow(
            'Installed (current APK)',
            '${AppVersionService.currentVersionName} (code: ${AppVersionService.currentVersionCode})',
          ),
          if (_currentActiveVersion != null)
            _buildVersionRow(
              'Active on server',
              'v${_currentActiveVersion!.versionName} (code: ${_currentActiveVersion!.versionCode})',
            ),
          if (_latestVersion != null) ...[
            _buildVersionRow(
              'Latest published',
              'v${_latestVersion!.versionName} (code: ${_latestVersion!.versionCode})',
            ),
            _buildVersionRow(
              'Force Update',
              _latestVersion!.forceUpdate ? 'ON ⚠️' : 'OFF ✅',
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildVersionRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        children: [
          Text(
            '$label: ',
            style: GoogleFonts.inter(
              fontSize: 12,
              color: const Color(0xFF795548),
              fontWeight: FontWeight.w500,
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: GoogleFonts.inter(
                fontSize: 12,
                color: const Color(0xFF5D4037),
                fontWeight: FontWeight.w600,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHistoryTab() {
    if (_isLoadingHistory) {
      return const Center(
        child: CircularProgressIndicator(color: Color(0xFFFF8C00)),
      );
    }
    if (_versionHistory.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(
              Icons.history_rounded,
              size: 48,
              color: Color(0xFFBDBDBD),
            ),
            const SizedBox(height: 12),
            Text(
              'No version history yet.',
              style: GoogleFonts.inter(
                fontSize: 14,
                color: const Color(0xFF9E9E9E),
              ),
            ),
          ],
        ),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: _versionHistory.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (context, index) {
        final v = _versionHistory[index];
        final isActive = _currentActiveVersion?.id == v.id;
        final isLatest = index == 0;
        return _buildVersionCard(v, isActive: isActive, isLatest: isLatest);
      },
    );
  }

  Widget _buildVersionCard(
    AppVersionInfo v, {
    required bool isActive,
    required bool isLatest,
  }) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: isActive ? const Color(0xFFFF8C00) : const Color(0xFFE0E0E0),
          width: isActive ? 2 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: isActive
                      ? const Color(0xFFFF8C00)
                      : const Color(0xFFEEEEEE),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  'v${v.versionName}',
                  style: GoogleFonts.inter(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: isActive ? Colors.white : const Color(0xFF616161),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                'Code: ${v.versionCode}',
                style: GoogleFonts.inter(
                  fontSize: 12,
                  color: const Color(0xFF9E9E9E),
                ),
              ),
              const Spacer(),
              if (isActive)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFE8F5E9),
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(color: Colors.green.shade300),
                  ),
                  child: Text(
                    'ACTIVE',
                    style: GoogleFonts.inter(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: Colors.green.shade700,
                    ),
                  ),
                ),
              if (!isActive && isLatest) ...[
                const SizedBox(width: 4),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFF3E0),
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(color: const Color(0xFFFF8C00)),
                  ),
                  child: Text(
                    'LATEST',
                    style: GoogleFonts.inter(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: const Color(0xFFFF8C00),
                    ),
                  ),
                ),
              ],
              if (v.forceUpdate) ...[
                const SizedBox(width: 4),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFEBEE),
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(color: Colors.red.shade300),
                  ),
                  child: Text(
                    'FORCE',
                    style: GoogleFonts.inter(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: Colors.red,
                    ),
                  ),
                ),
              ],
            ],
          ),
          if (v.releaseNotes.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              v.releaseNotes,
              style: GoogleFonts.inter(
                fontSize: 12,
                color: const Color(0xFF757575),
                height: 1.5,
              ),
              maxLines: 4,
              overflow: TextOverflow.ellipsis,
            ),
          ],
          const SizedBox(height: 6),
          Text(
            _formatDate(v.createdAt),
            style: GoogleFonts.inter(
              fontSize: 11,
              color: const Color(0xFFBDBDBD),
            ),
          ),
          // Show App URL if available
          if (v.appUrl.isNotEmpty) ...[
            const SizedBox(height: 4),
            Row(
              children: [
                const Icon(
                  Icons.open_in_browser_rounded,
                  size: 12,
                  color: Color(0xFF2E7D32),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    'App URL: ${v.appUrl.length > 55 ? '${v.appUrl.substring(0, 55)}...' : v.appUrl}',
                    style: GoogleFonts.inter(
                      fontSize: 10,
                      color: Colors.green.shade600,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ],
          if (v.apkDownloadUrl.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              'APK: ${v.apkDownloadUrl.length > 60 ? '${v.apkDownloadUrl.substring(0, 60)}...' : v.apkDownloadUrl}',
              style: GoogleFonts.inter(
                fontSize: 10,
                color: Colors.blue.shade400,
              ),
            ),
          ],
          const SizedBox(height: 10),
          const Divider(height: 1),
          const SizedBox(height: 8),
          // Action buttons
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              if (!isActive)
                _versionActionBtn(
                  icon: Icons.check_circle_outline_rounded,
                  label: 'Set Current',
                  color: Colors.green,
                  onTap: () => _setCurrentVersion(v),
                ),
              if (!isActive)
                _versionActionBtn(
                  icon: Icons.history_rounded,
                  label: 'Rollback',
                  color: const Color(0xFFFF8C00),
                  onTap: () => _confirmRollback(v),
                ),
              if (v.appUrl.isNotEmpty)
                _versionActionBtn(
                  icon: Icons.open_in_browser_rounded,
                  label: 'Open App URL',
                  color: Colors.green,
                  onTap: () {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('App URL: ${v.appUrl}'),
                        duration: const Duration(seconds: 4),
                      ),
                    );
                  },
                ),
              if (v.apkDownloadUrl.isNotEmpty)
                _versionActionBtn(
                  icon: Icons.download_rounded,
                  label: 'Download APK',
                  color: Colors.blue,
                  onTap: () {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('APK URL: ${v.apkDownloadUrl}'),
                        duration: const Duration(seconds: 4),
                      ),
                    );
                  },
                ),
              _versionActionBtn(
                icon: Icons.delete_outline_rounded,
                label: 'Delete',
                color: Colors.red,
                onTap: () => _confirmDelete(v),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _versionActionBtn({
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: color.withAlpha(20),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: color.withAlpha(80)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: color),
            const SizedBox(width: 4),
            Text(
              label,
              style: GoogleFonts.inter(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLabel(String text) {
    return Text(
      text,
      style: GoogleFonts.inter(
        fontSize: 13,
        fontWeight: FontWeight.w600,
        color: const Color(0xFF424242),
      ),
    );
  }

  InputDecoration _inputDecoration({
    required String hint,
    required IconData icon,
  }) {
    return InputDecoration(
      hintText: hint,
      hintStyle: GoogleFonts.inter(
        fontSize: 13,
        color: const Color(0xFFBDBDBD),
      ),
      prefixIcon: Icon(icon, color: const Color(0xFFFF8C00), size: 18),
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: Color(0xFFE0E0E0)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: Color(0xFFE0E0E0)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: Color(0xFFFF8C00), width: 1.5),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: Colors.red),
      ),
    );
  }

  Widget _buildMessage(String message, {required bool isError}) {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: isError ? const Color(0xFFFFEBEE) : const Color(0xFFE8F5E9),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: isError ? Colors.red.shade300 : Colors.green.shade300,
        ),
      ),
      child: Row(
        children: [
          Icon(
            isError ? Icons.error_outline : Icons.check_circle_outline,
            color: isError ? Colors.red : Colors.green,
            size: 18,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: GoogleFonts.inter(
                fontSize: 13,
                color: isError ? Colors.red.shade700 : Colors.green.shade700,
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _formatDate(DateTime date) {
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
    return '${months[date.month - 1]} ${date.day}, ${date.year}';
  }
}
