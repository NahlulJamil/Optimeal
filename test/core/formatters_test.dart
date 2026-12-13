import 'package:flutter_test/flutter_test.dart';
import 'package:optimeal/core/format/formatters.dart';

void main() {
  test('tanggal, rupiah, dan angka memakai format Indonesia', () {
    expect(formatDisplayDate(DateTime(2026, 5, 18)), '18 Mei 2026');
    expect(formatRupiah(14000), 'Rp14.000');
    expect(formatRupiah(1250000), 'Rp1.250.000');
    expect(formatRupiah(28.5), 'Rp28,5');
    expect(formatNumber(2.5), '2,5');
    expect(formatNumber(100), '100');
    expect(formatNumber(0.125), '0,125');
  });

  test('parseNumber membedakan ribuan dan desimal', () {
    expect(parseNumber('14.000'), 14000);
    expect(parseNumber('Rp 1.250.000'), 1250000);
    expect(parseNumber('2,5'), 2.5);
    expect(parseNumber('2.5'), 2.5);
    expect(parseNumber('0.250'), 0.25);
    expect(parseNumber('1.250,5'), 1250.5);
    for (final bad in ['', 'abc', '-5', '1.2.3', '12 kg']) {
      expect(parseNumber(bad), isNull, reason: bad);
    }
  });

  test('angka yang ditampilkan selalu terbaca kembali', () {
    for (final n in [0.125, 1, 2.5, 999, 1000, 1500, 12345.678, 2000000]) {
      expect(parseNumber(formatNumber(n)), n);
    }
  });
}
