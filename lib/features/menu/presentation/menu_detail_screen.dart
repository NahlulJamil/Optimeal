import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/connectivity/online_status.dart';
import '../../../core/connectivity/sync_status.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_widgets.dart';
import '../../agent/presentation/widgets/agent_widgets.dart'
    show AgentCard, confirmAgentDelete, showAgentSnack;
import '../application/menu_providers.dart';
import '../domain/warung_menu.dart';
import 'menu_form_screen.dart';
import 'widgets/menu_widgets.dart';

/// Detail Menu (Figma 718:425). Tombol "Olah & Kurangi Stok" pada frame belum
/// ada di PRD §3.10; tempatnya dipakai untuk menghapus menu.
class MenuDetailScreen extends ConsumerStatefulWidget {
  const MenuDetailScreen({super.key, required this.menuId});

  final String menuId;

  @override
  ConsumerState<MenuDetailScreen> createState() => _MenuDetailScreenState();
}

class _MenuDetailScreenState extends ConsumerState<MenuDetailScreen> {
  bool _deleting = false;

  Future<void> _delete(WarungMenu menu) async {
    final confirmed = await confirmAgentDelete(
      context,
      title: 'Hapus menu ini?',
      message: '${menu.name} akan dihapus dari Menu Saya. Stok tidak berubah.',
    );
    if (!confirmed || !mounted) return;
    setState(() => _deleting = true);
    try {
      await ref.read(menusProvider.notifier).remove(menu.menuId);
      if (mounted) Navigator.of(context).pop();
    } on Object catch (error) {
      if (!mounted) return;
      setState(() => _deleting = false);
      showAgentSnack(context, menuErrorMessage(error));
    }
  }

  @override
  Widget build(BuildContext context) {
    final menu = ref
        .watch(menusProvider)
        .value
        ?.where((m) => m.menuId == widget.menuId)
        .firstOrNull;
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const ScreenHeader(title: 'Detail Menu'),
            Expanded(
              child: menu == null
                  ? const StateMessage(
                      icon: Icons.restaurant_menu,
                      title: 'Menu ini sudah tidak tersedia',
                    )
                  : _body(menu),
            ),
          ],
        ),
      ),
    );
  }

  Widget _body(WarungMenu menu) {
    final readiness = ref.watch(menuReadinessProvider)(menu.need);
    final canWrite = !ref.watch(writeBlockedProvider) && !_deleting;
    final expiring = readiness.expiring;
    final first = expiring.firstOrNull;
    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
      children: [
        Row(
          children: [
            const MenuThumb(size: 64),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    menu.name,
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    'Target ${menu.dailyPortions} porsi per hari',
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      MenuBadge.status(readiness),
                      if (first != null) MenuBadge.priority,
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        if (readiness.status == null)
          const MenuNotice(
            'Stok Pantry belum bisa dibaca.',
            icon: Icons.sync_problem,
            color: MenuColors.unknown,
            background: MenuColors.unknownSoft,
          )
        else
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: _Stat(
                    icon: Icons.check_circle_outline,
                    label: 'Kesiapan Stok',
                    value:
                        '${readiness.enoughCount} / '
                        '${menu.ingredients.length} Cukup',
                    color: MenuColors.ok,
                    background: MenuColors.aiSoft,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _Stat(
                    icon: Icons.schedule,
                    label: 'Mendekati Batas',
                    value: '${expiring.length} bahan',
                    color: first == null ? MenuColors.ok : MenuColors.urgent,
                    background: first == null
                        ? MenuColors.aiSoft
                        : MenuColors.urgentSoft,
                  ),
                ),
              ],
            ),
          ),
        if (first != null) ...[
          const SizedBox(height: 12),
          MenuNotice(
            '${first.ingredient.pantryName} di Pantry mendekati batas masa '
            'simpan (${remaining(first.expiresIn!)}). Periksa kondisinya. Bila '
            'masih layak, pakai untuk ${menu.name}.',
            icon: Icons.warning_amber,
            color: AppColors.danger,
            background: MenuColors.urgentSoft,
          ),
        ],
        const SizedBox(height: 18),
        const Text(
          'Kebutuhan Bahan vs Pantry',
          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 10),
        if (readiness.lines.isEmpty)
          for (final i in menu.ingredients)
            _IngredientRow(
              name: i.name,
              note: '${amount(i.quantityPerPortion, i.unit)} per porsi',
            )
        else
          for (final line in readiness.lines)
            _IngredientRow(
              name: line.ingredient.name,
              note: stockNote(line),
              status: lineStatus(line),
            ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: SizedBox(
                height: 48,
                child: OutlinedButton(
                  onPressed: canWrite ? () => _delete(menu) : null,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.danger,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: const Text('Hapus'),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              flex: 2,
              child: PrimaryButton(
                label: 'Ubah menu',
                onPressed: canWrite
                    ? () => openMenuForm(context, existing: menu)
                    : null,
              ),
            ),
          ],
        ),
        if (ref.watch(writeBlockedProvider))
          const OfflineHint(offlineActionMessage),
      ],
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
    required this.background,
  });

  final IconData icon;
  final String label;
  final String value;
  final Color color;
  final Color background;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
    decoration: BoxDecoration(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: AppColors.border),
    ),
    child: Row(
      children: [
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: background,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, size: 18, color: color),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                label,
                style: const TextStyle(
                  fontSize: 11,
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                value,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: color,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class _IngredientRow extends StatelessWidget {
  const _IngredientRow({required this.name, required this.note, this.status});

  final String name;
  final String note;
  final ({String label, Color color, Color background})? status;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: AgentCard(
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  note,
                  style: const TextStyle(
                    fontSize: 11,
                    height: 1.35,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          if (status case final s?) ...[
            const SizedBox(width: 8),
            MenuBadge(s.label, color: s.color, background: s.background),
          ],
        ],
      ),
    ),
  );
}
