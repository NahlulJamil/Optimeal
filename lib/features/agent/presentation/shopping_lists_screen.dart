import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/connectivity/online_status.dart';
import '../../../core/connectivity/sync_status.dart';
import '../../../core/format/formatters.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_widgets.dart';
import '../application/agent_providers.dart';
import '../domain/agent_records.dart';
import 'widgets/agent_action_card.dart' show shoppingPriceNote;
import 'widgets/agent_widgets.dart';

/// Daftar belanja yang disetujui dari Agen Dapur (Contracts §3.8).
class ShoppingListsScreen extends ConsumerWidget {
  const ShoppingListsScreen({super.key});

  Future<void> _try(BuildContext context, Future<void> Function() run) async {
    try {
      await run();
    } on Object catch (error) {
      if (context.mounted) showAgentSnack(context, agentErrorMessage(error));
    }
  }

  Future<void> _delete(
    BuildContext context,
    WidgetRef ref,
    ShoppingList list,
  ) async {
    final confirmed = await confirmAgentDelete(
      context,
      title: 'Hapus daftar ini?',
      message: '"${list.title}" akan dihapus. Rencananya tetap ada di riwayat.',
    );
    if (!confirmed || !context.mounted) return;
    await _try(
      context,
      () => ref.read(shoppingListsProvider.notifier).remove(list.listId),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lists = ref.watch(shoppingListsProvider);
    final canWrite = !ref.watch(writeBlockedProvider);
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const ScreenHeader(title: 'Daftar belanja'),
            if (!canWrite)
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 24),
                child: OfflineHint(offlineActionMessage),
              ),
            Expanded(
              child: lists.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (_, _) => StateMessage(
                  icon: Icons.error_outline,
                  title: 'Daftar belanja belum bisa dimuat',
                  action: OutlinedButton(
                    onPressed: () => ref.invalidate(shoppingListsProvider),
                    child: const Text('Coba lagi'),
                  ),
                ),
                data: (all) => all.isEmpty
                    ? const StateMessage(
                        icon: Icons.shopping_basket_outlined,
                        title: 'Belum ada daftar belanja',
                        message:
                            'Setujui daftar belanja dari rencana Agen Dapur '
                            'untuk menyimpannya di sini.',
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
                        itemCount: all.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 12),
                        itemBuilder: (context, i) => _ListCard(
                          list: all[i],
                          onToggle: canWrite
                              ? (index, bought) => _try(
                                  context,
                                  () => ref
                                      .read(shoppingListsProvider.notifier)
                                      .setBought(all[i], index, bought),
                                )
                              : null,
                          onDelete: canWrite
                              ? () => _delete(context, ref, all[i])
                              : null,
                        ),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ListCard extends StatelessWidget {
  const _ListCard({required this.list, this.onToggle, this.onDelete});

  final ShoppingList list;
  final void Function(int index, bool bought)? onToggle;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) => AgentCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    list.title,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  AgentNote(
                    '${list.boughtCount} dari ${list.items.length} sudah dibeli',
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Hapus daftar',
              onPressed: onDelete,
              icon: const Icon(Icons.delete_outline),
            ),
          ],
        ),
        for (final (i, item) in list.items.indexed)
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            controlAffinity: ListTileControlAffinity.leading,
            activeColor: AppColors.primary,
            value: item.isBought,
            onChanged: onToggle == null ? null : (v) => onToggle!(i, v == true),
            title: Text(
              '${item.name} ${formatNumber(item.quantity)} ${item.unit}',
              style: TextStyle(
                fontSize: 14,
                decoration: item.isBought ? TextDecoration.lineThrough : null,
              ),
            ),
            subtitle: Text(shoppingPriceNote(item)),
            secondary: Text(formatRupiah(item.subtotal)),
          ),
        const Divider(color: AppColors.border),
        AgentValueRow(
          label: 'Total',
          value: formatRupiah(list.total),
          bold: true,
        ),
      ],
    ),
  );
}
