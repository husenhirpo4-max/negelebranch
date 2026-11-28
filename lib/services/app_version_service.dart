import 'dart:typed_data';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import './supabase_service.dart';

/// Represents a version record from the app_versions table
class AppVersionInfo {
  final String id;
  final String appName;
  final int versionCode;
  final String versionName;
  final String apkDownloadUrl;
  final String appUrl;
  final String releaseNotes;
  final bool forceUpdate;
  final int minimumSupportedVersion;
  final DateTime createdAt;
  final bool isCurrentActive;

  const AppVersionInfo({
    required this.id,
    required this.appName,
    required this.versionCode,
    required this.versionName,
    required this.apkDownloadUrl,
    this.appUrl = '',
    required this.releaseNotes,
    required this.forceUpdate,
    required this.minimumSupportedVersion,
    required this.createdAt,
    this.isCurrentActive = false,
  });

  /// Convenience getter — alias for apkDownloadUrl
  String get apkUrl => apkDownloadUrl;

  /// True if this version has a web app URL (for web-based updates)
  bool get hasAppUrl => appUrl.isNotEmpty;

  factory AppVersionInfo.fromJson(Map<String, dynamic> json) {
    return AppVersionInfo(
      id: json['id']?.toString() ?? '',
      appName: json['app_name']?.toString() ?? 'Daily Activity',
      versionCode: (json['version_code'] as num?)?.toInt() ?? 1,
      versionName: json['version_name']?.toString() ?? '1.0.0',
      apkDownloadUrl: json['apk_download_url']?.toString() ?? '',
      appUrl: json['app_url']?.toString() ?? '',
      releaseNotes: json['release_notes']?.toString() ?? '',
      forceUpdate: json['force_update'] == true,
      minimumSupportedVersion:
          (json['minimum_supported_version'] as num?)?.toInt() ?? 1,
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'].toString()) ?? DateTime.now()
          : DateTime.now(),
      isCurrentActive: json['is_current_active'] == true,
    );
  }

  Map<String, dynamic> toInsertJson() {
    return {
      'app_name': appName,
      'version_code': versionCode,
      'version_name': versionName,
      'apk_download_url': apkDownloadUrl,
      'app_url': appUrl,
      'release_notes': releaseNotes,
      'force_update': forceUpdate,
      'minimum_supported_version': minimumSupportedVersion,
      'is_current_active': isCurrentActive,
    };
  }
}

/// Legacy config model — kept for backward compatibility with app_version_config table
class AppVersionConfig {
  final String id;
  final String latestVersion;
  final String updateDescription;
  final String apkDownloadUrl;
  final DateTime releaseDate;
  final bool forceUpdate;
  final bool isActive;

  const AppVersionConfig({
    required this.id,
    required this.latestVersion,
    required this.updateDescription,
    required this.apkDownloadUrl,
    required this.releaseDate,
    required this.forceUpdate,
    required this.isActive,
  });

  factory AppVersionConfig.fromJson(Map<String, dynamic> json) {
    return AppVersionConfig(
      id: json['id']?.toString() ?? '',
      latestVersion: json['latest_version']?.toString() ?? '1.0.0',
      updateDescription:
          json['update_description']?.toString() ??
          'A new version is available.',
      apkDownloadUrl: json['apk_download_url']?.toString() ?? '',
      releaseDate: json['release_date'] != null
          ? DateTime.tryParse(json['release_date'].toString()) ?? DateTime.now()
          : DateTime.now(),
      forceUpdate: json['force_update'] == true,
      isActive: json['is_active'] == true,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'latest_version': latestVersion,
      'update_description': updateDescription,
      'apk_download_url': apkDownloadUrl,
      'release_date':
          '${releaseDate.year}-${releaseDate.month.toString().padLeft(2, '0')}-${releaseDate.day.toString().padLeft(2, '0')}',
      'force_update': forceUpdate,
      'is_active': isActive,
    };
  }
}

class AppVersionService {
  static AppVersionService? _instance;
  static AppVersionService get instance => _instance ??= AppVersionService._();
  AppVersionService._();

