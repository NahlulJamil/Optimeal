import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/connectivity/online_status.dart';
import '../../../core/connectivity/sync_status.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_widgets.dart';
import '../../agent/presentation/widgets/agent_widgets.dart'
    show agentFieldDecoration;
import '../application/menu_providers.dart';
import '../domain/menu_stock.dart';
import '../domain/warung_menu.dart';
import 'menu_detail_screen.dart';
import 'menu_form_screen.dart';
import 'widgets/menu_widgets.dart';

typedef _Entry = ({WarungMenu menu, MenuReadiness readiness});

enum _Filter {
  all('Semua'),
  priority('Prioritas'),
  short('Kurang'),
  ready('Siap'),
  unknown('Belum bisa dicek');

  const _Filter(this.label);

  final String label;

  bool matches(_Entry e) => switch (this) {
    all => true,
    priority => e.readiness.expiring.isNotEmpty,
    short => e.readiness.status == MenuStockStatus.short,
    ready => e.readiness.status == MenuStockStatus.enough,
    unknown =>
      e.readiness.status == MenuStockStatus.unknown ||
          e.readiness.status == null,
  };
}

/// Menu Saya (Figma "Daftar Menu" 718:282). Foto, nama usaha, dan porsi per
/// batch pada frame tidak ada di Contracts §3.10, jadi tidak ditampilkan.
class MyMenusView extends ConsumerStatefulWidget {
  const MyMenusView({super.key});

  @override
  ConsumerState<MyMenusView> createState() => _MyMenusViewState();
}

class _MyMenusViewState extends ConsumerState<MyMenusView> {
  String _query = '';
  _Filter _filter = _Filter.all;

  bool _found(WarungMenu menu) {
    final q = _query.trim().toLowerCase();
    return menu.name.toLowerCase().contains(q) ||
        menu.ingredients.any((i) => i.name.toLowerCase().contains(q));
  }

