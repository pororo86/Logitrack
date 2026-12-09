import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gcmrlogistic/core/auth/app_services.dart';
import 'package:gcmrlogistic/core/storage/token_storage.dart';
import 'package:gcmrlogistic/core/theme/app_theme.dart';
import 'package:gcmrlogistic/features/auth/login_screen.dart';

Future<void> pumpLogin(
  WidgetTester tester, {
  Size size = const Size(390, 844),
  double textScale = 1.0,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  AppServices.use(AppServices.create(storage: MemoryTokenStorage()));

  await tester.pumpWidget(
    MaterialApp(
      theme: buildAppTheme(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: const LoginScreen(),
    ),
  );
  await tester.pump();
}

void main() {
  testWidgets('menampilkan semua teks desain', (tester) async {
    await pumpLogin(tester);

    for (final text in [
      'Monitoring Pengiriman\nLebih Mudah dan Akurat',
      'Masuk ke akun',
      'Akses dashboard LogiTrack Anda.',
      'Email perusahaan',
      'Kata sandi',
      'Ingat saya',
      'Lupa password?',
      'Masuk',
    ]) {
      expect(find.text(text), findsOneWidget, reason: text);
    }
  });

  testWidgets('logo memakai berkas yang dinyatakan di LoginScreen.logoAsset', (
    tester,
  ) async {
    await pumpLogin(tester);

    final image = tester.widget<Image>(find.byKey(const Key('login-logo')));
    var provider = image.image;
    if (provider is ResizeImage) provider = provider.imageProvider;

    expect((provider as AssetImage).assetName, LoginScreen.logoAsset);
  });

  testWidgets('tombol Google dan garis "atau" sudah tidak ada', (tester) async {
    await pumpLogin(tester);

    expect(find.text('Masuk dengan Google'), findsNothing);
    expect(find.text('atau'), findsNothing);
  });

  testWidgets(
    'kata sandi tersembunyi, dapat ditampilkan, lalu disembunyikan lagi',
    (tester) async {
      await pumpLogin(tester);

      bool obscured() => tester
          .widget<TextField>(find.byKey(const Key('login-password')))
          .obscureText;

      expect(obscured(), isTrue);

      await tester.tap(find.byKey(const Key('login-toggle-password')));
      await tester.pump();
      expect(obscured(), isFalse);

      await tester.tap(find.byKey(const Key('login-toggle-password')));
      await tester.pump();
      expect(obscured(), isTrue);
    },
  );

  testWidgets('"Ingat saya" tercentang dan dapat diubah', (tester) async {
    await pumpLogin(tester);

    bool checked() =>
        tester
            .widget<Checkbox>(find.byKey(const Key('login-remember')))
            .value ??
        false;

    expect(checked(), isTrue);

    await tester.tap(find.byKey(const Key('login-remember')));
    await tester.pump();
    expect(checked(), isFalse);

    await tester.tap(find.text('Ingat saya'));
    await tester.pump();
    expect(checked(), isTrue);
  });

  testWidgets('kolom kosong menampilkan galat tanpa menghubungi server', (
    tester,
  ) async {
    await pumpLogin(tester);

    await tester.enterText(find.byKey(const Key('login-email')), '');
    await tester.enterText(find.byKey(const Key('login-password')), '');
    await tester.tap(find.byKey(const Key('login-submit')));
    await tester.pump();

    expect(find.text('Email dan password wajib diisi.'), findsOneWidget);
  });

  testWidgets('"Lupa password?" mengarahkan ke administrator', (tester) async {
    await pumpLogin(tester);

    await tester.tap(find.byKey(const Key('login-forgot')));
    await tester.pump();

    expect(
      find.text(
        'Hubungi administrator perusahaan Anda untuk mengatur ulang kata sandi.',
      ),
      findsOneWidget,
    );
  });

  testWidgets(
    'tidak ada tampilan yang meluap di layar kecil, biasa, dan besar',
    (tester) async {
      for (final size in const [
        Size(320, 568),
        Size(390, 844),
        Size(800, 1280),
      ]) {
        await tester.pumpWidget(const SizedBox());
        await pumpLogin(tester, size: size);

        expect(tester.takeException(), isNull, reason: 'Meluap pada $size');
        expect(find.byKey(const Key('login-submit')), findsOneWidget);
      }
    },
  );

  testWidgets('tetap muat saat ukuran teks sistem diperbesar', (tester) async {
    for (final scale in const [1.3, 2.0]) {
      await tester.pumpWidget(const SizedBox());
      await pumpLogin(tester, size: const Size(320, 568), textScale: scale);

      expect(
        tester.takeException(),
        isNull,
        reason: 'Meluap pada teks ${scale}x',
      );
      expect(find.byKey(const Key('login-submit')), findsOneWidget);
    }
  });
}