  /// ─────────────────────────────────────────────────────────────────────────
  /// The currently installed app's versionCode (the "+N" from pubspec.yaml).
  ///
  /// Populated at startup by [initialize] via `package_info_plus`, which
  /// reads the real value baked into the APK / Info.plist at build time.
  /// This removes the need to keep `APP_VERSION_CODE` in env.json in sync
  /// with pubspec.yaml — the platform is the single source of truth.
  ///
  /// The `int.fromEnvironment` value is kept only as a fallback for the
  /// (rare) case where PackageInfo fails before [initialize] runs.
  /// ─────────────────────────────────────────────────────────────────────────
  static int _currentVersionCode = int.fromEnvironment(
    'APP_VERSION_CODE',
    defaultValue: 1,
  );
  static int get currentVersionCode => _currentVersionCode;

  /// The currently installed app's version name (e.g. "1.1.9").
  /// Populated at startup by [initialize] via `package_info_plus`.
  static String _currentVersionName = const String.fromEnvironment(
    'APP_VERSION_NAME',
    defaultValue: '1.0.0',
  );
  static String get currentVersionName => _currentVersionName;

  static bool _initialized = false;

  /// Reads the actual installed app version from the platform (Android/iOS)
  /// and caches it in [currentVersionCode] and [currentVersionName].
  ///
  /// Call this once in `main()` after `WidgetsFlutterBinding.ensureInitialized`
  /// and before any code that uses [currentVersionCode] / [currentVersionName].
  /// Safe to call multiple times — subsequent calls are no-ops.
  static Future<void> initialize() async {
    if (_initialized) return;
    try {
      final info = await PackageInfo.fromPlatform();
      final parsedCode = int.tryParse(info.buildNumber);
      if (parsedCode != null && parsedCode > 0) {
        _currentVersionCode = parsedCode;
      }
      if (info.version.isNotEmpty) {
        _currentVersionName = info.version;
      }
      _initialized = true;
      debugPrint(
        'AppVersionService: installed version resolved to '
        'v$_currentVersionName (code $_currentVersionCode) via package_info',
      );
    } catch (e) {
      // Keep the env.json fallback values on failure — never crash on init.
      debugPrint(
        'AppVersionService.initialize failed, using fallback '
        'v$_currentVersionName (code $_currentVersionCode): $e',
      );
    }
  }

  /// The only username authorized to upload APKs and manage versions.
  static const String _authorizedUsername = 'hussienh';

  /// Whether an update check is currently in progress (prevents duplicate dialogs)
  bool _isCheckingUpdate = false;

  SupabaseClient? get _client {
    try {
      return Supabase.instance.client;
    } catch (_) {
      return null;
    }
  }

  /// Returns true if the currently logged-in user is hussienh (case-insensitive).
  bool get isAuthorizedUser {
    final username = SupabaseService.instance.currentUser?.username ?? '';
    return username.toLowerCase() == _authorizedUsername.toLowerCase();
  }

  /// Write an immutable audit log entry for version management actions.
  Future<void> _writeAuditLog({
    required String action,
    required String versionId,
    required String versionName,
    int? versionCode,
    String? details,
  }) async {
    try {
      final client = _client;
      if (client == null) return;
      final username =
          SupabaseService.instance.currentUser?.username ?? 'hussienh';
      await client.from('app_version_audit_log').insert({
        'action': action,
        'version_id': versionId,
        'version_name': versionName,
        'version_code': versionCode,
        'performed_by': username,
        'details': details ?? '',
        'performed_at': DateTime.now().toIso8601String(),
      });
    } catch (e) {
      debugPrint('AppVersionService._writeAuditLog error: $e');
    }
  }

