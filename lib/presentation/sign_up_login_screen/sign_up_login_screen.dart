import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../routes/app_routes.dart';
import '../../services/supabase_service.dart';
import '../../main.dart' show checkForAppUpdate;

// Color palette matching reference image
const Color _kDeepBlue = Color(0xFF1F3C88);
const Color _kRoyalBlue = Color(0xFF4A67FF);
const Color _kLightGray = Color(0xFFF5F6F8);
const Color _kSoftGray = Color(0xFFD9DDE5);
const Color _kDarkGray = Color(0xFF555555);
const Color _kOrange = Color(0xFFF28C28);
const Color _kWhite = Colors.white;

class SignUpLoginScreen extends StatefulWidget {
  const SignUpLoginScreen({super.key});

  @override
  State<SignUpLoginScreen> createState() => _SignUpLoginScreenState();
}

class _SignUpLoginScreenState extends State<SignUpLoginScreen>
    with TickerProviderStateMixin {
  final _formKey = GlobalKey<FormState>();
  final _usernameController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _obscurePassword = true;
  bool _isLoading = false;
  bool _rememberMe = false;
  String? _errorMessage;
  bool _sessionInvalidated = false;

  late AnimationController _fadeController;
  late Animation<double> _fadeAnimation;

  @override
  void initState() {
    super.initState();

    _fadeController = AnimationController(
      duration: const Duration(milliseconds: 600),
      vsync: this,
    );
    _fadeAnimation = CurvedAnimation(
      parent: _fadeController,
      curve: Curves.easeOutCubic,
    );
    _fadeController.forward();

    // Pre-check "Remember me" if the user had it on before — even if
    // the persisted session itself was cleared (e.g. server-side
    // invalidation), the preference intent is preserved so they don't
    // have to re-tick it every time.
    _rememberMe = SupabaseService.instance.rememberMeEnabled;

    if (SupabaseService.instance.sessionWasInvalidated) {
      _sessionInvalidated = true;
      SupabaseService.instance.sessionWasInvalidated = false;
    }

    SupabaseService.instance.onSessionInvalidated = () {
      if (!mounted) return;
      setState(() {
        _sessionInvalidated = true;
        _errorMessage = null;
      });
    };
  }

  @override
  void dispose() {
    _fadeController.dispose();
    _usernameController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _handleLogin() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _isLoading = true;
      _errorMessage = null;
      _sessionInvalidated = false;
    });

    final user = await SupabaseService.instance.login(
      _usernameController.text.trim(),
      _passwordController.text.trim(),
      rememberMe: _rememberMe,
    );

    if (!mounted) return;

    if (user == null) {
      setState(() {
        _isLoading = false;
        _errorMessage = 'Invalid username or password. Please try again.';
      });
      return;
    }

    // ── Version check: runs after auth, before dashboard ──
    // Keep loading state true so user sees "Signing In..." while checking
    await checkForAppUpdate(context);

    if (!mounted) return;
    setState(() => _isLoading = false);

    // Restricted session: go directly to Rpt Details
    if (user.isRestrictedSession) {
      context.go(AppRoutes.reportDetailsScreen);
    } else {
      context.go(AppRoutes.homeScreen);
    }
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;
    final isDesktop = screenWidth >= 1024;

    return Scaffold(
      backgroundColor: _kLightGray,
      body: FadeTransition(
        opacity: _fadeAnimation,
        child: Center(
          child: SingleChildScrollView(
            padding: EdgeInsets.symmetric(
              horizontal: isDesktop ? 0 : 20,
              vertical: 32,
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (_sessionInvalidated) ...[
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 420),
                    child: _buildSessionBanner(),
                  ),
                  const SizedBox(height: 16),
                ],
                _buildLoginCard(),
                const SizedBox(height: 20),
                _buildDeveloperCredit(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSessionBanner() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.orange.shade50,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.orange.shade300),
      ),
      child: Row(
        children: [
          Icon(Icons.security_rounded, color: Colors.orange.shade700, size: 18),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Your session has ended. Please log in again.',
              style: GoogleFonts.inter(
                color: Colors.orange.shade800,
                fontWeight: FontWeight.w500,
                fontSize: 12,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLoginCard() {
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 420),
      child: Container(
        decoration: BoxDecoration(
          color: _kWhite,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withAlpha(18),
              blurRadius: 24,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // ── Logo section ──
            Padding(
              padding: const EdgeInsets.fromLTRB(32, 32, 32, 24),
              child: _buildLogoSection(),
            ),

            // ── Divider ──
            Container(height: 1, color: _kSoftGray),

            // ── Form section ──
            Padding(
              padding: const EdgeInsets.fromLTRB(32, 28, 32, 32),
              child: _buildFormSection(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLogoSection() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      mainAxisSize: MainAxisSize.min,
      children: [
        // Awash Bank logo image
        Flexible(
          child: Image.asset(
            'assets/images/awash_logo-1784795812542.png',
            height: 52,
            fit: BoxFit.contain,
            semanticLabel: 'Awash Bank logo with orange globe and blue text',
          ),
        ),
        const SizedBox(width: 14),
        Container(width: 1, height: 48, color: _kSoftGray),
        const SizedBox(width: 14),
        Flexible(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Daily Activity',
                style: GoogleFonts.inter(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: _kDeepBlue,
                  letterSpacing: 0.2,
                ),
                overflow: TextOverflow.ellipsis,
                maxLines: 1,
              ),
              Text(
                'KPI System',
                style: GoogleFonts.inter(
                  fontSize: 11,
                  fontWeight: FontWeight.w400,
                  color: _kOrange,
                  letterSpacing: 0.5,
                ),
                overflow: TextOverflow.ellipsis,
                maxLines: 1,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildFormSection() {
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // ── Sign In title ──
          Text(
            'Sign In',
            textAlign: TextAlign.center,
            style: GoogleFonts.inter(
              fontSize: 22,
              fontWeight: FontWeight.w700,
              color: _kDeepBlue,
              letterSpacing: 0.2,
            ),
          ),
          const SizedBox(height: 24),

          // ── Username field ──
          _buildFieldLabel('Username'),
          const SizedBox(height: 8),
          TextFormField(
            controller: _usernameController,
            keyboardType: TextInputType.text,
            textInputAction: TextInputAction.next,
            autocorrect: false,
            style: GoogleFonts.inter(
              fontSize: 14,
              fontWeight: FontWeight.w400,
              color: _kDarkGray,
            ),
            decoration: _inputDecoration(hint: 'Enter your username'),
            validator: (v) =>
                (v == null || v.trim().isEmpty) ? 'Enter your username' : null,
          ),
          const SizedBox(height: 18),

          // ── Password field ──
          _buildFieldLabel('Password'),
          const SizedBox(height: 8),
          TextFormField(
            controller: _passwordController,
            obscureText: _obscurePassword,
            textInputAction: TextInputAction.done,
            onFieldSubmitted: (_) => _handleLogin(),
            style: GoogleFonts.inter(
              fontSize: 14,
              fontWeight: FontWeight.w400,
              color: _kDarkGray,
            ),
            decoration: _inputDecoration(
              hint: 'Enter your password',
              suffixIcon: IconButton(
                onPressed: () =>
                    setState(() => _obscurePassword = !_obscurePassword),
                icon: Icon(
                  _obscurePassword
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                  color: _kSoftGray.withAlpha(200),
                  size: 20,
                ),
                splashRadius: 20,
              ),
            ),
            validator: (v) =>
                (v == null || v.trim().isEmpty) ? 'Enter your password' : null,
          ),

          // ── Error message ──
          if (_errorMessage != null) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: Colors.red.shade50,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.red.shade200),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.error_outline_rounded,
                    color: Colors.red.shade600,
                    size: 16,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _errorMessage!,
                      style: GoogleFonts.inter(
                        color: Colors.red.shade700,
                        fontWeight: FontWeight.w500,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],

          const SizedBox(height: 16),

          // ── Remember me ──
          Row(
            children: [
              SizedBox(
                width: 20,
                height: 20,
                child: Checkbox(
                  value: _rememberMe,
                  onChanged: (v) => setState(() => _rememberMe = v ?? false),
                  activeColor: _kRoyalBlue,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(4),
                  ),
                  side: BorderSide(color: _kSoftGray, width: 1.5),
                ),
              ),
              const SizedBox(width: 10),
              GestureDetector(
                onTap: () => setState(() => _rememberMe = !_rememberMe),
                child: Text(
                  'Remember me',
                  style: GoogleFonts.inter(
                    fontSize: 13,
                    color: _kDarkGray,
                    fontWeight: FontWeight.w400,
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 24),

          // ── Log In button ──
          SizedBox(
            height: 48,
            child: ElevatedButton(
              onPressed: _isLoading ? null : _handleLogin,
              style: ElevatedButton.styleFrom(
                backgroundColor: _kRoyalBlue,
                foregroundColor: _kWhite,
                disabledBackgroundColor: _kRoyalBlue.withAlpha(120),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
                elevation: 3,
                shadowColor: _kRoyalBlue.withAlpha(80),
              ),
              child: _isLoading
                  ? Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Text(
                          'Signing In...',
                          style: GoogleFonts.inter(
                            fontWeight: FontWeight.w600,
                            fontSize: 15,
                            color: _kWhite,
                          ),
                        ),
                      ],
                    )
                  : Text(
                      'Log In',
                      style: GoogleFonts.inter(
                        fontWeight: FontWeight.w600,
                        fontSize: 15,
                        color: _kWhite,
                        letterSpacing: 0.3,
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFieldLabel(String label) {
    return Text(
      label,
      style: GoogleFonts.inter(
        fontSize: 13,
        fontWeight: FontWeight.w500,
        color: _kRoyalBlue,
      ),
    );
  }

  InputDecoration _inputDecoration({required String hint, Widget? suffixIcon}) {
    return InputDecoration(
      hintText: hint,
      hintStyle: GoogleFonts.inter(
        color: _kDarkGray.withAlpha(100),
        fontWeight: FontWeight.w400,
        fontSize: 13,
      ),
      suffixIcon: suffixIcon,
      filled: true,
      fillColor: _kWhite,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: _kSoftGray),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: _kSoftGray),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: _kRoyalBlue, width: 1.5),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: Colors.redAccent),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: Colors.redAccent, width: 1.5),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
    );
  }

  Widget _buildDeveloperCredit() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: Image.asset(
            'assets/images/F140F368-AFAF-4C39-9C76-96687AAEF8F6-1789243320441.jpg',
            width: 28,
            height: 28,
            fit: BoxFit.cover,
            semanticLabel: 'Developer Hussien H profile photo',
          ),
        ),
        const SizedBox(width: 8),
        Text(
          'Developed by Hussien.H',
          style: GoogleFonts.inter(
            fontSize: 11,
            color: _kDarkGray.withAlpha(160),
            fontWeight: FontWeight.w400,
          ),
        ),
      ],
    );
  }
}
