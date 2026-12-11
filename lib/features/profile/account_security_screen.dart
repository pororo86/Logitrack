import 'package:flutter/material.dart';

import '../../core/auth/app_services.dart';
import '../../core/theme/app_theme.dart';
import 'change_password_screen.dart';

/// "Akun & Keamanan": informasi akun (hanya baca) dan jalan ke ubah password.
class AccountSecurityScreen extends StatelessWidget {
  const AccountSecurityScreen({super.key});

  Widget _section(String title) => Padding(
    padding: const EdgeInsets.only(top: 22, bottom: 10),
    child: Text(
      title,
      style: const TextStyle(
        fontSize: 16,
        fontWeight: FontWeight.w800,
        color: AppColors.text,
      ),
    ),
  );

  Widget _row(String label, String value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 12),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          flex: 4,
          child: Text(
            label,
            style: const TextStyle(fontSize: 13.5, color: AppColors.muted),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          flex: 6,
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: const TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
              color: AppColors.text,
            ),
          ),
        ),
      ],
    ),
  );

  BoxDecoration get _card => BoxDecoration(
    color: Colors.white,
    borderRadius: BorderRadius.circular(18),
    border: Border.all(color: const Color(0xFFE3ECF7)),
  );

  @override
  Widget build(BuildContext context) {
    final user = AppServices.I.session.user;
    final email = (user?.email.isNotEmpty ?? false) ? user!.email : '-';
    final code = user?.driver?.driverCode ?? '-';
    final company = user?.driver?.companyName ?? '-';

    return Scaffold(
      appBar: AppBar(
        title: const Text('Akun & Keamanan'),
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
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
          children: [
            _section('Akun'),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              decoration: _card,
              child: Column(
                children: [
                  _row('Email', email),
                  const Divider(height: 1, color: Color(0xFFEDF2F9)),
                  _row('ID Driver', code),
                  const Divider(height: 1, color: Color(0xFFEDF2F9)),
                  _row('Perusahaan', company),
                ],
              ),
            ),
            const Padding(
              padding: EdgeInsets.only(top: 8, left: 4),
              child: Text(
                'Email akun hanya dapat diubah oleh administrator.',
                style: TextStyle(fontSize: 12.5, color: AppColors.muted),
              ),
            ),
            _section('Keamanan'),
            Material(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              clipBehavior: Clip.antiAlias,
              child: ListTile(
                key: const Key('account-change-password'),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18),
                ),
                leading: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: AppColors.softBlue,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.lock_outline,
                    color: AppColors.primary,
                  ),
                ),
                title: const Text(
                  'Ubah password',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: AppColors.text,
                  ),
                ),
                subtitle: const Text(
                  'Disarankan diganti secara berkala',
                  style: TextStyle(fontSize: 12.5, color: AppColors.muted),
                ),
                trailing: const Icon(
                  Icons.chevron_right,
                  color: AppColors.muted,
                ),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const ChangePasswordScreen(),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