  /// Upload an APK file to the app-releases storage bucket.
  /// Only allowed for user "hussienh". Max 100 MB enforced here too.
  Future<String?> uploadApkToStorage({
    required List<int> fileBytes,
    required String fileName,
  }) async {
    if (!isAuthorizedUser) {
      throw Exception(
        'Access Denied. Only hussienh is authorized to publish application updates.',
      );
    }

    // Enforce 100 MB limit
    const maxBytes = 100 * 1024 * 1024;
    if (fileBytes.length > maxBytes) {
      final sizeMb = (fileBytes.length / (1024 * 1024)).toStringAsFixed(1);
      throw Exception(
        'File too large: ${sizeMb}MB. Maximum allowed size is 100MB.',
      );
    }

    final client = _client;
    if (client == null) throw Exception('Supabase client not initialized.');

    // Use a unique path to never overwrite existing APKs
    final timestamp = DateTime.now().millisecondsSinceEpoch;
    final storagePath = '${timestamp}_$fileName';

    await client.storage
        .from('app-releases')
        .uploadBinary(
          storagePath,
          Uint8List.fromList(fileBytes),
          fileOptions: const FileOptions(
            contentType: 'application/vnd.android.package-archive',
            upsert: false, // Never overwrite existing APKs
          ),
        );

    final publicUrl = client.storage
        .from('app-releases')
        .getPublicUrl(storagePath);

    await _writeAuditLog(
      action: 'apk_upload',
      versionId: '',
      versionName: fileName,
      details:
          'APK uploaded: $storagePath (${(fileBytes.length / (1024 * 1024)).toStringAsFixed(2)}MB)',
    );

    return publicUrl;
  }

  /// Fetch the current active version (is_current_active = true).
  /// Falls back to highest version_code if no active flag set.
  Future<AppVersionInfo?> fetchCurrentActiveVersion() async {
    try {
      final client = _client;
      if (client == null) return null;

      // Try to get the explicitly marked active version first
      try {
        final response = await client
            .from('app_versions')
            .select()
            .eq('is_current_active', true)
            .order('version_code', ascending: false)
            .limit(1)
            .maybeSingle();
        if (response != null) return AppVersionInfo.fromJson(response);
      } catch (_) {}

      // Fallback: highest version_code
      final response = await client
          .from('app_versions')
          .select()
          .order('version_code', ascending: false)
          .limit(1)
          .maybeSingle();
      if (response == null) return null;
      return AppVersionInfo.fromJson(response);
    } catch (e) {
      debugPrint('AppVersionService.fetchCurrentActiveVersion error: $e');
      return null;
    }
  }

  /// Fetch the latest version from app_versions table (highest version_code).
  Future<AppVersionInfo?> fetchLatestVersion() async {
    try {
      final client = _client;
      if (client == null) return null;

      final response = await client
          .from('app_versions')
          .select()
          .order('version_code', ascending: false)
          .limit(1)
          .maybeSingle();

      if (response == null) return null;
      return AppVersionInfo.fromJson(response);
    } catch (e) {
      debugPrint('AppVersionService.fetchLatestVersion error: $e');
      return null;
    }
  }

  /// Returns true if an update is available (server versionCode > installed versionCode)
  bool isUpdateAvailable(int serverVersionCode) {
    return serverVersionCode > currentVersionCode;
  }

  /// Returns true if force update is required (installed < minimum supported OR force_update flag)
  bool isForceUpdateRequired(AppVersionInfo info) {
    return info.forceUpdate ||
        currentVersionCode < info.minimumSupportedVersion;
  }

  /// Checks for updates and shows dialog if needed.
  Future<bool> checkAndShowUpdateDialog(dynamic context) async {
    if (_isCheckingUpdate) return false;
    _isCheckingUpdate = true;
    try {
      return await _doCheckAndShow(context);
    } finally {
      _isCheckingUpdate = false;
    }
  }

  Future<bool> _doCheckAndShow(dynamic context) async {
    try {
      // Use the current active version for update checks (not just latest)
      final versionInfo = await fetchCurrentActiveVersion();
      if (versionInfo == null) return false;
      if (!isUpdateAvailable(versionInfo.versionCode)) return false;

      if (!(context as dynamic).mounted) return false;
      return true;
    } catch (e) {
      debugPrint('AppVersionService.checkAndShowUpdateDialog error: $e');
      return false;
    }
  }

