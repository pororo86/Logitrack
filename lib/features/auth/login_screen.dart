import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../core/auth/app_services.dart';
import '../../core/config/api_config.dart';
import '../../core/network/api_exception.dart';
import '../../core/theme/app_theme.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  /// Logo merek: ikon + tulisan LOGITRACK (+ baris kecil di bawahnya).
  /// HARUS sama persis (huruf besar/kecil) dengan nama berkas di disk DAN dengan entri di pubspec.yaml.
  static const logoAsset = 'assets/images/LOGITRACK-logo.png';

  /// false bila PNG hanya berisi ikon dan tulisan LOGITRACK, tanpa baris "LOGISTICS & TRACKING SOLUTIONS".
  static const logoIncludesTagline = true;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  static const _fieldFill = Color(0xFFF5F9FE);
  static const _fieldBorder = Color(0xFFDCE5F1);
  static const _checkColor = Color(0xFF5B6675);

  final _email = TextEditingController(
    text: kDebugMode ? 'budi@logitrack.test' : '',
  );
  final _password = TextEditingController(text: kDebugMode ? 'password' : '');
  final _passwordFocus = FocusNode();

  bool _hide = true;
  bool _remember = true;
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _error = AppServices.I.session.takeNotice();
  }

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _passwordFocus.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    final email = _email.text.trim();
    final password = _password.text;

    if (email.isEmpty || password.isEmpty) {
      setState(() => _error = 'Email dan password wajib diisi.');
      return;
    }

    FocusScope.of(context).unfocus();
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      await AppServices.I.session.login(email: email, password: password);
      // AuthGate otomatis pindah ke Dashboard.
    } on ApiException catch (e) {
      var message = e.fieldError('email') ?? e.message;
      if (kDebugMode && e.statusCode == null) {
        message =
            '$message\n[${ApiConfig.baseUrl}]'; // membantu mencari salah alamat
      }
      if (mounted) setState(() => _error = message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Terjadi kesalahan. Coba lagi.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _forgotPassword() {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text(
            'Hubungi administrator perusahaan Anda untuk mengatur ulang kata sandi.',
          ),
        ),
      );
  }

  InputDecoration _decoration({required String hint, Widget? suffix}) {
    OutlineInputBorder border(Color color, [double width = 1]) =>
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: color, width: width),
        );

    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(color: AppColors.muted, fontSize: 14.5),
      filled: true,
      fillColor: _fieldFill,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 17),
      suffixIcon: suffix,
      border: border(_fieldBorder),
      enabledBorder: border(_fieldBorder),
      focusedBorder: border(AppColors.primary, 1.6),
    );
  }

  Widget _label(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Text(
      text,
      style: const TextStyle(
        fontSize: 12.5,
        fontWeight: FontWeight.w700,
        color: AppColors.text,
      ),
    ),
  );

  Widget _errorBanner() => Container(
    width: double.infinity,
    margin: const EdgeInsets.only(bottom: 14),
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: AppColors.softRed,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Icon(Icons.error_outline, color: AppColors.danger, size: 20),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            _error!,
            key: const Key('login-error'),
            style: const TextStyle(
              color: AppColors.danger,
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    ),
  );

  /// "Ingat saya" di kiri, "Lupa password?" di kanan. Bila tidak muat (layar sempit atau ukuran teks sistem
  /// besar), tautan turun ke baris berikutnya dan tidak pernah meluap.
  Widget _rememberAndForgot() {
    return SizedBox(
      width: double.infinity,
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          InkWell(
            onTap: _loading
                ? null
                : () => setState(() => _remember = !_remember),
            borderRadius: BorderRadius.circular(8),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 2),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: 20,
                    height: 20,
                    child: Checkbox(
                      key: const Key('login-remember'),
                      value: _remember,
                      onChanged: _loading
                          ? null
                          : (v) => setState(() => _remember = v ?? false),
                      visualDensity: VisualDensity.compact,
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      activeColor: _checkColor,
                      side: const BorderSide(
                        color: Color(0xFF9AA7B8),
                        width: 1.5,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(5),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  const Flexible(
                    child: Text(
                      'Ingat saya',
                      style: TextStyle(fontSize: 13, color: AppColors.text),
                    ),
                  ),
                ],
              ),
            ),
          ),
          TextButton(
            key: const Key('login-forgot'),
            onPressed: _forgotPassword,
            style: TextButton.styleFrom(
              foregroundColor: AppColors.primary,
              minimumSize: const Size(0, 44),
              padding: const EdgeInsets.symmetric(horizontal: 4),
              textStyle: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
            child: const Text('Lupa password?'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final logoWidth = (width * 0.62).clamp(190.0, 270.0);

    return Scaffold(
      backgroundColor: const Color(0xFFF2F8FE),
      body: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFFF7FBFF), Color(0xFFEAF2FD)],
          ),
        ),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.fromLTRB(24, 24, 24, 28),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Column(
                  children: [
                    _BrandLogo(width: logoWidth),
                    if (!LoginScreen.logoIncludesTagline) ...[
                      const SizedBox(height: 6),
                      const Text(
                        'LOGISTICS & TRACKING SOLUTIONS',
                        style: TextStyle(
                          fontSize: 10,
                          letterSpacing: 1.4,
                          color: AppColors.muted,
                        ),
                      ),
                    ],
                    const SizedBox(height: 10),
                    const Text(
                      'Monitoring Pengiriman\nLebih Mudah dan Akurat',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 14.5,
                        height: 1.45,
                        color: AppColors.muted,
                      ),
                    ),
                    const SizedBox(height: 28),
                    _card(),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _card() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(22, 24, 22, 22),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(28),
        boxShadow: const [
          BoxShadow(
            color: Color(0x190D63FA),
            blurRadius: 32,
            offset: Offset(0, 14),
          ),
        ],
      ),
      child: AutofillGroup(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              header: true,
              child: const Text(
                'Masuk ke akun',
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.3,
                  color: AppColors.text,
                ),
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'Akses dashboard LogiTrack Anda.',
              style: TextStyle(fontSize: 14, color: AppColors.muted),
            ),
            const SizedBox(height: 22),
            _label('Email perusahaan'),
            TextField(
              key: const Key('login-email'),
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
              autofillHints: const [
                AutofillHints.username,
                AutofillHints.email,
              ],
              autocorrect: false,
              enableSuggestions: false,
              onSubmitted: (_) => _passwordFocus.requestFocus(),
              decoration: _decoration(hint: 'driver@perusahaan.com'),
            ),
            const SizedBox(height: 16),
            _label('Kata sandi'),
            TextField(
              key: const Key('login-password'),
              controller: _password,
              focusNode: _passwordFocus,
              obscureText: _hide,
              textInputAction: TextInputAction.done,
              autofillHints: const [AutofillHints.password],
              autocorrect: false,
              enableSuggestions: false,
              onSubmitted: (_) => _loading ? null : _login(),
              decoration: _decoration(
                hint: 'Masukkan kata sandi',
                suffix: IconButton(
                  key: const Key('login-toggle-password'),
                  tooltip: _hide
                      ? 'Tampilkan kata sandi'
                      : 'Sembunyikan kata sandi',
                  icon: Icon(
                    _hide
                        ? Icons.visibility_off_outlined
                        : Icons.visibility_outlined,
                    color: AppColors.muted,
                    size: 21,
                  ),
                  onPressed: () => setState(() => _hide = !_hide),
                ),
              ),
            ),
            const SizedBox(height: 6),
            _rememberAndForgot(),
            const SizedBox(height: 4),
            if (_error != null) _errorBanner(),
            SizedBox(
              width: double.infinity,
              height: 52,
              child: FilledButton(
                key: const Key('login-submit'),
                onPressed: _loading ? null : _login,
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  disabledBackgroundColor: AppColors.primary.withValues(
                    alpha: 0.6,
                  ),
                  disabledForegroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                  textStyle: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                child: _loading
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.5,
                          color: Colors.white,
                        ),
                      )
                    : const Text('Masuk'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BrandLogo extends StatelessWidget {
  const _BrandLogo({required this.width});

  final double width;

  @override
  Widget build(BuildContext context) {
    final pixelRatio = MediaQuery.devicePixelRatioOf(context);

    return Image.asset(
      LoginScreen.logoAsset,
      key: const Key('login-logo'),
      width: width,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.high,
      cacheWidth: (width * pixelRatio)
          .round(), // jangan membuka PNG besar pada ukuran penuh
      semanticLabel: 'LogiTrack, Logistics and Tracking Solutions',
      // Cadangan bila berkas rusak atau tidak termuat: login tetap bisa dipakai.
      errorBuilder: (context, error, stackTrace) =>
          const _LogoFallback(key: Key('login-logo-fallback')),
    );
  }
}

class _LogoFallback extends StatelessWidget {
  const _LogoFallback({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 72,
          height: 72,
          decoration: BoxDecoration(
            color: AppColors.primary,
            borderRadius: BorderRadius.circular(20),
          ),
          child: const Icon(
            Icons.local_shipping,
            color: Colors.white,
            size: 40,
          ),
        ),
        const SizedBox(height: 12),
        const Text(
          'LogiTrack',
          style: TextStyle(
            fontSize: 28,
            fontWeight: FontWeight.w800,
            color: AppColors.text,
          ),
        ),
      ],
    );
  }
}
