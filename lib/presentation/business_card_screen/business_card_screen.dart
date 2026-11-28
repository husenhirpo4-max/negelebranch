import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';
import 'package:pretty_qr_code/pretty_qr_code.dart';
import 'package:share_plus/share_plus.dart';

import '../../services/supabase_service.dart';
import '../../theme/app_theme.dart';

import 'business_card_export_web.dart'
    if (dart.library.io) 'business_card_export_io.dart';

class BusinessCardScreen extends StatefulWidget {
  const BusinessCardScreen({super.key});

  @override
  State<BusinessCardScreen> createState() => _BusinessCardScreenState();
}

class _BusinessCardScreenState extends State<BusinessCardScreen> {
  // ── State ─────────────────────────────────────────────────────────────────
  List<Map<String, dynamic>> _employees = [];
  bool _loadingEmployees = true;
  Map<String, dynamic>? _selectedEmployee;
  bool _isExporting = false;
  bool _isUploadingPhoto = false;
  String? _photoSignedUrl;
  bool _loadingPhoto = false;
  final GlobalKey _cardKey = GlobalKey();

  StaffUser? get _user => SupabaseService.instance.currentUser;

  @override
  void initState() {
    super.initState();
    _loadEmployees();
  }

  Future<void> _loadEmployees() async {
    setState(() => _loadingEmployees = true);
    try {
      final emps = await SupabaseService.instance.getEmployeesForBranch();
      // Exclude managers/directors/super_admins from the card list
      final filtered = emps.where((e) {
        final role = (e['role'] as String? ?? '').toLowerCase();
        return role != 'super_admin' &&
            role != 'director' &&
            role != 'area_manager';
      }).toList();
      if (mounted) {
        setState(() {
          _employees = filtered;
          _loadingEmployees = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _loadingEmployees = false);
    }
  }

  Future<void> _onEmployeeSelected(Map<String, dynamic>? emp) async {
    setState(() {
      _selectedEmployee = emp;
      _photoSignedUrl = null;
    });
    if (emp != null) {
      await _loadEmployeePhoto(emp);
    }
  }

  Future<void> _loadEmployeePhoto(Map<String, dynamic> emp) async {
    final storagePath = emp['photo_url'] as String?;
    if (storagePath == null || storagePath.isEmpty) {
      setState(() => _photoSignedUrl = null);
      return;
    }
    setState(() => _loadingPhoto = true);
    try {
      final url = await SupabaseService.instance.getEmployeePhotoSignedUrl(
        storagePath,
      );
      if (mounted) setState(() => _photoSignedUrl = url);
    } catch (_) {
      if (mounted) setState(() => _photoSignedUrl = null);
    } finally {
      if (mounted) setState(() => _loadingPhoto = false);
    }
  }

  // ── Photo Upload ──────────────────────────────────────────────────────────
  Future<void> _pickAndUploadPhoto() async {
    final emp = _selectedEmployee;
    if (emp == null) return;

    final picker = ImagePicker();
    XFile? picked;
    try {
      picked = await picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 90,
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Could not open gallery: $e')));
      }
      return;
    }
    if (picked == null) return;

    final bytes = await picked.readAsBytes();

    // Validate file size: 1 KB minimum, 25 MB maximum
    const minBytes = 1024; // 1 KB
    const maxBytes = 25 * 1024 * 1024; // 25 MB
    if (bytes.length < minBytes) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Photo is too small. Minimum size is 1 KB.'),
            backgroundColor: Colors.red,
          ),
        );
      }
      return;
    }
    if (bytes.length > maxBytes) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Photo is too large. Maximum size is 25 MB.'),
            backgroundColor: Colors.red,
          ),
        );
      }
      return;
    }

    // Validate MIME type from extension
    final ext = picked.name.split('.').last.toLowerCase();
    final mimeMap = {
      'jpg': 'image/jpeg',
      'jpeg': 'image/jpeg',
      'png': 'image/png',
      'webp': 'image/webp',
    };
    final mimeType = mimeMap[ext];
    if (mimeType == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Unsupported format. Please use JPG, PNG, or WebP.'),
            backgroundColor: Colors.red,
          ),
        );
      }
      return;
    }

    setState(() => _isUploadingPhoto = true);
    try {
      final empId = emp['id'] as String? ?? '';
      final empUsername = emp['username'] as String? ?? '';
      if (empId.isEmpty) {
        throw Exception('Employee ID not found in record.');
      }

      final storagePath = await SupabaseService.instance.uploadEmployeePhoto(
        employeeId: empId,
        employeeUsername: empUsername,
        photoBytes: bytes,
        mimeType: mimeType,
      );

      if (storagePath == null) {
        throw Exception('Upload returned no path — unknown failure.');
      }

      // Update local employee record
      final updatedEmp = Map<String, dynamic>.from(emp);
      updatedEmp['photo_url'] = storagePath;

      // Refresh signed URL
      final signedUrl = await SupabaseService.instance
          .getEmployeePhotoSignedUrl(storagePath);

      if (mounted) {
        setState(() {
          _selectedEmployee = updatedEmp;
          _photoSignedUrl = signedUrl;
          // Update in employees list too
          final idx = _employees.indexWhere((e) => e['id'] == empId);
          if (idx >= 0) {
            _employees[idx] = updatedEmp;
          }
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Photo uploaded successfully.'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        // Show the specific error message from the service layer
        final msg = e.toString().replaceFirst('Exception: ', '');
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(msg),
            backgroundColor: Colors.red,
            duration: const Duration(seconds: 6),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isUploadingPhoto = false);
    }
  }

  // ── Employee field helpers ─────────────────────────────────────────────────
  String _empName(Map<String, dynamic> e) => e['full_name'] as String? ?? '';
  String _empId(Map<String, dynamic> e) =>
      e['staff_id'] as String? ?? e['username'] as String? ?? '';
  String _empPosition(Map<String, dynamic> e) => e['position'] as String? ?? '';
  String _empBranch(Map<String, dynamic> e) {
    final b = e['branch'] as String? ?? '';
    return b.endsWith(' Branch') ? b : (b.isEmpty ? '' : '$b Branch');
  }

  String _empPhone(Map<String, dynamic> e) =>
      e['phone'] as String? ?? e['contact'] as String? ?? '';
  String _empAltPhone(Map<String, dynamic> e) =>
      e['alternative_phone'] as String? ??
      e['alt_phone'] as String? ??
      e['phone2'] as String? ??
      '';
  String _empEmail(Map<String, dynamic> e) => e['email'] as String? ?? '';
  String _empAddress(Map<String, dynamic> e) {
    final parts = <String>[];
    final addr = e['address'] as String? ?? '';
    final city = e['city'] as String? ?? e['town'] as String? ?? '';
    final region = e['region'] as String? ?? '';
    if (addr.isNotEmpty) parts.add(addr);
    if (city.isNotEmpty) parts.add(city);
    if (region.isNotEmpty) parts.add(region);
    return parts.join(', ');
  }

  // ── vCard QR payload ──────────────────────────────────────────────────────
  String _buildVCard(Map<String, dynamic> e) {
    final name = _empName(e);
    final phone = _empPhone(e);
    final altPhone = _empAltPhone(e);
    final email = _empEmail(e);
    final position = _empPosition(e);
    final branch = _empBranch(e);
    final id = _empId(e);
    final address = _empAddress(e);

    final lines = [
      'BEGIN:VCARD',
      'VERSION:3.0',
      'FN:$name',
      'ORG:Awash Bank S.C.',
      if (position.isNotEmpty) 'TITLE:$position',
      if (phone.isNotEmpty) 'TEL;TYPE=CELL:$phone',
      if (altPhone.isNotEmpty) 'TEL;TYPE=CELL,PREF:$altPhone',
      if (email.isNotEmpty) 'EMAIL:$email',
      if (branch.isNotEmpty) 'ADR;TYPE=WORK:;;$branch;;;;Ethiopia',
      if (address.isNotEmpty) 'NOTE:Address: $address',
      if (id.isNotEmpty) 'NOTE:Employee ID: $id',
      'END:VCARD',
    ];
    return lines.join('\n');
  }

  // ── Export — TRUE PNG via RepaintBoundary ─────────────────────────────────
  /// Captures the card widget as a genuine PNG-encoded raster image.
  /// Uses pixelRatio 4.0 for HD quality (≥ 4× DPI).
  /// Returns raw PNG bytes with valid PNG signature and image/png MIME type.
  Future<Uint8List?> _captureCardBytes({double pixelRatio = 4.0}) async {
    try {
      final boundary =
          _cardKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (boundary == null) return null;
      // toImage() rasterizes the widget at the given pixelRatio
      final image = await boundary.toImage(pixelRatio: pixelRatio);
      // ImageByteFormat.png produces a genuine PNG with valid PNG signature
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      final bytes = byteData?.buffer.asUint8List();
      if (bytes == null) return null;
      // Verify PNG signature: first 8 bytes must be 137 80 78 71 13 10 26 10
      if (bytes.length < 8) return null;
      final isPng =
          bytes[0] == 137 &&
          bytes[1] == 80 &&
          bytes[2] == 78 &&
          bytes[3] == 71 &&
          bytes[4] == 13 &&
          bytes[5] == 10 &&
          bytes[6] == 26 &&
          bytes[7] == 10;
      if (!isPng) {
        debugPrint('WARNING: captured bytes do not have valid PNG signature');
      }
      return bytes;
    } catch (e) {
      debugPrint('_captureCardBytes error: $e');
      return null;
    }
  }

  String _safeFilename(Map<String, dynamic> emp) {
    final name = _empName(
      emp,
    ).replaceAll(RegExp(r'[^\w\s-]'), '').replaceAll(RegExp(r'\s+'), '-');
    return 'Business-Card-$name';
  }

  Future<void> _exportPng() async {
    if (_selectedEmployee == null) return;
    setState(() => _isExporting = true);
    try {
      final bytes = await _captureCardBytes(pixelRatio: 4.0);
      if (bytes == null) throw Exception('Failed to capture card as PNG');
      final filename = '${_safeFilename(_selectedEmployee!)}.png';
      await exportBusinessCardPng(bytes, filename);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Export failed: $e')));
      }
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  Future<void> _exportPdf() async {
    if (_selectedEmployee == null) return;
    setState(() => _isExporting = true);
    try {
      final bytes = await _captureCardBytes(pixelRatio: 4.0);
      if (bytes == null) throw Exception('Failed to capture card');
      final filename = '${_safeFilename(_selectedEmployee!)}.pdf';
      await exportBusinessCardPdf(bytes, filename);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('PDF export failed: $e')));
      }
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  Future<void> _shareCard() async {
    if (_selectedEmployee == null) return;
    setState(() => _isExporting = true);
    try {
      final bytes = await _captureCardBytes(pixelRatio: 4.0);
      if (bytes == null) throw Exception('Failed to capture card');
      final name = _empName(_selectedEmployee!);
      final filename = '${_safeFilename(_selectedEmployee!)}.png';
      if (kIsWeb) {
        await exportBusinessCardPng(bytes, filename);
      } else {
        // Use XFile.fromData with explicit mimeType so iOS recognizes it as PNG Image
        final xFile = XFile.fromData(
          bytes,
          name: filename,
          mimeType: 'image/png',
        );
        await Share.shareXFiles([xFile], text: 'Business Card — $name');
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Share failed: $e')));
      }
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.backgroundLight,
      appBar: AppBar(
        backgroundColor: AppTheme.primaryDark,
        title: Text(
          'Business Card',
          style: GoogleFonts.inter(
            color: Colors.white,
            fontWeight: FontWeight.w700,
            fontSize: 18,
          ),
        ),
        iconTheme: const IconThemeData(color: Colors.white),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded, color: Colors.white),
            onPressed: _loadEmployees,
            tooltip: 'Refresh',
          ),
        ],
      ),
      body: _loadingEmployees
          ? const Center(
              child: CircularProgressIndicator(color: AppTheme.accent),
            )
          : SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildEmployeeSelector(),
                  const SizedBox(height: 20),
                  if (_selectedEmployee != null) ...[
                    _buildPhotoSection(),
                    const SizedBox(height: 16),
                    _buildCardPreview(),
                    const SizedBox(height: 16),
                    _buildExportActions(),
                  ] else
                    _buildEmptyState(),
                ],
              ),
            ),
    );
  }

  // ── Employee Selector ─────────────────────────────────────────────────────
  Widget _buildEmployeeSelector() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.primary.withAlpha(40)),
        boxShadow: [
          BoxShadow(
            color: AppTheme.cardShadowColor,
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppTheme.primary.withAlpha(20),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(
                  Icons.person_search_rounded,
                  color: AppTheme.primary,
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              Text(
                'Select Employee',
                style: GoogleFonts.inter(
                  fontWeight: FontWeight.w700,
                  fontSize: 15,
                  color: AppTheme.textPrimary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<Map<String, dynamic>>(
            initialValue: _selectedEmployee,
            isExpanded: true,
            decoration: InputDecoration(
              hintText: 'Choose an employee...',
              hintStyle: GoogleFonts.inter(
                color: AppTheme.textSecondary,
                fontSize: 14,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: BorderSide(color: AppTheme.primary.withAlpha(60)),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: BorderSide(color: AppTheme.primary.withAlpha(60)),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: const BorderSide(color: AppTheme.primary, width: 2),
              ),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 12,
              ),
              prefixIcon: const Icon(
                Icons.person_rounded,
                color: AppTheme.primary,
                size: 20,
              ),
            ),
            items: _employees.map((emp) {
              return DropdownMenuItem<Map<String, dynamic>>(
                value: emp,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _empName(emp),
                      style: GoogleFonts.inter(
                        fontWeight: FontWeight.w600,
                        fontSize: 14,
                        color: AppTheme.textPrimary,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (_empPosition(emp).isNotEmpty)
                      Text(
                        _empPosition(emp),
                        style: GoogleFonts.inter(
                          fontSize: 11,
                          color: AppTheme.textSecondary,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                  ],
                ),
              );
            }).toList(),
            onChanged: (emp) => _onEmployeeSelected(emp),
          ),
          if (_selectedEmployee != null) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppTheme.primary.withAlpha(10),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: AppTheme.primary.withAlpha(30)),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.check_circle_rounded,
                    color: AppTheme.primary,
                    size: 16,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '${_empName(_selectedEmployee!)} · ${_empBranch(_selectedEmployee!)}',
                      style: GoogleFonts.inter(
                        fontSize: 12,
                        color: AppTheme.primary,
                        fontWeight: FontWeight.w600,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ── Photo Section ─────────────────────────────────────────────────────────
  Widget _buildPhotoSection() {
    final emp = _selectedEmployee!;
    final hasPhoto = _photoSignedUrl != null && _photoSignedUrl!.isNotEmpty;
    final storagePath = emp['photo_url'] as String?;
    final hasStoredPhoto = storagePath != null && storagePath.isNotEmpty;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.primary.withAlpha(40)),
        boxShadow: [
          BoxShadow(
            color: AppTheme.cardShadowColor,
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppTheme.primary.withAlpha(20),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(
                  Icons.photo_camera_rounded,
                  color: AppTheme.primary,
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              Text(
                'Employee Photo',
                style: GoogleFonts.inter(
                  fontWeight: FontWeight.w700,
                  fontSize: 15,
                  color: AppTheme.textPrimary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // Photo preview
              Container(
                width: 80,
                height: 80,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: AppTheme.primary.withAlpha(80),
                    width: 2,
                  ),
                  color: const Color(0xFFF4F6FB),
                ),
                clipBehavior: Clip.antiAlias,
                child: _loadingPhoto
                    ? const Center(
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: AppTheme.primary,
                        ),
                      )
                    : hasPhoto
                    ? Image.network(
                        _photoSignedUrl!,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => const Icon(
                          Icons.person_rounded,
                          size: 40,
                          color: AppTheme.primary,
                        ),
                      )
                    : const Icon(
                        Icons.person_rounded,
                        size: 40,
                        color: AppTheme.primary,
                      ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      hasStoredPhoto ? 'Photo on file' : 'No photo uploaded',
                      style: GoogleFonts.inter(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: hasStoredPhoto
                            ? Colors.green.shade700
                            : AppTheme.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Accepted: JPG, PNG, WebP · 1 KB – 25 MB',
                      style: GoogleFonts.inter(
                        fontSize: 11,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 10),
                    _isUploadingPhoto
                        ? Row(
                            children: [
                              const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: AppTheme.primary,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                'Uploading...',
                                style: GoogleFonts.inter(
                                  fontSize: 12,
                                  color: AppTheme.primary,
                                ),
                              ),
                            ],
                          )
                        : GestureDetector(
                            onTap: _pickAndUploadPhoto,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 8,
                              ),
                              decoration: BoxDecoration(
                                color: AppTheme.primary.withAlpha(20),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: AppTheme.primary.withAlpha(80),
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    hasStoredPhoto
                                        ? Icons.change_circle_rounded
                                        : Icons.upload_rounded,
                                    color: AppTheme.primary,
                                    size: 16,
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    hasStoredPhoto
                                        ? 'Change Photo'
                                        : 'Upload Photo',
                                    style: GoogleFonts.inter(
                                      color: AppTheme.primary,
                                      fontWeight: FontWeight.w700,
                                      fontSize: 13,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ── Empty State ───────────────────────────────────────────────────────────
  Widget _buildEmptyState() {
    return Container(
      padding: const EdgeInsets.all(32),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.primary.withAlpha(30)),
      ),
      child: Center(
        child: Column(
          children: [
            Icon(
              Icons.badge_outlined,
              size: 56,
              color: AppTheme.primary.withAlpha(100),
            ),
            const SizedBox(height: 12),
            Text(
              'Select an employee above to generate their professional business card.',
              style: GoogleFonts.inter(
                color: AppTheme.textSecondary,
                fontSize: 14,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  // ── Card Preview ──────────────────────────────────────────────────────────
  Widget _buildCardPreview() {
    final emp = _selectedEmployee!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Card Preview',
          style: GoogleFonts.inter(
            fontWeight: FontWeight.w700,
            fontSize: 15,
            color: AppTheme.textPrimary,
          ),
        ),
        const SizedBox(height: 10),
        Center(
          child: RepaintBoundary(
            key: _cardKey,
            child: _AwashBusinessCard(
              employee: emp,
              photoSignedUrl: _photoSignedUrl,
            ),
          ),
        ),
      ],
    );
  }

  // ── Export Actions ────────────────────────────────────────────────────────
  Widget _buildExportActions() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.primary.withAlpha(40)),
        boxShadow: [
          BoxShadow(
            color: AppTheme.cardShadowColor,
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Export & Share',
            style: GoogleFonts.inter(
              fontWeight: FontWeight.w700,
              fontSize: 14,
              color: AppTheme.textPrimary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'PNG is a genuine high-DPI raster image (4× resolution)',
            style: GoogleFonts.inter(
              fontSize: 11,
              color: AppTheme.textSecondary,
            ),
          ),
          const SizedBox(height: 12),
          if (_isExporting)
            const Center(
              child: Padding(
                padding: EdgeInsets.all(12),
                child: CircularProgressIndicator(color: AppTheme.accent),
              ),
            )
          else
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                _exportBtn(
                  icon: Icons.image_rounded,
                  label: 'PNG',
                  color: AppTheme.primary,
                  onTap: _exportPng,
                ),
                _exportBtn(
                  icon: Icons.picture_as_pdf_rounded,
                  label: 'PDF',
                  color: AppTheme.accentDark,
                  onTap: _exportPdf,
                ),
                _exportBtn(
                  icon: Icons.share_rounded,
                  label: 'Share',
                  color: AppTheme.accent,
                  onTap: _shareCard,
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _exportBtn({
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
        decoration: BoxDecoration(
          color: color.withAlpha(20),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: color.withAlpha(80)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: color, size: 18),
            const SizedBox(width: 6),
            Text(
              label,
              style: GoogleFonts.inter(
                color: color,
                fontWeight: FontWeight.w700,
                fontSize: 13,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Awash Bank Business Card Widget ──────────────────────────────────────────
class _AwashBusinessCard extends StatelessWidget {
  final Map<String, dynamic> employee;
  final String? photoSignedUrl;

  const _AwashBusinessCard({required this.employee, this.photoSignedUrl});

  static const _navy = Color(0xFF0A1628);
  static const _orange = Color(0xFFEA933E);
  static const _lightNavy = Color(0xFF26399A);
  static const _cardW = 420.0;

  String get _name => employee['full_name'] as String? ?? '';
  String get _position => employee['position'] as String? ?? '';
  String get _branch {
    final b = employee['branch'] as String? ?? '';
    return b.endsWith(' Branch') ? b : (b.isEmpty ? '' : '$b Branch');
  }

  String get _phone =>
      employee['phone'] as String? ?? employee['contact'] as String? ?? '';
  String get _altPhone =>
      employee['alternative_phone'] as String? ??
      employee['alt_phone'] as String? ??
      employee['phone2'] as String? ??
      '';
  String get _email => employee['email'] as String? ?? '';
  String get _staffId =>
      employee['staff_id'] as String? ?? employee['username'] as String? ?? '';
  String get _address {
    final parts = <String>[];
    final addr = employee['address'] as String? ?? '';
    final city =
        employee['city'] as String? ?? employee['town'] as String? ?? '';
    final region = employee['region'] as String? ?? '';
    if (addr.isNotEmpty) parts.add(addr);
    if (city.isNotEmpty) parts.add(city);
    if (region.isNotEmpty) parts.add(region);
    return parts.join(', ');
  }

  String get _vCard {
    final lines = [
      'BEGIN:VCARD',
      'VERSION:3.0',
      'FN:$_name',
      'ORG:Awash Bank S.C.',
      if (_position.isNotEmpty) 'TITLE:$_position',
      if (_phone.isNotEmpty) 'TEL;TYPE=CELL:$_phone',
      if (_altPhone.isNotEmpty) 'TEL;TYPE=CELL,PREF:$_altPhone',
      if (_email.isNotEmpty) 'EMAIL:$_email',
      if (_branch.isNotEmpty) 'ADR;TYPE=WORK:;;$_branch;;;;Ethiopia',
      if (_address.isNotEmpty) 'NOTE:Address: $_address',
      if (_staffId.isNotEmpty) 'NOTE:Employee ID: $_staffId',
      'END:VCARD',
    ];
    return lines.join('\n');
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: _cardW,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: _navy.withAlpha(90),
            blurRadius: 24,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          // ── Watermark layer (behind all content) ─────────────────────
          Positioned.fill(child: _WatermarkBackground()),
          // ── Card content ─────────────────────────────────────────────
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Orange accent top stripe
              Container(height: 5, color: _orange),
              // Navy header with logo + bank name + motto
              _buildHeader(),
              // Body: employee details + photo + QR
              _buildBody(),
              // Orange footer
              _buildFooter(),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildHeader() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [_navy, _lightNavy],
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // Logo in white rounded container
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(10),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withAlpha(50),
                  blurRadius: 8,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            padding: const EdgeInsets.all(5),
            child: Image.asset(
              'assets/images/awash_logo-1784852610292.png',
              fit: BoxFit.contain,
              semanticLabel: 'Awash Bank official logo',
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'AWASH BANK S.C.',
                  style: GoogleFonts.inter(
                    color: Colors.white,
                    fontWeight: FontWeight.w900,
                    fontSize: 16,
                    letterSpacing: 1.4,
                  ),
                ),
                const SizedBox(height: 3),
                // MOTTO: "Nurturing Like a River" — bold orange
                Text(
                  'Nurturing Like a River',
                  style: GoogleFonts.inter(
                    color: _orange,
                    fontWeight: FontWeight.w800,
                    fontSize: 11,
                    letterSpacing: 0.4,
                    fontStyle: FontStyle.normal,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBody() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Left: Employee details ──────────────────────────────────
          Expanded(
            flex: 5,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Full Name — most prominent
                Text(
                  _name,
                  style: GoogleFonts.inter(
                    color: _navy,
                    fontWeight: FontWeight.w900,
                    fontSize: 18,
                    height: 1.2,
                    letterSpacing: 0.2,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                if (_position.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    _position,
                    style: GoogleFonts.inter(
                      color: _orange,
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                      letterSpacing: 0.3,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
                if (_branch.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    _branch,
                    style: GoogleFonts.inter(
                      color: _lightNavy,
                      fontWeight: FontWeight.w600,
                      fontSize: 12,
                      letterSpacing: 0.2,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
                const SizedBox(height: 14),
                // Divider
                Container(
                  height: 1,
                  color: _navy.withAlpha(25),
                  margin: const EdgeInsets.only(bottom: 12),
                ),
                // Contact details — larger, sharper, HD typography
                if (_phone.isNotEmpty)
                  _contactRow(Icons.phone_rounded, _phone, label: 'Mobile'),
                if (_altPhone.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  _contactRow(
                    Icons.phone_forwarded_rounded,
                    _altPhone,
                    label: 'Alt. Mobile',
                  ),
                ],
                if (_email.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  _contactRow(Icons.email_rounded, _email, label: 'Email'),
                ],
                if (_staffId.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  _contactRow(
                    Icons.badge_rounded,
                    _staffId,
                    label: 'Employee ID',
                  ),
                ],
                if (_address.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  _contactRow(
                    Icons.location_on_rounded,
                    _address,
                    label: 'Address',
                    maxLines: 2,
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 14),
          // ── Right: Photo ABOVE QR ────────────────────────────────────
          Column(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // Employee photo
              Container(
                width: 90,
                height: 90,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: _navy.withAlpha(70), width: 2),
                  color: const Color(0xFFF4F6FB),
                  boxShadow: [
                    BoxShadow(
                      color: _navy.withAlpha(30),
                      blurRadius: 6,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                clipBehavior: Clip.antiAlias,
                child: photoSignedUrl != null && photoSignedUrl!.isNotEmpty
                    ? Image.network(
                        photoSignedUrl!,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => const Icon(
                          Icons.person_rounded,
                          size: 42,
                          color: _navy,
                        ),
                      )
                    : const Icon(Icons.person_rounded, size: 42, color: _navy),
              ),
              const SizedBox(height: 10),
              // QR code below photo
              Container(
                width: 90,
                height: 90,
                padding: const EdgeInsets.all(5),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: _navy.withAlpha(45)),
                  boxShadow: [
                    BoxShadow(
                      color: _navy.withAlpha(20),
                      blurRadius: 5,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: PrettyQrView.data(
                  data: _vCard,
                  errorCorrectLevel: QrErrorCorrectLevel.M,
                  decoration: const PrettyQrDecoration(
                    shape: PrettyQrSmoothSymbol(color: _navy),
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Scan to save',
                style: GoogleFonts.inter(
                  fontSize: 9,
                  color: _navy.withAlpha(160),
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildFooter() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [_orange, Color(0xFFD4792A)],
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            'Awash Bank S.C. · Ethiopia',
            style: GoogleFonts.inter(
              color: Colors.white,
              fontSize: 9,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.3,
            ),
          ),
          Text(
            'www.awashbank.com',
            style: GoogleFonts.inter(
              color: Colors.white.withAlpha(220),
              fontSize: 9,
              letterSpacing: 0.2,
            ),
          ),
        ],
      ),
    );
  }

  Widget _contactRow(
    IconData icon,
    String text, {
    String? label,
    int maxLines = 1,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 1.5),
          child: Icon(icon, size: 13, color: _navy.withAlpha(200)),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (label != null)
                Text(
                  label,
                  style: GoogleFonts.inter(
                    fontSize: 9,
                    color: _navy.withAlpha(140),
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.3,
                    height: 1.1,
                  ),
                ),
              Text(
                text,
                style: GoogleFonts.inter(
                  fontSize: 12,
                  color: _navy.withAlpha(230),
                  fontWeight: FontWeight.w600,
                  height: 1.3,
                ),
                overflow: TextOverflow.ellipsis,
                maxLines: maxLines,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

// ── Watermark Background Widget ───────────────────────────────────────────────
/// Renders the official Awash Bank logo as a centered watermark at ~10% opacity.
/// Placed behind all card content. No shadows, no outlines, no distortion.
class _WatermarkBackground extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Center(
      child: Opacity(
        opacity: 0.10, // 10% opacity — soft, non-intrusive
        child: Padding(
          padding: const EdgeInsets.all(40),
          child: Image.asset(
            'assets/images/awash_logo-1784852610292.png',
            fit: BoxFit.contain,
            semanticLabel: 'Awash Bank watermark logo',
          ),
        ),
      ),
    );
  }
}

// ── XFile wrapper for share_plus ─────────────────────────────────────────────
class XFileWrapper {
  static XFile fromBytes(Uint8List bytes, String name) {
    return XFile.fromData(bytes, name: name, mimeType: 'image/png');
  }
}
