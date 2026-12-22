import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../routes/app_routes.dart';
import '../../services/supabase_service.dart';
import '../../main.dart' show checkForAppUpdate;

// Brand palette: Deep Blue (#26399A) + Orange (#EA933E) + Clean White
const Color _kDeepBlue = Color(0xFF26399A);
const Color _kDeepBlueDark = Color(0xFF1C2B7A);
const Color _kOrange = Color(0xFFEA933E);
const Color _kOrangeLight = Color(0xFFFFF3E0);
const Color _kLightGray = Color(0xFFF0F4FA);
const Color _kSoftGray = Color(0xFFBDCCE0);
const Color _kDarkGray = Color(0xFF1C2B7A);
const Color _kMutedGray = Color(0xFF5A6582);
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
  final _usernameFocusNode = FocusNode();
  final _passwordFocusNode = FocusNode();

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
      duration: const Duration(milliseconds: 500),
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
    _usernameFocusNode.dispose();
    _passwordFocusNode.dispose();
    super.dispose();
  }

  void _unfocusInputs() {
    FocusManager.instance.primaryFocus?.unfocus();
  }

  Future<void> _handleLogin() async {
    _unfocusInputs();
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
    final mediaQuery = MediaQuery.of(context);
    final screenWidth = mediaQuery.size.width;
    final viewInsetsBottom = mediaQuery.viewInsets.bottom;
    final isDesktop = screenWidth >= 1024;
    const verticalPadding = 24.0;

    return Scaffold(
      backgroundColor: _kLightGray,
      resizeToAvoidBottomInset: true,
      body: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTap: _unfocusInputs,
        child: FadeTransition(
          opacity: _fadeAnimation,
          child: SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final minContentHeight =
                    (constraints.maxHeight - (verticalPadding * 2))
                        .clamp(0.0, double.infinity);

                return SingleChildScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: EdgeInsets.fromLTRB(
                    isDesktop ? 24 : 16,
                    verticalPadding,
                    isDesktop ? 24 : 16,
                    verticalPadding + (viewInsetsBottom > 0 ? 12 : 0),
                  ),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minHeight: minContentHeight),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 420),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                if (_sessionInvalidated) ...[
                                  _buildSessionBanner(),
                                  const SizedBox(height: 16),
                                ],
                                _buildLoginCard(),
                              ],
                            ),
                            const SizedBox(height: 36),
                            _buildLowerActionAndCredit(),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              },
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
        color: _kOrangeLight,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: _kOrange),
      ),
      child: Row(
        children: [
          const Icon(Icons.security_rounded, color: _kOrange, size: 18),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Your session has ended. Please log in again.',
              style: GoogleFonts.notoSerif(
                color: _kDeepBlueDark,
                fontWeight: FontWeight.w600,
                fontSize: 13,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLoginCard() {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: _kWhite,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: _kDeepBlue.withAlpha(20),
            blurRadius: 24,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // ── Logo section ──
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 28, 24, 20),
            child: _buildLogoSection(),
          ),

          // ── Divider ──
          const Divider(height: 1, thickness: 1, color: Color(0xFFE5E7EB)),

          // ── Form section ──
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 24, 24, 28),
            child: _buildFormSection(),
          ),
        ],
      ),
    );
  }

  Widget _buildLogoSection() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Flexible(
          flex: 5,
          child: Image.asset(
            'assets/images/awash_logo-1784795812542.png',
            height: 48,
            fit: BoxFit.contain,
            semanticLabel: 'Awash Bank logo with orange globe and blue text',
          ),
        ),
        const SizedBox(width: 12),
        Container(width: 1, height: 44, color: _kSoftGray),
        const SizedBox(width: 12),
        Flexible(
          flex: 6,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Daily Activity',
                style: GoogleFonts.notoSerif(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  color: _kDeepBlue,
                  letterSpacing: 0.2,
                ),
                overflow: TextOverflow.ellipsis,
                maxLines: 1,
              ),
              const SizedBox(height: 2),
              Text(
                'KPI System',
                style: GoogleFonts.notoSerif(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: _kOrange,
                  letterSpacing: 0.4,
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
            style: GoogleFonts.notoSerif(
              fontSize: 22,
              fontWeight: FontWeight.w700,
              color: _kDeepBlue,
              letterSpacing: 0.2,
            ),
          ),
          const SizedBox(height: 22),

          // ── Username field ──
          _buildFieldLabel('Username'),
          const SizedBox(height: 8),
          TextFormField(
            controller: _usernameController,
            focusNode: _usernameFocusNode,
            keyboardType: TextInputType.text,
            textInputAction: TextInputAction.next,
            autocorrect: false,
            enableSuggestions: false,
            onFieldSubmitted: (_) =>
                FocusScope.of(context).requestFocus(_passwordFocusNode),
            style: GoogleFonts.notoSerif(
              fontSize: 16,
              fontWeight: FontWeight.w500,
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
            focusNode: _passwordFocusNode,
            obscureText: _obscurePassword,
            textInputAction: TextInputAction.done,
            autocorrect: false,
            enableSuggestions: false,
            onFieldSubmitted: (_) => _handleLogin(),
            style: GoogleFonts.notoSerif(
              fontSize: 16,
              fontWeight: FontWeight.w500,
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
                  color: _kMutedGray,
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
                color: const Color(0xFFFFDAD6),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: const Color(0xFFC62828)),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.error_outline_rounded,
                    color: Color(0xFFC62828),
                    size: 16,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _errorMessage!,
                      style: GoogleFonts.notoSerif(
                        color: const Color(0xFFC62828),
                        fontWeight: FontWeight.w600,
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
                width: 22,
                height: 22,
                child: Checkbox(
                  value: _rememberMe,
                  onChanged: (v) => setState(() => _rememberMe = v ?? false),
                  activeColor: _kDeepBlue,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(4),
                  ),
                  side: const BorderSide(color: _kDeepBlue, width: 1.5),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => setState(() => _rememberMe = !_rememberMe),
                  child: Text(
                    'Remember me',
                    style: GoogleFonts.notoSerif(
                      fontSize: 14,
                      color: _kDarkGray,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildLowerActionAndCredit() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 50,
          child: ElevatedButton(
            onPressed: _isLoading ? null : _handleLogin,
            style: ElevatedButton.styleFrom(
              backgroundColor: _kDeepBlue,
              foregroundColor: _kWhite,
              disabledBackgroundColor: _kDeepBlue.withAlpha(130),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              elevation: 2,
              shadowColor: _kDeepBlue.withAlpha(70),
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
                          color: _kOrange,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        'Signing In...',
                        style: GoogleFonts.notoSerif(
                          fontWeight: FontWeight.w700,
                          fontSize: 15,
                          color: _kWhite,
                        ),
                      ),
                    ],
                  )
                : Text(
                    'Log In',
                    style: GoogleFonts.notoSerif(
                      fontWeight: FontWeight.w700,
                      fontSize: 15,
                      color: _kWhite,
                      letterSpacing: 0.3,
                    ),
                  ),
          ),
        ),
        const SizedBox(height: 20),
        _buildDeveloperCredit(),
      ],
    );
  }

  Widget _buildFieldLabel(String label) {
    return Text(
      label,
      style: GoogleFonts.notoSerif(
        fontSize: 14,
        fontWeight: FontWeight.w700,
        color: _kDeepBlue,
      ),
    );
  }

  InputDecoration _inputDecoration({required String hint, Widget? suffixIcon}) {
    return InputDecoration(
      hintText: hint,
      hintStyle: GoogleFonts.notoSerif(
        color: _kMutedGray,
        fontWeight: FontWeight.w400,
        fontSize: 14,
      ),
      suffixIcon: suffixIcon,
      filled: true,
      fillColor: _kLightGray,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: _kSoftGray),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: _kSoftGray),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: _kDeepBlue, width: 2),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Color(0xFFC62828)),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Color(0xFFC62828), width: 2),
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
          style: GoogleFonts.notoSerif(
            fontSize: 12,
            color: _kMutedGray,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}
