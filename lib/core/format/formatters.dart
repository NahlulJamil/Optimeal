/// Format tampilan Bahasa Indonesia (Contracts §1). Data tetap tersimpan
/// sebagai angka dan ISO-8601; fungsi di sini hanya untuk layar.
library;

// Ditulis langsung supaya tidak perlu `initializeDateFormatting` saat start.
const _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun', //
  'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des',
];

/// `18 Mei 2026`.
String formatDisplayDate(DateTime date) {
  final d = date.toLocal();
  return '${d.day} ${_months[d.month - 1]} ${d.year}';
}

/// `14000` → `Rp14.000`. Pecahan rupiah (mis. harga per gram) tetap terlihat.
String formatRupiah(num value) => 'Rp${_decimal(value, 2)}';

/// `2.5` → `2,5`, `2000` → `2.000`.
String formatNumber(num value) => _decimal(value, 3);

String _decimal(num value, int maxFractionDigits) {
  final parts = value.abs().toStringAsFixed(maxFractionDigits).split('.');
  final whole = parts.first.replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (_) => '.',
  );
  final fraction = parts.last.replaceFirst(RegExp(r'0+$'), '');
  final sign = value < 0 ? '-' : '';
  return fraction.isEmpty ? '$sign$whole' : '$sign$whole,$fraction';
}

/// Membaca angka tulisan Indonesia: `14.000`, `Rp14.000`, `2,5`.
///
/// Titik dibaca sebagai pemisah ribuan hanya bila kelompoknya lengkap, jadi
/// `2.5` berarti dua setengah. `null` bila bukan angka.
num? parseNumber(String text) {
  var t = text.trim().replaceFirst(
    RegExp(r'^rp\.?\s*', caseSensitive: false),
    '',
  );
  if (RegExp(r'^[1-9]\d{0,2}(\.\d{3})+(,\d+)?$').hasMatch(t)) {
    t = t.replaceAll('.', '');
  }
  t = t.replaceFirst(',', '.');
  if (!RegExp(r'^\d+(\.\d+)?$').hasMatch(t)) return null;
  return num.parse(t);
}
