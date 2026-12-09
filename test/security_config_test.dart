import 'package:flutter_test/flutter_test.dart';
import 'package:gcmrlogistic/core/config/api_config.dart';

void main() {
  test('build rilis menolak alamat HTTP', () {
    expect(
      () => ApiConfig.ensureSecure('http://10.0.2.2:8000/api', release: true),
      throwsA(isA<StateError>()),
    );
    expect(
      () => ApiConfig.ensureSecure('HTTP://contoh.com/api', release: true),
      throwsA(isA<StateError>()),
    );
  });

  test('build rilis menerima HTTPS, build debug menerima HTTP', () {
    expect(
      ApiConfig.ensureSecure('https://logitrack.contoh.com/api', release: true),
      'https://logitrack.contoh.com/api',
    );
    expect(
      ApiConfig.ensureSecure('http://10.0.2.2:8000/api', release: false),
      'http://10.0.2.2:8000/api',
    );
  });

  test('alamat bawaan mode debug tetap dapat dipakai', () {
    expect(ApiConfig.baseUrl, startsWith('http'));
  });
}
