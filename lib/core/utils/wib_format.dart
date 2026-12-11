const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'Mei',
  'Jun',
  'Jul',
  'Agu',
  'Sep',
  'Okt',
  'Nov',
  'Des',
];

/// Waktu dari server (UTC) ke WIB (UTC+7).
DateTime? toWib(DateTime? t) => t?.toUtc().add(const Duration(hours: 7));

String _two(int n) => n.toString().padLeft(2, '0');

/// "9 Des 2026"
String wibDate(DateTime? t) {
  final d = toWib(t);
  return d == null ? '-' : '${d.day} ${_months[d.month - 1]} ${d.year}';
}

/// "15.00 WIB"
String wibTime(DateTime? t) {
  final d = toWib(t);
  return d == null ? '-' : '${_two(d.hour)}.${_two(d.minute)} WIB';
}

/// "9 Des 2026, 15.00 WIB"
String wibDateTime(DateTime? t) =>
    t == null ? '-' : '${wibDate(t)}, ${wibTime(t)}';
