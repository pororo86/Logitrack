/// Aturan password baru. Sama dengan server: minimal 10 karakter, ada huruf dan angka.
class PasswordRules {
  const PasswordRules._();

  static const minLength = 10;

  static bool hasMinLength(String v) => v.runes.length >= minLength;

  static bool hasLetter(String v) =>
      RegExp(r'\p{L}', unicode: true).hasMatch(v);

  static bool hasNumber(String v) => RegExp(r'[0-9]').hasMatch(v);

  /// Daftar masalah (kosong = lolos).
  static List<String> problems(String v) => [
    if (!hasMinLength(v)) 'Password baru minimal $minLength karakter.',
    if (!hasLetter(v)) 'Password baru harus mengandung huruf.',
    if (!hasNumber(v)) 'Password baru harus mengandung angka.',
  ];

  static bool isValid(String v) => problems(v).isEmpty;
}
