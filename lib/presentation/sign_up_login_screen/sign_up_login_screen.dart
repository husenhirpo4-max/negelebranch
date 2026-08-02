import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../routes/app_routes.dart';
import '../../services/supabase_service.dart';

// Daily Activity brand colors
const Color _kDarkBlue = Color(0xFF050E1F);
const Color _kMidBlue = Color(0xFF0B1E3D);
const Color _kAccentBlue = Color(0xFF122B55);
const Color _kBrightBlue = Color(0xFF1565C0);
const Color _kCardBlue = Color(0xFF0D2144);
const Color _kOrange = Color(0xFFFF8C00);
const Color _kOrangeLight = Color(0xFFFFAA33);
const Color _kOrangeGlow = Color(0xFFFFB347);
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
  String? _errorMessage;
  bool _sessionInvalidated = false;

  late AnimationController _fadeController;
  late AnimationController _slideController;
  late AnimationController _shimmerController;
  late Animation<double> _fadeAnimation;
  late Animation<Offset> _slideAnimation;
  late Animation<double> _shimmerAnimation;

  @override
  void initState() {
    super.initState();

    _fadeController = AnimationController(
      duration: const Duration(milliseconds: 1000),
      vsync: this,
    );
    _slideController = AnimationController(
      duration: const Duration(milliseconds: 900),
      vsync: this,
    );
    _shimmerController = AnimationController(
      duration: const Duration(seconds: 3),
      vsync: this,
    )..repeat();

    _fadeAnimation = CurvedAnimation(
      parent: _fadeController,
      curve: Curves.easeOutCubic,
    );
    _slideAnimation =
        Tween<Offset>(begin: const Offset(0, 0.08), end: Offset.zero).animate(
          CurvedAnimation(parent: _slideController, curve: Curves.easeOutCubic),
        );
    _shimmerAnimation = Tween<double>(begin: -2.0, end: 2.0).animate(
      CurvedAnimation(parent: _shimmerController, curve: Curves.easeInOut),
    );

    _fadeController.forward();
    _slideController.forward();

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
    _slideController.dispose();
    _shimmerController.dispose();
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
    );

    if (!mounted) return;
    setState(() => _isLoading = false);

    if (user == null) {
      setState(() {
        _errorMessage = 'Invalid username or password. Please try again.';
      });
      return;
    }

    context.go(AppRoutes.homeScreen);
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;
    final screenHeight = MediaQuery.of(context).size.height;
    final isTablet = screenWidth >= 600;
    final isDesktop = screenWidth >= 1024;
    final isSmallPhone = screenWidth < 360;

    return Scaffold(
      backgroundColor: _kDarkBlue,
      body: Stack(
        fit: StackFit.expand,
        children: [
          // ── Layer 1: Solid dark background ──
          Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color(0xFF030A16),
                  Color(0xFF071428),
                  Color(0xFF0B1E3D),
                ],
                stops: [0.0, 0.5, 1.0],
              ),
            ),
          ),

          // ── Layer 2: Subtle watermark (5-10% opacity, centered) ──
          IgnorePointer(
            child: Center(
              child: Opacity(
                opacity: 0.07,
                child: Image.asset(
                  'assets/images/99826D0F-E749-4B1A-9FD6-D94884B2E4F9-1785140937670.jpg',
                  width: screenWidth * 0.75,
                  fit: BoxFit.contain,
                  semanticLabel: 'Daily Activity watermark background',
                ),
              ),
            ),
          ),

          // ── Layer 3: Top decorative bar ──
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: Container(
              height: 4,
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    Colors.transparent,
                    _kOrange,
                    _kOrangeLight,
                    _kOrange,
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),

          // ── Layer 4: Main content with SafeArea for mobile browser top edge ──
          SafeArea(
            child: FadeTransition(
              opacity: _fadeAnimation,
              child: SlideTransition(
                position: _slideAnimation,
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    if (isDesktop) {
                      return _buildDesktopLayout(
                        constraints,
                        screenWidth,
                        screenHeight,
                        isSmallPhone,
                        isTablet,
                      );
                    }
                    return _buildMobileLayout(
                      constraints,
                      screenWidth,
                      screenHeight,
                      isSmallPhone,
                      isTablet,
                    );
                  },
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDesktopLayout(
    BoxConstraints constraints,
    double sw,
    double sh,
    bool isSmallPhone,
    bool isTablet,
  ) {
    return Row(
      children: [
        // Left panel: branding
        Expanded(
          flex: 5,
          child: Padding(
            padding: const EdgeInsets.all(48),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildBankTitle(isSmallPhone, isTablet, large: true),
                const SizedBox(height: 24),
                _buildTagline(),
              ],
            ),
          ),
        ),
        // Right panel: login form
        Expanded(
          flex: 4,
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(40),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: Column(
                  children: [
                    if (_sessionInvalidated) ...[
                      _buildSessionInvalidatedBanner(),
                      const SizedBox(height: 16),
                    ],
                    _buildLoginForm(isSmallPhone),
                    const SizedBox(height: 20),
                    _buildDeveloperCredit(isSmallPhone),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildMobileLayout(
    BoxConstraints constraints,
    double sw,
    double sh,
    bool isSmallPhone,
    bool isTablet,
  ) {
    return SizedBox(
      width: constraints.maxWidth,
      height: constraints.maxHeight,
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: isTablet ? 520 : double.infinity,
          ),
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: isSmallPhone ? 14 : (isTablet ? 40 : 22),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildBankTitle(isSmallPhone, isTablet),
                SizedBox(height: isSmallPhone ? 4 : 6),
                _buildTagline(),
                SizedBox(height: isSmallPhone ? 12 : 18),
                if (_sessionInvalidated) ...[
                  _buildSessionInvalidatedBanner(),
                  SizedBox(height: isSmallPhone ? 8 : 12),
                ],
                _buildLoginForm(isSmallPhone),
                SizedBox(height: isSmallPhone ? 10 : 14),
                _buildDeveloperCredit(isSmallPhone),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTagline() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Container(width: 20, height: 1, color: _kOrange.withAlpha(120)),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Text(
            'Secure · Reliable · Professional',
            style: GoogleFonts.dmSans(
              fontSize: 11,
              color: _kWhite.withAlpha(100),
              letterSpacing: 1.2,
              fontWeight: FontWeight.w400,
            ),
          ),
        ),
        Container(width: 20, height: 1, color: _kOrange.withAlpha(120)),
      ],
    );
  }

  Widget _buildBankTitle(
    bool isSmallPhone,
    bool isTablet, {
    bool large = false,
  }) {
    return Column(
      children: [
        Text(
          'DAILY ACTIVITY',
          style: GoogleFonts.dmSans(
            fontSize: large ? 38 : (isSmallPhone ? 22 : (isTablet ? 32 : 27)),
            fontWeight: FontWeight.w800,
            color: _kWhite,
            letterSpacing: 3.5,
          ),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 5),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(width: 28, height: 1.5, color: _kOrange.withAlpha(180)),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Text(
                'Daily KPI System',
                style: GoogleFonts.dmSans(
                  fontSize: isSmallPhone ? 11 : (large ? 15 : 13),
                  fontWeight: FontWeight.w500,
                  color: _kOrangeLight.withAlpha(200),
                  letterSpacing: 1.8,
                ),
              ),
            ),
            Container(width: 28, height: 1.5, color: _kOrange.withAlpha(180)),
          ],
        ),
      ],
    );
  }

  Widget _buildSessionInvalidatedBanner() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: _kAccentBlue,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _kOrange.withAlpha(180), width: 1.5),
        boxShadow: [
          BoxShadow(
            color: _kOrange.withAlpha(30),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: _kOrange.withAlpha(30),
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Icon(
              Icons.security_rounded,
              color: _kOrange,
              size: 18,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Your account has been signed in on another device. For security reasons, your previous session has been ended. Please log in again if needed.',
              style: GoogleFonts.dmSans(
                color: _kOrangeLight,
                fontWeight: FontWeight.w600,
                fontSize: 12,
                height: 1.45,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLoginForm(bool isSmallPhone) {
    return Container(
      padding: EdgeInsets.all(isSmallPhone ? 20 : 28),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [_kCardBlue.withAlpha(240), _kMidBlue.withAlpha(235)],
        ),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: _kOrange.withAlpha(55), width: 1.5),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlpha(140),
            blurRadius: 40,
            offset: const Offset(0, 16),
          ),
          BoxShadow(
            color: _kBrightBlue.withAlpha(35),
            blurRadius: 25,
            offset: const Offset(0, 4),
          ),
          BoxShadow(
            color: _kOrange.withAlpha(20),
            blurRadius: 20,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: _kOrange.withAlpha(25),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: _kOrange.withAlpha(80), width: 1),
                  ),
                  child: const Icon(
                    Icons.lock_person_rounded,
                    color: _kOrange,
                    size: 18,
                  ),
                ),
                const SizedBox(width: 12),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Sign In',
                      style: GoogleFonts.dmSans(
                        fontWeight: FontWeight.w800,
                        color: _kWhite,
                        fontSize: isSmallPhone ? 18 : 22,
                        letterSpacing: 0.3,
                      ),
                    ),
                    Text(
                      'Enter your credentials to continue',
                      style: GoogleFonts.dmSans(
                        fontWeight: FontWeight.w400,
                        color: _kWhite.withAlpha(130),
                        fontSize: isSmallPhone ? 10 : 11,
                      ),
                    ),
                  ],
                ),
              ],
            ),

            SizedBox(height: isSmallPhone ? 6 : 8),

            Container(
              height: 1,
              margin: const EdgeInsets.symmetric(vertical: 12),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    Colors.transparent,
                    _kOrange.withAlpha(80),
                    Colors.transparent,
                  ],
                ),
              ),
            ),

            _buildFieldLabel('Username', Icons.badge_outlined),
            const SizedBox(height: 7),
            TextFormField(
              controller: _usernameController,
              keyboardType: TextInputType.text,
              textInputAction: TextInputAction.next,
              autocorrect: false,
              style: GoogleFonts.dmSans(
                fontSize: isSmallPhone ? 14 : 15,
                fontWeight: FontWeight.w500,
                color: _kWhite,
              ),
              decoration: _inputDecoration(
                hint: 'Enter your username',
                icon: Icons.person_outline_rounded,
                isSmallPhone: isSmallPhone,
              ),
              validator: (v) => (v == null || v.trim().isEmpty)
                  ? 'Enter your username'
                  : null,
            ),
            SizedBox(height: isSmallPhone ? 16 : 20),

            _buildFieldLabel('Password', Icons.key_outlined),
            const SizedBox(height: 7),
            TextFormField(
              controller: _passwordController,
              obscureText: _obscurePassword,
              textInputAction: TextInputAction.done,
              onFieldSubmitted: (_) => _handleLogin(),
              style: GoogleFonts.dmSans(
                fontSize: isSmallPhone ? 14 : 15,
                fontWeight: FontWeight.w500,
                color: _kWhite,
              ),
              decoration: _inputDecoration(
                hint: 'Enter your password',
                icon: Icons.lock_outline_rounded,
                isSmallPhone: isSmallPhone,
                suffixIcon: IconButton(
                  onPressed: () =>
                      setState(() => _obscurePassword = !_obscurePassword),
                  icon: Icon(
                    _obscurePassword
                        ? Icons.visibility_off_outlined
                        : Icons.visibility_outlined,
                    color: _kOrange,
                    size: 20,
                  ),
                ),
              ),
              validator: (v) => (v == null || v.trim().isEmpty)
                  ? 'Enter your password'
                  : null,
            ),

            if (_errorMessage != null) ...[
              SizedBox(height: isSmallPhone ? 10 : 14),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 11,
                ),
                decoration: BoxDecoration(
                  color: Colors.red.withAlpha(22),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.redAccent.withAlpha(100)),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: Colors.red.withAlpha(30),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: const Icon(
                        Icons.error_outline_rounded,
                        color: Colors.redAccent,
                        size: 16,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        _errorMessage!,
                        style: GoogleFonts.dmSans(
                          color: Colors.redAccent,
                          fontWeight: FontWeight.w500,
                          fontSize: isSmallPhone ? 11 : 13,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],

            SizedBox(height: isSmallPhone ? 24 : 30),

            _buildSignInButton(isSmallPhone),
          ],
        ),
      ),
    );
  }

  Widget _buildSignInButton(bool isSmallPhone) {
    return AnimatedBuilder(
      animation: _shimmerAnimation,
      builder: (context, child) {
        return SizedBox(
          height: isSmallPhone ? 52 : 58,
          child: ElevatedButton(
            onPressed: _isLoading ? null : _handleLogin,
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.transparent,
              foregroundColor: _kWhite,
              disabledBackgroundColor: Colors.transparent,
              padding: EdgeInsets.zero,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              elevation: 0,
            ),
            child: Ink(
              decoration: BoxDecoration(
                gradient: _isLoading
                    ? LinearGradient(
                        colors: [
                          _kOrange.withAlpha(120),
                          _kOrangeLight.withAlpha(120),
                        ],
                      )
                    : const LinearGradient(
                        begin: Alignment.centerLeft,
                        end: Alignment.centerRight,
                        colors: [
                          Color(0xFFE67E00),
                          Color(0xFFFF8C00),
                          Color(0xFFFFAA33),
                          Color(0xFFFF8C00),
                        ],
                        stops: [0.0, 0.3, 0.7, 1.0],
                      ),
                borderRadius: BorderRadius.circular(16),
                boxShadow: _isLoading
                    ? []
                    : [
                        BoxShadow(
                          color: _kOrange.withAlpha(130),
                          blurRadius: 20,
                          offset: const Offset(0, 8),
                        ),
                        BoxShadow(
                          color: _kOrange.withAlpha(60),
                          blurRadius: 40,
                          offset: const Offset(0, 4),
                        ),
                      ],
              ),
              child: Container(
                alignment: Alignment.center,
                child: _isLoading
                    ? Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.5,
                              color: Colors.white,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Text(
                            'Signing In...',
                            style: GoogleFonts.dmSans(
                              fontWeight: FontWeight.w700,
                              fontSize: isSmallPhone ? 14 : 16,
                              color: _kWhite,
                            ),
                          ),
                        ],
                      )
                    : Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            'Sign In',
                            style: GoogleFonts.dmSans(
                              fontWeight: FontWeight.w800,
                              fontSize: isSmallPhone ? 15 : 17,
                              color: _kWhite,
                              letterSpacing: 0.8,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Container(
                            padding: const EdgeInsets.all(4),
                            decoration: BoxDecoration(
                              color: Colors.white.withAlpha(30),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: const Icon(
                              Icons.arrow_forward_rounded,
                              size: 16,
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildFieldLabel(String label, IconData icon) {
    return Row(
      children: [
        Icon(icon, color: _kOrange, size: 14),
        const SizedBox(width: 6),
        Text(
          label,
          style: GoogleFonts.dmSans(
            fontWeight: FontWeight.w600,
            color: _kOrangeLight.withAlpha(220),
            fontSize: 13,
          ),
        ),
      ],
    );
  }

  InputDecoration _inputDecoration({
    required String hint,
    required IconData icon,
    required bool isSmallPhone,
    Widget? suffixIcon,
  }) {
    return InputDecoration(
      hintText: hint,
      hintStyle: GoogleFonts.dmSans(
        color: _kWhite.withAlpha(55),
        fontWeight: FontWeight.w400,
        fontSize: isSmallPhone ? 12 : 13,
      ),
      prefixIcon: Container(
        margin: const EdgeInsets.all(10),
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          color: _kOrange.withAlpha(20),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Icon(icon, color: _kOrange, size: 16),
      ),
      suffixIcon: suffixIcon,
      filled: true,
      fillColor: _kAccentBlue.withAlpha(160),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: _kOrange.withAlpha(80)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: _kWhite.withAlpha(25)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: _kOrange, width: 1.8),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Colors.redAccent),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Colors.redAccent),
      ),
      contentPadding: EdgeInsets.symmetric(
        horizontal: 14,
        vertical: isSmallPhone ? 14 : 17,
      ),
    );
  }

  Widget _buildDeveloperCredit(bool isSmallPhone) {
    return Container(
      padding: EdgeInsets.symmetric(
        vertical: isSmallPhone ? 8 : 12,
        horizontal: isSmallPhone ? 12 : 18,
      ),
      decoration: BoxDecoration(
        color: _kAccentBlue.withAlpha(100),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _kOrange.withAlpha(45), width: 1),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: isSmallPhone ? 32 : 40,
            height: isSmallPhone ? 32 : 40,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: _kOrange.withAlpha(160), width: 1.5),
              boxShadow: [
                BoxShadow(
                  color: _kOrange.withAlpha(60),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(8.5),
              child: Image.asset(
                'assets/images/FBA9D58D-574E-4028-9AA8-D55E130BEAB5-1785414125249.jpg',
                fit: BoxFit.cover,
                semanticLabel: 'Developer Hussien H profile photo',
              ),
            ),
          ),
          SizedBox(width: isSmallPhone ? 10 : 14),
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Developed by Hussien.H',
                  style: GoogleFonts.dmSans(
                    fontSize: isSmallPhone ? 11 : 13,
                    fontWeight: FontWeight.w700,
                    color: _kOrange,
                    letterSpacing: 0.3,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  'Daily Activity · Daily KPI System',
                  style: GoogleFonts.dmSans(
                    fontSize: isSmallPhone ? 9 : 10,
                    color: _kOrangeLight.withAlpha(160),
                    fontWeight: FontWeight.w400,
                    letterSpacing: 0.2,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
