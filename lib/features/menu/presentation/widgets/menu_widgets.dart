import 'package:material_ui/material_ui.dart';

import '../../../../core/format/formatters.dart';
import '../../../../core/theme/app_colors.dart';
import '../../application/menu_providers.dart';
import '../../domain/menu_stock.dart';

/// Warna status dari Figma "Daftar Menu" (718:282).
abstract final class MenuColors {
  static const Color ok = AppColors.primary;
  static const Color okSoft = Color(0xFFD8F3DC);
  static const Color short = Color(0xFFB45309);
  static const Color shortSoft = Color(0xFFFFF4E5);
  static const Color shortBar = Color(0xFFF4A261);
  static const Color urgent = Color(0xFFC81E2B);
  static const Color urgentSoft = Color(0xFFFEE7E7);
  static const Color unknown = AppColors.textSecondary;
  static const Color unknownSoft = Color(0xFFEEF1EC);
  static const Color aiSoft = Color(0xFFEEF4E9);
  static const Color aiBorder = Color(0xFFC8E6CF);
}

class MenuBadge extends StatelessWidget {
  const MenuBadge(
    this.text, {
    super.key,
    required this.color,
    required this.background,
  });

  /// Status menu: Cukup, Kurang (n), atau Belum bisa dicek.
  factory MenuBadge.status(MenuReadiness readiness) =>
      switch (readiness.status) {
        MenuStockStatus.enough => const MenuBadge(
          'Stok Cukup',
          color: MenuColors.ok,
          background: MenuColors.okSoft,
        ),
        MenuStockStatus.short => MenuBadge(
          'Bahan Kurang (${readiness.short.length})',
          color: MenuColors.short,
          background: MenuColors.shortSoft,
        ),
        MenuStockStatus.unknown || null => const MenuBadge(
          'Belum bisa dicek',
          color: MenuColors.unknown,
          background: MenuColors.unknownSoft,
        ),
      };

  static const priority = MenuBadge(
    'Prioritas Olah',
    color: MenuColors.urgent,
    background: MenuColors.urgentSoft,
  );

  final String text;
  final Color color;
  final Color background;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(
      color: background,
      borderRadius: BorderRadius.circular(100),
    ),
    child: Text(
      text,
      style: TextStyle(
        fontSize: 10.5,
        fontWeight: FontWeight.w700,
        color: color,
      ),
    ),
  );
}

/// Pengganti foto. Menu tidak menyimpan foto (Contracts §3.10).
class MenuThumb extends StatelessWidget {
  const MenuThumb({super.key, this.size = 78});

  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: AppColors.primarySoft,
      borderRadius: BorderRadius.circular(14),
    ),
    child: Icon(Icons.restaurant, color: AppColors.primary, size: size * 0.4),
  );
}

/// Kotak catatan berwarna, mis. bahan yang kurang.
class MenuNotice extends StatelessWidget {
  const MenuNotice(
    this.text, {
    super.key,
    required this.icon,
    required this.color,
    required this.background,
  });

  final String text;
  final IconData icon;
  final Color color;
  final Color background;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
    decoration: BoxDecoration(
      color: background,
      borderRadius: BorderRadius.circular(10),
    ),
    child: Row(
      children: [
        Icon(icon, size: 16, color: color),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: TextStyle(
              fontSize: 11.5,
              height: 1.35,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ),
      ],
    ),
  );
}

/// `600 g`.
String amount(num value, String unit) => '${formatNumber(value)} $unit';

/// `hari ini` atau `sisa 2 hari`.
String remaining(int days) => days <= 0 ? 'hari terakhir' : 'sisa $days hari';

/// `Sawi (500 g), Kecap (20 ml)`.
String shortageText(Iterable<MenuLine> lines) => [
  for (final l in lines)
    '${l.ingredient.name} (${amount(l.stock.missing ?? 0, l.ingredient.unit)})',
].join(', ');

/// Penjelasan satu bahan terhadap Pantry, untuk detail dan form.
String stockNote(MenuLine line) {
  final i = line.ingredient;
  final need = 'Butuh ${amount(line.stock.need, i.unit)}/hari';
  if ((i.pantryName ?? '').trim().isEmpty) {
    return '$need · Belum dihubungkan ke Pantry';
  }
  final stock = line.stock.stock;
  if (stock == null) {
    return '$need · Jumlah atau satuan di Pantry belum cocok';
  }
  final places = line.locations.isEmpty
      ? ''
      : ' (${line.locations.join(', ')})';
  final past = line.hasPastEstimate
      ? ' · Bahan lewat estimasi masa simpan tidak dihitung'
      : '';
  return '$need · Pantry: ${amount(stock, i.unit)}$places$past';
}

({String label, Color color, Color background}) lineStatus(MenuLine line) {
  if (line.isShort) {
    return (
      label: 'Kurang ${amount(line.stock.missing ?? 0, line.ingredient.unit)}',
      color: MenuColors.short,
      background: MenuColors.shortSoft,
    );
  }
  if (!line.isEnough) {
    return (
      label: 'Belum bisa dicek',
      color: MenuColors.unknown,
      background: MenuColors.unknownSoft,
    );
  }
  return switch (line.expiresIn) {
    final days? => (
      label: 'Cukup, ${remaining(days)}',
      color: MenuColors.urgent,
      background: MenuColors.urgentSoft,
    ),
    null => (
      label: 'Cukup',
      color: MenuColors.ok,
      background: MenuColors.okSoft,
    ),
  };
}
