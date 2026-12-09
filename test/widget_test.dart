import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gcmrlogistic/core/auth/app_services.dart';
import 'package:gcmrlogistic/core/storage/token_storage.dart';
import 'package:gcmrlogistic/main.dart';

void main() {
  testWidgets('Tanpa token tersimpan, layar login tampil', (tester) async {
    AppServices.use(AppServices.create(storage: MemoryTokenStorage()));

    await tester.pumpWidget(const LogiTrackApp());
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('login-logo')), findsOneWidget);
    expect(find.text('Masuk ke akun'), findsOneWidget);
    expect(find.text('Masuk'), findsOneWidget);
  });
}
