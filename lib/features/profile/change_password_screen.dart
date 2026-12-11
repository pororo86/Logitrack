import 'package:flutter/material.dart';

import '../../core/auth/app_services.dart';
import '../../core/network/api_exception.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/password_rules.dart';

typedef PasswordSubmit = Future<void> Function({
  required String current,
  required String next,
  required String confirmation,
});

class ChangePasswordScreen extends StatefulWidget {
  const ChangePasswordScreen({super.key, this.submit});

  /// Untuk pengujian: pengganti pemanggilan server.
  final PasswordSubmit? submit;

  @override
  State<ChangePasswordScreen> createState() => _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends State<ChangePasswordScreen> {
  final _current = TextEditingController();
  final _next = TextEditingController();
  final _confirm = TextEditingController();

  bool _hideCurrent = true;
  bool _hideNext = true;
  bool _hideConfirm = true;
  bool _saving = false;

  String? _currentError;
  String? _nextError;
  String? _confirmError;
  String? _banner;

  @override
  void dispose() {
    _current.dispose();
    _next.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _defaultSubmit({
    required String current,
    required String next,
    required String confirmation,
  }) => AppServices.I.session.changePassword(
    currentPassword: current,
    newPassword: next,
    confirmation: confirmation,
  );

  Future<void> _save() async {
    final current = _current.text;
    final next = _next.text;
    final confirm = _confirm.text;

    String? currentError;
    String? nextError;
    String? confirmError;

    if (current.isEmpty) {
      currentError = 'Password saat ini wajib diisi.';
    }

    if (next.isEmpty) {
      nextError = 'Password baru wajib diisi.';
    } else if (!PasswordRules.isValid(next)) {
      nextError = PasswordRules.problems(next).first;
    } else if (next == current) {
      nextError = 'Password baru harus berbeda dari password saat ini.';
    }

    if (confirm != next) {
      confirmError = 'Konfirmasi password tidak sama.';
    }

    if (currentError != null || nextError != null || confirmError != null) {
      setState(() {
        _currentError = currentError;
        _nextError = nextError;
        _confirmError = confirmError;
        _banner = null;
      });
      return;
    }

    FocusScope.of(context).unfocus();
    setState(() {
      _saving = true;
      _currentError = null;
      _nextError = null;
      _confirmError = null;
      _banner = null;
    });

    try {
      final submit = widget.submit ?? _defaultSubmit;
      await submit(current: current, next: next, confirmation: confirm);

      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      Navigator.of(context).pop(true);
      messenger.showSnackBar(
        const SnackBar(content: Text('Password berhasil diubah.')),
      );
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _currentError = e.fieldError('current_password');
        _nextError = e.fieldError('password');
        _banner = (_currentError == null && _nextError == null)
            ? e.message
            : null;
      });
    } catch (_) {
      if (mounted) setState(() => _banner = 'Terjadi kesalahan. Coba lagi.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final next = _next.text;
    final confirm = _confirm.text;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Ubah Password'),
        centerTitle: false,
        elevation: 0,
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        foregroundColor: AppColors.text,
        titleTextStyle: const TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.w800,
          color: AppColors.text,
        ),
      ),
      body: SafeArea(
        child: ListView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
          children: [
            const Text(
              'Gunakan password yang kuat. Perangkat lain yang masuk dengan '
              'akun ini akan keluar otomatis.',
              style: TextStyle(
                fontSize: 13.5,
                height: 1.45,
                color: AppColors.muted,
              ),
            ),
            const SizedBox(height: 18),
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: const Color(0xFFE3ECF7)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _PasswordField(
                    fieldKey: const Key('change-current'),
                    toggleKey: const Key('change-current-toggle'),
                    label: 'Password saat ini',
                    controller: _current,
                    hidden: _hideCurrent,
                    error: _currentError,
                    autofill: AutofillHints.password,
                    action: TextInputAction.next,
                    onToggle: () =>
                        setState(() => _hideCurrent = !_hideCurrent),
                    onChanged: (_) => setState(() => _currentError = null),
                  ),
                  const SizedBox(height: 16),
                  _PasswordField(
                    fieldKey: const Key('change-new'),
                    toggleKey: const Key('change-new-toggle'),
                    label: 'Password baru',
                    controller: _next,
                    hidden: _hideNext,
                    error: _nextError,
                    autofill: AutofillHints.newPassword,
                    action: TextInputAction.next,
                    onToggle: () => setState(() => _hideNext = !_hideNext),
                    onChanged: (_) => setState(() => _nextError = null),
                  ),
                  const SizedBox(height: 12),
                  _Rule(
                    key: const Key('rule-length'),
                    ok: PasswordRules.hasMinLength(next),
                    text: 'Minimal ${PasswordRules.minLength} karakter',
                  ),
                  _Rule(
                    key: const Key('rule-letter'),
                    ok: PasswordRules.hasLetter(next),
                    text: 'Mengandung huruf',
                  ),
                  _Rule(
                    key: const Key('rule-number'),
                    ok: PasswordRules.hasNumber(next),
                    text: 'Mengandung angka',
                  ),
                  const SizedBox(height: 16),
                  _PasswordField(
                    fieldKey: const Key('change-confirm'),
                    toggleKey: const Key('change-confirm-toggle'),
                    label: 'Ulangi password baru',
                    controller: _confirm,
                    hidden: _hideConfirm,
                    error: _confirmError,
                    autofill: AutofillHints.newPassword,
                    action: TextInputAction.done,
                    onToggle: () =>
                        setState(() => _hideConfirm = !_hideConfirm),
                    onChanged: (_) => setState(() => _confirmError = null),
                    onSubmitted: (_) => _saving ? null : _save(),
                  ),
                  const SizedBox(height: 12),
                  _Rule(
                    key: const Key('rule-match'),
                    ok: next.isNotEmpty && next == confirm,
                    text: 'Sama dengan password baru',
                  ),
                  if (_banner != null) ...[
                    const SizedBox(height: 16),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.softRed,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        _banner!,
                        key: const Key('change-error'),
                        style: const TextStyle(
                          color: AppColors.danger,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: FilledButton(
                      key: const Key('change-submit'),
                      onPressed: _saving ? null : _save,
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
                      child: _saving
                          ? const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.5,
                                color: Colors.white,
                              ),
                            )
                          : const Text('Simpan Password'),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PasswordField extends StatelessWidget {
  const _PasswordField({
    required this.fieldKey,
    required this.toggleKey,
    required this.label,
    required this.controller,
    required this.hidden,
    required this.onToggle,
    required this.onChanged,
    required this.autofill,
    required this.action,
    this.error,
    this.onSubmitted,
  });

  final Key fieldKey;
  final Key toggleKey;
  final String label;
  final TextEditingController controller;
  final bool hidden;
  final String? error;
  final String autofill;
  final TextInputAction action;
  final VoidCallback onToggle;
  final ValueChanged<String> onChanged;
  final ValueChanged<String>? onSubmitted;

  @override
  Widget build(BuildContext context) {
    OutlineInputBorder border(Color color, [double width = 1]) =>
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: color, width: width),
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(
            label,
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: AppColors.text,
            ),
          ),
        ),
        TextField(
          key: fieldKey,
          controller: controller,
          obscureText: hidden,
          textInputAction: action,
          autofillHints: [autofill],
          autocorrect: false,
          enableSuggestions: false,
          onChanged: onChanged,
          onSubmitted: onSubmitted,
          decoration: InputDecoration(
            filled: true,
            fillColor: const Color(0xFFF5F9FE),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 17,
            ),
            errorText: error,
            errorMaxLines: 3,
            suffixIcon: IconButton(
              key: toggleKey,
              tooltip: hidden ? 'Tampilkan password' : 'Sembunyikan password',
              icon: Icon(
                hidden
                    ? Icons.visibility_off_outlined
                    : Icons.visibility_outlined,
                color: AppColors.muted,
                size: 21,
              ),
              onPressed: onToggle,
            ),
            border: border(const Color(0xFFDCE5F1)),
            enabledBorder: border(const Color(0xFFDCE5F1)),
            focusedBorder: border(AppColors.primary, 1.6),
            errorBorder: border(AppColors.danger),
            focusedErrorBorder: border(AppColors.danger, 1.6),
          ),
        ),
      ],
    );
  }
}

class _Rule extends StatelessWidget {
  const _Rule({super.key, required this.ok, required this.text});

  final bool ok;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Row(
        children: [
          Icon(
            ok ? Icons.check_circle : Icons.radio_button_unchecked,
            size: 18,
            color: ok ? const Color(0xFF16A34A) : AppColors.muted,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 12.5,
                color: ok ? const Color(0xFF15803D) : AppColors.muted,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