  @override
  Widget build(BuildContext context) {
    final menus = ref.watch(menusProvider);
    final canWrite = !ref.watch(writeBlockedProvider);
    return menus.when(
      skipLoadingOnReload: true,
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (_, _) => StateMessage(
        icon: Icons.error_outline,
        title: 'Menu belum bisa dimuat',
        message: 'Silakan coba lagi.',
        action: OutlinedButton(
          onPressed: () => ref.invalidate(menusProvider),
          child: const Text('Coba lagi'),
        ),
      ),
      data: (list) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _header(list.length, canWrite),
          Expanded(child: list.isEmpty ? _empty(canWrite) : _content(list)),
        ],
      ),
    );
  }

  Widget _header(int count, bool canWrite) => Padding(
    padding: const EdgeInsets.fromLTRB(24, 4, 24, 12),
    child: Column(
      children: [
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Daftar Menu',
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '$count menu tersimpan',
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            FilledButton.icon(
              onPressed: canWrite ? () => openMenuForm(context) : null,
              icon: const Icon(Icons.add, size: 16),
              label: const Text('Tambah'),
            ),
          ],
        ),
        if (!canWrite) const OfflineHint(offlineActionMessage),
      ],
    ),
  );

  Widget _empty(bool canWrite) => Center(
    child: SingleChildScrollView(
      child: StateMessage(
        icon: Icons.restaurant_menu,
        title: 'Belum ada menu',
        message:
            'Catat menu jualanmu. AI mengusulkan bahannya, lalu Optimeal '
            'menunjukkan menu mana yang stoknya cukup.',
        action: FilledButton(
          onPressed: canWrite ? () => openMenuForm(context) : null,
          child: const Text('Tambah menu pertama'),
        ),
      ),
    ),
  );

  Widget _content(List<WarungMenu> menus) {
    final readiness = ref.watch(menuReadinessProvider);
    final entries = <_Entry>[
      for (final m in menus) (menu: m, readiness: readiness(m.need)),
    ];
    int count(_Filter f) => entries.where(f.matches).length;
    // Filter yang isinya habis tidak boleh menyembunyikan seluruh daftar.
    final filter = count(_filter) == 0 ? _Filter.all : _filter;
    final shown = [
      for (final e in entries)
        if (filter.matches(e) && _found(e.menu)) e,
    ];
    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
      children: [
        TextField(
          onChanged: (v) => setState(() => _query = v),
          decoration: agentFieldDecoration(
            hint: 'Cari menu jualan atau bahan...',
          ).copyWith(prefixIcon: const Icon(Icons.search, size: 20)),
        ),
        const SizedBox(height: 12),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final f in _Filter.values)
                if (f == _Filter.all || count(f) > 0)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: _FilterChip(
                      label: '${f.label} (${count(f)})',
                      filter: f,
                      selected: f == filter,
                      onTap: () => setState(() => _filter = f),
                    ),
                  ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (shown.isEmpty)
          const StateMessage(
            icon: Icons.search_off,
            title: 'Menu tidak ditemukan',
          ),
        for (final e in shown) ...[
          _MenuCard(entry: e),
          const SizedBox(height: 12),
        ],
      ],
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.filter,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final _Filter filter;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final (color, background, border) = selected
        ? (AppColors.surface, AppColors.primary, AppColors.primary)
        : switch (filter) {
            _Filter.priority => (
              MenuColors.urgent,
              MenuColors.urgentSoft,
              const Color(0xFFF8C7C7),
            ),
            _Filter.short => (
              MenuColors.short,
              MenuColors.shortSoft,
              const Color(0xFFF8D8AC),
            ),
            _ => (AppColors.textSecondary, AppColors.surface, AppColors.border),
          };
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: background,
        shape: StadiumBorder(side: BorderSide(color: border)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Text(
              label,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: color,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MenuCard extends StatelessWidget {
  const _MenuCard({required this.entry});

  final _Entry entry;

  @override
  Widget build(BuildContext context) {
    final (:menu, :readiness) = entry;
    final expiring = readiness.expiring.firstOrNull;
    final total = menu.ingredients.length;
    final color = switch (readiness.status) {
      MenuStockStatus.enough => MenuColors.ok,
      MenuStockStatus.short => MenuColors.short,
      _ => MenuColors.unknown,
    };
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        boxShadow: appCardShadow,
      ),
      child: Material(
        color: AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: AppColors.border),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => Navigator.of(context, rootNavigator: true).push(
            MaterialPageRoute<void>(
              builder: (_) => MenuDetailScreen(menuId: menu.menuId),
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              children: [
                Row(
                  children: [
                    const MenuThumb(),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(
                            width: double.infinity,
                            child: Wrap(
                              alignment: WrapAlignment.spaceBetween,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              spacing: 6,
                              runSpacing: 4,
                              children: [
                                MenuBadge.status(readiness),
                                if (expiring != null) MenuBadge.priority,
                                Text(
                                  '${menu.dailyPortions} porsi/hari',
                                  style: const TextStyle(
                                    fontSize: 10.5,
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 5),
                          Text(
                            menu.name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            readiness.status == null
                                ? '$total bahan'
                                : '${readiness.enoughCount}/$total bahan cukup',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: color,
                            ),
                          ),
                          const SizedBox(height: 6),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(4),
                            child: LinearProgressIndicator(
                              value: readiness.enoughCount / total,
                              minHeight: 5,
                              backgroundColor: MenuColors.unknownSoft,
                              color: readiness.status == MenuStockStatus.short
                                  ? MenuColors.shortBar
                                  : color,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                if (readiness.short.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  MenuNotice(
                    'Kurang: ${shortageText(readiness.short)}',
                    icon: Icons.info_outline,
                    color: MenuColors.short,
                    background: MenuColors.shortSoft,
                  ),
                ],
                if (expiring != null) ...[
                  const SizedBox(height: 10),
                  MenuNotice(
                    '${expiring.ingredient.pantryName} mendekati batas masa '
                    'simpan (${remaining(expiring.expiresIn!)}). Bisa dipakai '
                    'untuk ${menu.name}.',
                    icon: Icons.warning_amber,
                    color: AppColors.danger,
                    background: MenuColors.urgentSoft,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