  /// Insert a new version record into app_versions table.
  /// Only allowed for user "hussienh".
  Future<bool> insertVersion(AppVersionInfo info) async {
    if (!isAuthorizedUser) {
      debugPrint(
        'AppVersionService.insertVersion: Access denied — not hussienh',
      );
      return false;
    }

    // Guard: reject Rocket.new preview URLs as APK download URL
    if (info.apkDownloadUrl.isNotEmpty && isWebAppUrl(info.apkDownloadUrl)) {
      debugPrint(
        'AppVersionService.insertVersion: Rejected web app URL as APK download URL: ${info.apkDownloadUrl}',
      );
      throw Exception(
        'The APK Download URL appears to be a web application URL, not an APK binary. '
        'Please provide a direct link to the .apk file stored in Supabase storage.',
      );
    }

    try {
      final client = _client;
      if (client == null) return false;

      // Check if there are any existing versions; if not, mark this as active
      final existing = await client
          .from('app_versions')
          .select('id')
          .limit(1)
          .maybeSingle();
      final shouldBeActive = existing == null;

      final insertData = Map<String, dynamic>.from(info.toInsertJson());
      insertData['is_current_active'] = shouldBeActive;

      await client.from('app_versions').insert(insertData);

      await _writeAuditLog(
        action: 'version_created',
        versionId: '',
        versionName: info.versionName,
        versionCode: info.versionCode,
        details:
            'New version published. Force update: ${info.forceUpdate}. Active: $shouldBeActive',
      );

      return true;
    } catch (e) {
      debugPrint('AppVersionService.insertVersion error: $e');
      rethrow;
    }
  }

  /// Set a specific version as the current active version.
  /// Only allowed for user "hussienh".
  Future<bool> setCurrentVersion(String versionId) async {
    if (!isAuthorizedUser) return false;
    try {
      final client = _client;
      if (client == null) return false;

      // Get the version details for audit
      final versionData = await client
          .from('app_versions')
          .select()
          .eq('id', versionId)
          .maybeSingle();
      if (versionData == null) return false;

      final version = AppVersionInfo.fromJson(versionData);

      // A version is valid if it has either an APK download URL or a web app URL.
      // Do NOT block activation based on APK size or absence of APK URL when app_url is present.
      if (version.apkDownloadUrl.isEmpty && version.appUrl.isEmpty) {
        debugPrint(
          'AppVersionService.setCurrentVersion: No APK URL or app URL for version $versionId',
        );
        return false;
      }

      // Clear all active flags
      try {
        await client.from('app_versions').update({'is_current_active': false});
      } catch (_) {}

      // Set this version as active
      await client
          .from('app_versions')
          .update({'is_current_active': true})
          .eq('id', versionId);

      await _writeAuditLog(
        action: 'version_activated',
        versionId: versionId,
        versionName: version.versionName,
        versionCode: version.versionCode,
        details: 'Version manually set as current active',
      );

      return true;
    } catch (e) {
      debugPrint('AppVersionService.setCurrentVersion error: $e');
      return false;
    }
  }

  /// Manual rollback to a specific previous version.
  /// Requires confirmation before calling. Only hussienh.
  Future<bool> rollbackToVersion(String versionId) async {
    if (!isAuthorizedUser) return false;
    try {
      final client = _client;
      if (client == null) return false;

      final versionData = await client
          .from('app_versions')
          .select()
          .eq('id', versionId)
          .maybeSingle();
      if (versionData == null) return false;

      final version = AppVersionInfo.fromJson(versionData);

      // A version is valid for rollback if it has either an APK download URL or a web app URL.
      // Never block rollback based on file size — version code is the authority.
      if (version.apkDownloadUrl.isEmpty && version.appUrl.isEmpty) {
        debugPrint(
          'AppVersionService.rollbackToVersion: No APK URL or app URL for version $versionId',
        );
        return false;
      }

      // Get current active version for audit
      final currentActive = await fetchCurrentActiveVersion();

      // Clear all active flags
      try {
        await client.from('app_versions').update({'is_current_active': false});
      } catch (_) {}

      // Set rollback target as active
      await client
          .from('app_versions')
          .update({'is_current_active': true})
          .eq('id', versionId);

      await _writeAuditLog(
        action: 'manual_rollback',
        versionId: versionId,
        versionName: version.versionName,
        versionCode: version.versionCode,
        details:
            'Manual rollback from v${currentActive?.versionName ?? 'unknown'} to v${version.versionName}',
      );

      return true;
    } catch (e) {
      debugPrint('AppVersionService.rollbackToVersion error: $e');
      return false;
    }
  }

