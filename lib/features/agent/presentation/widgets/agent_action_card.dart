import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/format/formatters.dart';
import '../../../../core/models/food_item.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../pantry/application/pantry_providers.dart';
import '../../application/agent_providers.dart';
import '../../domain/agent_policy.dart';
import '../../domain/agent_run.dart';
import '../suppliers_screen.dart';
import 'agent_edit_sheet.dart';
import 'agent_widgets.dart';

/// Kartu persetujuan satu aksi: dampaknya ditulis persis sebelum pengguna
/// memilih Setujui, Edit, atau Tolak (PRD §3.9).
class AgentActionCard extends ConsumerStatefulWidget {
  const AgentActionCard({
    super.key,
    required this.run,
    required this.action,
    required this.canWrite,
  });

  final AgentRun run;
  final AgentAction action;
  final bool canWrite;

  @override
  ConsumerState<AgentActionCard> createState() => _AgentActionCardState();
}

class _AgentActionCardState extends ConsumerState<AgentActionCard> {
  bool _busy = false;

  AgentAction get _action => widget.action;

  Future<void> _perform(
    Future<AgentRun> Function(AgentController controller) operation, {
    required String Function(AgentAction result) message,
  }) async {
    setState(() => _busy = true);
    try {
      final run = await operation(ref.read(agentControllerProvider.notifier));
      if (!mounted) return;
      showAgentSnack(context, message(run.action(_action.actionId)!));
    } on Object catch (error) {
      if (mounted) showAgentSnack(context, agentErrorMessage(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _approve() async {
    if (_action.type == AgentActionType.draftSupplierOrder) {
      final supplier = await pickSupplier(context);
      if (supplier == null || !mounted) return;
      await _perform(
        (c) => c.approveOrder(widget.run, _action, supplier),
        message: (_) =>
            'Draf untuk ${supplier.name} dibuka. Kirim sendiri dari WhatsApp.',
      );
      return;
    }
    await _perform(
      (c) => c.approve(widget.run, _action),
      message: (result) => switch (result.status) {
        AgentActionStatus.failed =>
          'Stok sudah berubah dan tidak cukup. Tidak ada stok yang dikurangi.',
        _ when _action.type == AgentActionType.deductStock =>
          'Stok diperbarui.',
        _ => 'Daftar belanja disimpan.',
      },
    );
  }

  Future<void> _edit() async {
    final payload = await showAgentEditSheet(context, _action.payload);
    if (payload == null || !mounted) return;
    await _perform(
      (c) => c.edit(widget.run, _action, payload),
      message: (_) => 'Perubahan disimpan. Aksi ini masih perlu disetujui.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final pantry = {
      for (final i
          in ref.watch(pantryControllerProvider).value ?? const <FoodItem>[])
        i.foodId: i,
    };
    final payload = _action.payload;
    final canRun =
        payload is! DeductStockPayload ||
        payload.items.every((i) => _enoughStock(i, pantry));

    return AgentCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              actionStatusChip(_action),
              if (_action.wasEdited)
                const AgentChip('Diedit', color: AppColors.textSecondary),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            _action.title,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
          ),
          if (_action.reason.isNotEmpty) ...[
            const SizedBox(height: 4),
            AgentNote(_action.reason),
          ],
          const SizedBox(height: 8),
          ...switch (payload) {
            DeductStockPayload() => _deductRows(payload, pantry),
            ShoppingListPayload() => [
              for (final i in payload.items) ShoppingItemRow(i),
              const Divider(color: AppColors.border),
              AgentValueRow(
                label: 'Total',
                value: formatRupiah(shoppingTotal(payload.items)),
                bold: true,
              ),
            ],
            SupplierOrderPayload() => [
              for (final i in payload.items)
                AgentValueRow(
                  label: i.name,
                  value: '${formatNumber(i.quantity)} ${i.unit}',
                ),
              const SizedBox(height: 6),
              const AgentNote(
                'Aplikasi hanya membuka WhatsApp dengan pesan terisi. Kamu '
                'yang menekan kirim.',
              ),
            ],
          },
          if (_action.isPending) ...[
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: FilledButton(
                    onPressed: widget.canWrite && canRun && !_busy
                        ? _approve
                        : null,
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.primary,
                    ),
                    child: _busy
                        ? const SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text('Setujui'),
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton(
                  onPressed: widget.canWrite && !_busy ? _edit : null,
                  child: const Text('Edit'),
                ),
                const SizedBox(width: 8),
                TextButton(
                  onPressed: widget.canWrite && !_busy
                      ? () => _perform(
                          (c) => c.reject(widget.run, _action),
                          message: (_) =>
                              'Aksi ditolak. Tidak ada data yang berubah.',
                        )
                      : null,
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.danger,
                  ),
                  child: const Text('Tolak'),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  bool _enoughStock(DeductItem item, Map<String, FoodItem> pantry) {
    final food = pantry[item.foodId];
    final available = food?.quantity;
    return food != null &&
        available != null &&
        canDeduct(item, food, available);
  }

  List<Widget> _deductRows(
    DeductStockPayload payload,
    Map<String, FoodItem> pantry,
  ) => [
    for (final item in payload.items)
      if (!_action.isPending)
        AgentValueRow(
          label: item.name,
          // Aksi yang tidak jadi berjalan tidak mengubah stok apa pun.
          value: _action.status == AgentActionStatus.executed
              ? _change(item.stockBefore, item.stockAfter, item.unit)
              : '${formatNumber(item.quantity)} ${item.unit}',
        )
      else if (_enoughStock(item, pantry))
        _pendingRow(item, pantry[item.foodId]!.quantity!)
      else
        AgentValueRow(
          label: item.name,
          value: '${formatNumber(item.quantity)} ${item.unit}',
          note: switch (pantry[item.foodId]) {
            null => 'Sudah tidak ada di Pantry. Edit untuk menghapusnya.',
            final food =>
              'Stok sekarang ${food.quantityLabel}, tidak cukup atau '
                  'satuannya berbeda. Edit jumlahnya.',
          },
          noteColor: AppColors.danger,
        ),
    if (_action.isPending) ...[
      const SizedBox(height: 6),
      const AgentNote('Setujui setelah selesai memasak.'),
    ],
  ];

  /// Memakai stok saat ini, bukan stok waktu rencana disusun.
  Widget _pendingRow(DeductItem item, num available) {
    final after = round3(available - item.quantity);
    return AgentValueRow(
      label: item.name,
      value: _change(available, after, item.unit),
      note: after == 0
          ? 'Habis, jadi dihapus dari Pantry beserta notifikasinya.'
          : null,
      noteColor: agentWarningText,
    );
  }

  static String _change(num before, num after, String unit) =>
      '${formatNumber(before)} $unit → ${formatNumber(after)} $unit';
}

class ShoppingItemRow extends StatelessWidget {
  const ShoppingItemRow(this.item, {super.key});

  final ShoppingItem item;

  @override
  Widget build(BuildContext context) => AgentValueRow(
    label: '${item.name} ${formatNumber(item.quantity)} ${item.unit}',
    value: formatRupiah(item.subtotal),
    note: shoppingPriceNote(item),
  );
}

/// Harga perkiraan AI wajib berlabel (PRD §3.9 aturan perhitungan 3).
String shoppingPriceNote(ShoppingItem item) {
  final price = '${formatRupiah(item.unitPrice)}/${item.unit}';
  return switch (item.priceSource) {
    PriceSource.estimate => '$price (perkiraan)',
    PriceSource.user => '$price (harga darimu)',
    PriceSource.pantry => price,
  };
}
