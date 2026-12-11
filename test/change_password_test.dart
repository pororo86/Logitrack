import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gcmrlogistic/core/auth/app_services.dart';
import 'package:gcmrlogistic/core/network/api_exception.dart';
import 'package:gcmrlogistic/core/storage/token_storage.dart';
import 'package:gcmrlogistic/core/theme/app_theme.dart';
import 'package:gcmrlogistic/core/utils/password_rules.dart';
import 'package:gcmrlogistic/features/profile/account_security_screen.dart';
import 'package:gcmrlogistic/features/profile/change_password_screen.dart';

class Call {
  Call(this.current, this.next, this.confirmation);

  final String current;
  final String next;
  final String confirmation;
}

Future<void> pumpScreen(
  WidgetTester tester,
  Widget screen, {
  Size size = const Size(390, 1400),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  AppServices.use(AppServices.create(storage: MemoryTokenStorage()));

  await tester.pumpWidget(MaterialApp(theme: buildAppTheme(), home: screen));
  await tester.pump();
}

Future<void> fill(
  WidgetTester tester, {
  String current = '',
  String next = '',
  String confirm = '',
}) async {
  await tester.enterText(find.byKey(const Key('change-current')), current);
  await tester.enterText(find.byKey(const Key('change-new')), next);
  await tester.enterText(find.byKey(const Key('change-confirm')), confirm);
  await tester.pump();
}

bool ruleOk(WidgetTester tester, String key) => find
    .descendant(
      of: find.byKey(Key(key)),
      matching: find.byIcon(Icons.check_circle),
    )
    .evaluate()
    .isNotEmpty;

void main() {
  group('PasswordRules', () {
    test('menolak yang pendek, tanpa huruf, atau tanpa angka', () {
      expect(PasswordRules.isValid('Abc12345'), isFalse);
      expect(PasswordRules.isValid('passwordpanjangsekali'), isFalse);
      expect(PasswordRules.isValid('12345678901234'), isFalse);
      expect(PasswordRules.problems('').length, 3);
    });

    test('menerima yang memenuhi syarat', () {
      expect(PasswordRules.isValid('PasswordBaru456'), isTrue);
      expect(PasswordRules.isValid('kata-sandi-1-kuat'), isTrue);
      expect(PasswordRules.problems('PasswordBaru456'), isEmpty);
    });
  });

  group('ChangePasswordScreen', () {
    testWidgets('menampilkan tiga kolom dan tombol simpan', (tester) async {
      await pumpScreen(tester, const ChangePasswordScreen());

      for (final text in [
        'Password saat ini',
        'Password baru',
        'Ulangi password baru',
        'Simpan Password',
      ]) {
        expect(find.text(text), findsOneWidget, reason: text);
      }
    });

    testWidgets('daftar syarat berubah saat mengetik', (tester) async {
      await pumpScreen(tester, const ChangePasswordScreen());

      expect(ruleOk(tester, 'rule-length'), isFalse);

      await tester.enterText(find.byKey(const Key('change-new')), 'abc');
      await tester.pump();
      expect(ruleOk(tester, 'rule-length'), isFalse);
      expect(ruleOk(tester, 'rule-letter'), isTrue);
      expect(ruleOk(tester, 'rule-number'), isFalse);

      await tester.enterText(
        find.byKey(const Key('change-new')),
        'PasswordBaru456',
      );
      await tester.enterText(
        find.byKey(const Key('change-confirm')),
        'PasswordBaru456',
      );
      await tester.pump();
      expect(ruleOk(tester, 'rule-length'), isTrue);
      expect(ruleOk(tester, 'rule-letter'), isTrue);
      expect(ruleOk(tester, 'rule-number'), isTrue);
      expect(ruleOk(tester, 'rule-match'), isTrue);
    });

    testWidgets('ikon mata menampilkan dan menyembunyikan password', (
      tester,
    ) async {
      await pumpScreen(tester, const ChangePasswordScreen());

      bool hidden() => tester
          .widget<TextField>(find.byKey(const Key('change-new')))
          .obscureText;

      expect(hidden(), isTrue);
      await tester.tap(find.byKey(const Key('change-new-toggle')));
      await tester.pump();
      expect(hidden(), isFalse);
    });

    testWidgets('isian tidak lengkap atau tidak sama tidak dikirim ke server', (
      tester,
    ) async {
      final calls = <Call>[];

      await pumpScreen(
        tester,
        ChangePasswordScreen(
          submit:
              ({required current, required next, required confirmation}) async {
                calls.add(Call(current, next, confirmation));
              },
        ),
      );

      // kosong
      await tester.tap(find.byKey(const Key('change-submit')));
      await tester.pump();
      expect(find.text('Password saat ini wajib diisi.'), findsOneWidget);
      expect(find.text('Password baru wajib diisi.'), findsOneWidget);

      // lemah
      await fill(
        tester,
        current: 'PasswordLama123',
        next: 'Abc12345',
        confirm: 'Abc12345',
      );
      await tester.tap(find.byKey(const Key('change-submit')));
      await tester.pump();
      expect(find.text('Password baru minimal 10 karakter.'), findsOneWidget);

      // konfirmasi berbeda
      await fill(
        tester,
        current: 'PasswordLama123',
        next: 'PasswordBaru456',
        confirm: 'PasswordBaru457',
      );
      await tester.tap(find.byKey(const Key('change-submit')));
      await tester.pump();
      expect(find.text('Konfirmasi password tidak sama.'), findsOneWidget);

      // sama dengan yang lama
      await fill(
        tester,
        current: 'PasswordLama123',
        next: 'PasswordLama123',
        confirm: 'PasswordLama123',
      );
      await tester.tap(find.byKey(const Key('change-submit')));
      await tester.pump();
      expect(
        find.text('Password baru harus berbeda dari password saat ini.'),
        findsOneWidget,
      );

      expect(calls, isEmpty);
    });

    testWidgets(
      'berhasil: mengirim nilai yang benar, menutup layar, dan memberi tahu',
      (tester) async {
        Call? received;
        bool? result;

        AppServices.use(AppServices.create(storage: MemoryTokenStorage()));
        tester.view.physicalSize = const Size(390, 1400);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(
          MaterialApp(
            theme: buildAppTheme(),
            home: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: ElevatedButton(
                    onPressed: () async {
                      result = await Navigator.of(context).push<bool>(
                        MaterialPageRoute(
                          builder: (_) => ChangePasswordScreen(
                            submit:
                                ({
                                  required current,
                                  required next,
                                  required confirmation,
                                }) async {
                                  received = Call(current, next, confirmation);
                                },
                          ),
                        ),
                      );
                    },
                    child: const Text('buka'),
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('buka'));
        await tester.pumpAndSettle();

        await fill(
          tester,
          current: 'PasswordLama123',
          next: 'PasswordBaru456',
          confirm: 'PasswordBaru456',
        );
        await tester.tap(find.byKey(const Key('change-submit')));
        await tester.pumpAndSettle();

        expect(received?.current, 'PasswordLama123');
        expect(received?.next, 'PasswordBaru456');
        expect(received?.confirmation, 'PasswordBaru456');
        expect(result, isTrue);
        expect(find.text('Password berhasil diubah.'), findsOneWidget);
        expect(find.text('Simpan Password'), findsNothing);
      },
    );

    testWidgets(
      'galat 422 dari server tampil di kolom yang tepat dan layar tetap terbuka',
      (tester) async {
        await pumpScreen(
          tester,
          ChangePasswordScreen(
            submit:
                ({
                  required current,
                  required next,
                  required confirmation,
                }) async {
                  throw const ApiException(
                    'Data yang dikirim tidak valid.',
                    statusCode: 422,
                    fieldErrors: {
                      'current_password': ['Password saat ini salah.'],
                    },
                  );
                },
          ),
        );

        await fill(
          tester,
          current: 'salah-salah-1',
          next: 'PasswordBaru456',
          confirm: 'PasswordBaru456',
        );
        await tester.tap(find.byKey(const Key('change-submit')));
        await tester.pumpAndSettle();

        expect(find.text('Password saat ini salah.'), findsOneWidget);
        expect(find.text('Simpan Password'), findsOneWidget);
      },
    );

    testWidgets('galat umum menampilkan pesan dan tombol aktif lagi', (
      tester,
    ) async {
      await pumpScreen(
        tester,
        ChangePasswordScreen(
          submit:
              ({required current, required next, required confirmation}) async {
                throw Exception('putus');
              },
        ),
      );

      await fill(
        tester,
        current: 'PasswordLama123',
        next: 'PasswordBaru456',
        confirm: 'PasswordBaru456',
      );
      await tester.tap(find.byKey(const Key('change-submit')));
      await tester.pumpAndSettle();

      expect(find.text('Terjadi kesalahan. Coba lagi.'), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(find.byKey(const Key('change-submit')))
            .onPressed,
        isNotNull,
      );
    });

    testWidgets('tidak meluap di layar sempit dengan teks besar', (
      tester,
    ) async {
      await pumpScreen(
        tester,
        const ChangePasswordScreen(),
        size: const Size(320, 3000),
      );

      expect(tester.takeException(), isNull);

      tester.platformDispatcher.textScaleFactorTestValue = 2.0;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pump();

      expect(tester.takeException(), isNull);
    });
  });

  group('AccountSecurityScreen', () {
    testWidgets('menampilkan informasi akun dan membuka ubah password', (
      tester,
    ) async {
      await pumpScreen(tester, const AccountSecurityScreen());

      expect(find.text('Akun & Keamanan'), findsOneWidget);
      expect(find.text('Ubah password'), findsOneWidget);
      expect(
        find.text('Email akun hanya dapat diubah oleh administrator.'),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('account-change-password')));
      await tester.pumpAndSettle();

      expect(find.text('Simpan Password'), findsOneWidget);
    });
  });
}
