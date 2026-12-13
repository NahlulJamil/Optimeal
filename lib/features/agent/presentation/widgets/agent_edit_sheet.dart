import 'package:material_ui/material_ui.dart';

import '../../../../core/format/formatters.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/app_widgets.dart';
import '../../domain/agent_policy.dart';
import '../../domain/agent_run.dart';
import 'agent_widgets.dart';

/// Mengubah jumlah, harga, atau membuang butir sebelum aksi disetujui.
/// Mengembalikan `null` bila dibatalkan.
Future<AgentPayload?> showAgentEditSheet(
  BuildContext context,
  AgentPayload payload,
) => showModalBottomSheet<AgentPayload>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  backgroundColor: AppColors.background,
  builder: (_) => _EditSheet(payload: payload),
);

class _Row {
  _Row(this.source, {required this.name, required this.unit, required num qty})
    : initialQuantity = formatNumber(qty),
      initialPrice = source is ShoppingItem
          ? formatNumber(source.unitPrice)
          : null {
    quantity.text = initialQuantity;
    price?.text = initialPrice!;
  }

  factory _Row.deduct(DeductItem i) =>
      _Row(i, name: i.name, unit: i.unit, qty: i.quantity);
  factory _Row.shopping(ShoppingItem i) =>
      _Row(i, name: i.name, unit: i.unit, qty: i.quantity);
  factory _Row.order(OrderItem i) =>
      _Row(i, name: i.name, unit: i.unit, qty: i.quantity);

  final Object source;
  final String name;
  final String unit;
  final String initialQuantity;
  final String? initialPrice;
  final quantity = TextEditingController();
  late final TextEditingController? price = source is ShoppingItem
      ? TextEditingController()
      : null;

  void dispose() {
    quantity.dispose();
    price?.dispose();
  }
}

class _EditSheet extends StatefulWidget {
  const _EditSheet({required this.payload});

  final AgentPayload payload;

  @override
  State<_EditSheet> createState() => _EditSheetState();
}

class _EditSheetState extends State<_EditSheet> {
  late final List<_Row> _all = switch (widget.payload) {
    DeductStockPayload(:final items) => [for (final i in items) _Row.deduct(i)],
    ShoppingListPayload(:final items) => [
      for (final i in items) _Row.shopping(i),
    ],
    SupplierOrderPayload(:final items) => [
      for (final i in items) _Row.order(i),
    ],
  };
  late final List<_Row> _rows = [..._all];
  String? _error;

  @override
  void dispose() {
    for (final r in _all) {
      r.dispose();
    }
    super.dispose();
  }

  void _save() {
    if (_rows.isEmpty) {
      setState(
        () => _error = 'Sisakan minimal satu bahan, atau tolak aksinya.',
      );
      return;
    }
    final quantities = <_Row, num>{};
    final prices = <_Row, num>{};
    for (final r in _rows) {
      final quantity = parseNumber(r.quantity.text);
      final price = r.price == null ? 0 : parseNumber(r.price!.text);
      // Tiga desimal adalah ketelitian yang disimpan.
      if (quantity == null || round3(quantity) <= 0) {
        setState(() => _error = 'Isi jumlah ${r.name} lebih dari 0.');
        return;
      }
      if (price == null) {
        setState(() => _error = 'Isi harga ${r.name} dengan angka.');
        return;
      }
      quantities[r] = round3(quantity);
      prices[r] = price;
    }
    Navigator.of(context).pop(switch (widget.payload) {
      DeductStockPayload() => DeductStockPayload([
        for (final r in _rows)
          (r.source as DeductItem).copyWith(quantity: quantities[r]),
      ]),
      ShoppingListPayload(:final title) => ShoppingListPayload(
        title: title,
        items: [
          for (final r in _rows)
            (r.source as ShoppingItem).copyWith(
              quantity: quantities[r],
              // Harga yang tidak disentuh tetap memakai sumber asalnya.
              unitPrice: r.price!.text == r.initialPrice ? null : prices[r],
              priceSource: r.price!.text == r.initialPrice
                  ? null
                  : PriceSource.user,
            ),
        ],
      ),
      SupplierOrderPayload() => SupplierOrderPayload([
        for (final r in _rows)
          (r.source as OrderItem).copyWith(quantity: quantities[r]),
      ]),
    });
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: Padding(
      padding: EdgeInsets.fromLTRB(
        24,
        0,
        24,
        24 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Edit aksi',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 12),
          Flexible(
            child: ListView(
              shrinkWrap: true,
              children: [
                for (final r in _rows)
                  Padding(
                    key: ObjectKey(r),
                    padding: const EdgeInsets.only(bottom: 14),
                    child: _EditRow(
                      row: r,
                      onRemove: () => setState(() => _rows.remove(r)),
                    ),
                  ),
              ],
            ),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: AgentNote(_error!, color: AppColors.danger),
            ),
          PrimaryButton(label: 'Simpan perubahan', onPressed: _save),
        ],
      ),
    ),
  );
}

class _EditRow extends StatelessWidget {
  const _EditRow({required this.row, required this.onRemove});

  final _Row row;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    const number = TextInputType.numberWithOptions(decimal: true);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AgentFieldLabel(row.name),
        Row(
          children: [
            Expanded(
              child: TextField(
                key: Key('edit-quantity-${row.name}'),
                controller: row.quantity,
                keyboardType: number,
                decoration: agentFieldDecoration().copyWith(
                  suffixText: row.unit,
                ),
              ),
            ),
            if (row.price != null) ...[
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  key: Key('edit-price-${row.name}'),
                  controller: row.price,
                  keyboardType: number,
                  decoration: agentFieldDecoration(prefix: 'Rp')
                      .copyWith(suffixText: '/${row.unit}'),
                ),
              ),
            ],
            IconButton(
              tooltip: 'Hapus ${row.name}',
              onPressed: onRemove,
              icon: const Icon(Icons.close, color: AppColors.danger),
            ),
          ],
        ),
      ],
    );
  }
}