  /// Delete a version. If it's the current active version, automatically
  /// activates the previous valid version (auto-rollback).
  /// Blocks deletion if no valid previous version exists when deleting the active one.
  /// Only hussienh.
  Future<Map<String, dynamic>> deleteVersion(String versionId) async {
    if (!isAuthorizedUser) {
      return {
        'success': false,
        'message': 'Access denied. Only hussienh can delete versions.',
      };
    }
    try {
      final client = _client;
      if (client == null) {
        return {'success': false, 'message': 'Database not available.'};
      }

      // Get the version to delete
      final versionData = await client
          .from('app_versions')
          .select()
          .eq('id', versionId)
          .maybeSingle();
      if (versionData == null) {
        return {'success': false, 'message': 'Version not found.'};
      }

      final version = AppVersionInfo.fromJson(versionData);
      final isCurrentActive =
          version.isCurrentActive ||
          (await fetchCurrentActiveVersion())?.id == versionId;

      if (isCurrentActive) {
        // Find the previous valid version (highest version_code excluding this one)
        final allVersions = await client
            .from('app_versions')
            .select()
            .neq('id', versionId)
            .order('version_code', ascending: false);

        // Accept versions with either an APK URL or a web app URL as valid fallbacks.
        // Never filter by file size — version code is the authority.
        final others = (allVersions as List)
            .map((e) => AppVersionInfo.fromJson(e as Map<String, dynamic>))
            .where((v) => v.apkDownloadUrl.isNotEmpty || v.appUrl.isNotEmpty)
            .toList();

        if (others.isEmpty) {
          return {
            'success': false,
            'message':
                'Cannot delete the only active version. No valid previous version exists.',
          };
        }

        // Auto-rollback: activate the previous valid version
        final previousVersion = others.first;

        // Clear all active flags
        try {
          await client.from('app_versions').update({
            'is_current_active': false,
          });
        } catch (_) {}

        // Activate previous version
        await client
            .from('app_versions')
            .update({'is_current_active': true})
            .eq('id', previousVersion.id);

        await _writeAuditLog(
          action: 'auto_rollback',
          versionId: previousVersion.id,
          versionName: previousVersion.versionName,
          versionCode: previousVersion.versionCode,
          details:
              'Auto-rollback triggered: v${version.versionName} (current) was deleted. Activated v${previousVersion.versionName}.',
        );

        // Now delete the version
        await client.from('app_versions').delete().eq('id', versionId);

        await _writeAuditLog(
          action: 'version_deleted',
          versionId: versionId,
          versionName: version.versionName,
          versionCode: version.versionCode,
          details:
              'Active version deleted. Auto-rollback to v${previousVersion.versionName} completed.',
        );

        return {
          'success': true,
          'message':
              'v${version.versionName} deleted. Auto-rollback to v${previousVersion.versionName} completed.',
        };
      } else {
        // Not active — just delete
        await client.from('app_versions').delete().eq('id', versionId);

        await _writeAuditLog(
          action: 'version_deleted',
          versionId: versionId,
          versionName: version.versionName,
          versionCode: version.versionCode,
          details: 'Non-active version deleted.',
        );

        return {
          'success': true,
          'message': 'v${version.versionName} deleted successfully.',
        };
      }
    } catch (e) {
      debugPrint('AppVersionService.deleteVersion error: $e');
      return {
        'success': false,
        'message': 'Failed to delete version: ${e.toString()}',
      };
    }
  }

  /// Update an existing version record.
  /// Only allowed for user "hussienh".
  Future<bool> updateVersion(String id, AppVersionInfo info) async {
    if (!isAuthorizedUser) {
      debugPrint(
        'AppVersionService.updateVersion: Access denied — not hussienh',
      );
      return false;
    }

    // Guard: reject Rocket.new preview URLs as APK download URL
    if (info.apkDownloadUrl.isNotEmpty && isWebAppUrl(info.apkDownloadUrl)) {
      debugPrint(
        'AppVersionService.updateVersion: Rejected web app URL as APK download URL: ${info.apkDownloadUrl}',
      );
      throw Exception(
        'The APK Download URL appears to be a web application URL, not an APK binary. '
        'Please provide a direct link to the .apk file stored in Supabase storage.',
      );
    }

    try {
      final client = _client;
      if (client == null) return false;
      await client
          .from('app_versions')
          .update(info.toInsertJson())
          .eq('id', id);
      return true;
    } catch (e) {
      debugPrint('AppVersionService.updateVersion error: $e');
      return false;
    }
  }

