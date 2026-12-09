import 'package:flutter/foundation.dart';

/// Alamat backend.
/// HP fisik : flutter run --dart-define=API_BASE_URL=http://192.168.x.x:8000/api
/// Rilis    : flutter build apk --release --dart-define=API_BASE_URL=https://domain-anda/api
class ApiConfig {
  static const String _override = String.fromEnvironment('API_BASE_URL');

  /// Build rilis menolak alamat selain HTTPS.
  static String get baseUrl => ensureSecure(_resolve(), release: kReleaseMode);

  static String _resolve() {
    if (_override.isNotEmpty) return _override;
    if (kIsWeb) return 'http://127.0.0.1:8000/api';
    if (defaultTargetPlatform == TargetPlatform.android) {
      return 'http://10.0.2.2:8000/api'; // alamat laptop dari emulator Android
    }
    return 'http://127.0.0.1:8000/api';
  }

  /// Token dan foto bukti tidak boleh lewat HTTP polos di aplikasi yang dirilis.
  static String ensureSecure(String url, {required bool release}) {
    if (release && !url.toLowerCase().startsWith('https://')) {
      throw StateError(
        'Build rilis wajib memakai HTTPS. Isi --dart-define=API_BASE_URL=https://... '
        '(nilai sekarang: $url)',
      );
    }
    return url;
  }

  static const connectTimeout = Duration(seconds: 15);
  static const receiveTimeout = Duration(seconds: 30);
}