  /// Fetch all version history records ordered by version_code descending
  Future<List<AppVersionInfo>> fetchVersionHistory() async {
    try {
      final client = _client;
      if (client == null) return [];
      final response = await client
          .from('app_versions')
          .select()
          .order('version_code', ascending: false);
      return (response as List)
          .map((e) => AppVersionInfo.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (e) {
      debugPrint('AppVersionService.fetchVersionHistory error: $e');
      return [];
    }
  }

  /// Fetch audit log for version management actions
  Future<List<Map<String, dynamic>>> fetchAuditLog({int limit = 100}) async {
    if (!isAuthorizedUser) return [];
    try {
      final client = _client;
      if (client == null) return [];
      final response = await client
          .from('app_version_audit_log')
          .select()
          .order('performed_at', ascending: false)
          .limit(limit);
      return List<Map<String, dynamic>>.from(response);
    } catch (e) {
      debugPrint('AppVersionService.fetchAuditLog error: $e');
      return [];
    }
  }

  // ── Legacy methods for backward compatibility with app_version_config ──

  Future<AppVersionConfig?> fetchVersionConfig() async {
    try {
      final client = _client;
      if (client == null) return null;

      final response = await client
          .from('app_version_config')
          .select()
          .eq('is_active', true)
          .order('created_at', ascending: false)
          .limit(1)
          .maybeSingle();

      if (response == null) return null;
      return AppVersionConfig.fromJson(response);
    } catch (e) {
      debugPrint('AppVersionService.fetchVersionConfig error: $e');
      return null;
    }
  }

  Future<bool> saveVersionConfig(AppVersionConfig config) async {
    if (!isAuthorizedUser) return false;
    try {
      final client = _client;
      if (client == null) return false;

      final existing = await client
          .from('app_version_config')
          .select('id')
          .limit(1)
          .maybeSingle();

      if (existing != null) {
        await client
            .from('app_version_config')
            .update(config.toJson())
            .eq('id', existing['id'].toString());
      } else {
        await client.from('app_version_config').insert(config.toJson());
      }
      return true;
    } catch (e) {
      debugPrint('AppVersionService.saveVersionConfig error: $e');
      return false;
    }
  }

  bool isUpdateAvailableByName(String latestVersion) {
    return _compareVersions(latestVersion, currentVersionName) > 0;
  }

  int _compareVersions(String a, String b) {
    final aParts = a.split('.').map((e) => int.tryParse(e) ?? 0).toList();
    final bParts = b.split('.').map((e) => int.tryParse(e) ?? 0).toList();
    final maxLen = aParts.length > bParts.length
        ? aParts.length
        : bParts.length;
    for (int i = 0; i < maxLen; i++) {
      final av = i < aParts.length ? aParts[i] : 0;
      final bv = i < bParts.length ? bParts[i] : 0;
      if (av != bv) return av - bv;
    }
    return 0;
  }

  /// Returns true if the URL is a web app / preview URL (not a real APK binary).
  /// Used to prevent storing the Rocket.new preview URL as the APK download URL.
  /// IMPORTANT: Never use file size to determine validity — only URL structure matters.
  /// NOTE: rocketpreview.app URLs ARE valid update sources — they are opened in the
  /// browser for download. Only builtwithrocket.new editor/preview URLs are blocked.
  static bool isWebAppUrl(String url) {
    if (url.isEmpty) return false;
    final lower = url.toLowerCase();
    // Reject Rocket.new editor/preview URLs (these serve HTML, not APK binaries)
    if (lower.contains('builtwithrocket.new')) return true;
    if (lower.contains('preview.builtwithrocket')) return true;
    // rocketpreview.app URLs are valid — they are the published app URLs
    // and are handled by opening in browser (not programmatic APK install)
    if (lower.endsWith('.html') || lower.endsWith('.htm')) return true;
    return false;
  }
}
