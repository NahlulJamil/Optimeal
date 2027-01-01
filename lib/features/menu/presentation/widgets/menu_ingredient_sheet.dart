import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/format/formatters.dart';
import '../../../../core/models/food_item.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/app_widgets.dart';
import '../../../agent/domain/agent_policy.dart' show round3;
import '../../../agent/presentation/widgets/agent_widgets.dart'
    show AgentFieldLabel, AgentNote, agentFieldDecoration;
import '../../../pantry/application/pantry_providers.dart';
import '../../application/menu_providers.dart';
import '../../domain/menu_stock.dart';
import '../../domain/warung_menu.dart';

/// Menambah atau mengubah satu bahan. [takenNames] (huruf kecil) dipakai untuk
/// menolak nama kembar.
Future<MenuIngredientNeed?> showMenuIngredientSheet(
  BuildContext context, {
  MenuIngredientNeed? existing,
  Set<String> takenNames = const {},
}) => showModalBottomSheet<MenuIngredientNeed>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  useSafeArea: true,
  backgroundColor: AppColors.background,
  builder: (_) => _IngredientSheet(existing: existing, takenNames: takenNames),
);

class _IngredientSheet extends ConsumerStatefulWidget {
  const _IngredientSheet({this.existing, required this.takenNames});

  final MenuIngredientNeed? existing;
  final Set<String> takenNames;

  @override
  ConsumerState<_IngredientSheet> createState() => _IngredientSheetState();
}

class _IngredientSheetState extends ConsumerState<_IngredientSheet> {
  late final _name = TextEditingController(text: widget.existing?.name);
  late final _quantity = TextEditingController(
    text: switch (widget.existing?.quantityPerPortion) {
      final q? => formatNumber(q),
      null => '',
    },
  );
  late final _unit = TextEditingController(text: widget.existing?.unit);
  late String? _pantryName = widget.existing?.pantryName;

  /// Setelah pemilik memilih sendiri, pilihan tidak diubah otomatis lagi.
  late bool _linkChosen = widget.existing != null;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _quantity.dispose();
    _unit.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _name.text.trim();
    final unit = _unit.text.trim();
    final parsed = parseNumber(_quantity.text);
    final quantity = parsed == null ? 0 : round3(parsed);
    final error = name.isEmpty
        ? 'Isi nama bahan.'
        : widget.takenNames.contains(name.toLowerCase())
        ? '$name sudah ada di daftar.'
        : quantity <= 0
        ? 'Isi takaran per porsi lebih dari 0, mis. 30 atau 0,5.'
        : unit.isEmpty
        ? 'Isi satuan, mis. g, ml, atau butir.'
        : null;
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    Navigator.of(context).pop(
      MenuIngredientNeed(
        name: name,
        quantityPerPortion: quantity,
        unit: unit,
        pantryName: _pantryName,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final names = pantryNames(
      ref.watch(pantryControllerProvider).value ?? const <FoodItem>[],
    );
    final linked = _pantryName;
    // Nama tersimpan bisa berbeda huruf besar, atau bahannya sudah habis.
    final selected = linked == null
        ? null
        : matchPantryName(linked, names) ?? linked;
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        24,
        0,
        24,
        24 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            widget.existing == null ? 'Tambah bahan' : 'Ubah bahan',
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 14),
          const AgentFieldLabel('Nama bahan'),
          TextField(
            key: const Key('ingredient-name'),
            controller: _name,
            maxLength: MenuLimits.ingredientName,
            textCapitalization: TextCapitalization.sentences,
            onChanged: (value) {
              if (_linkChosen) return;
              setState(() => _pantryName = matchPantryName(value, names));
            },
            decoration: agentFieldDecoration(hint: 'mis. Sawi')
                .copyWith(counterText: ''),
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const AgentFieldLabel('Takaran per porsi'),
                    TextField(
                      key: const Key('ingredient-quantity'),
                      controller: _quantity,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: agentFieldDecoration(hint: 'mis. 30'),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const AgentFieldLabel('Satuan'),
                    TextField(
                      key: const Key('ingredient-unit'),
                      controller: _unit,
                      maxLength: MenuLimits.unit,
                      decoration: agentFieldDecoration(hint: 'mis. g')
                          .copyWith(counterText: ''),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          const AgentFieldLabel('Bahan di Pantry'),
          InputDecorator(
            decoration: agentFieldDecoration(),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String?>(
                key: const Key('ingredient-pantry'),
                value: selected,
                isExpanded: true,
                isDense: true,
                items: [
                  const DropdownMenuItem(child: Text('Belum dihubungkan')),
                  if (selected != null && !names.contains(selected))
                    DropdownMenuItem(
                      value: selected,
                      child: Text(
                        '$selected (tidak ada di Pantry)',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  for (final n in names)
                    DropdownMenuItem(
                      value: n,
                      child: Text(n, overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: (value) => setState(() {
                  _pantryName = value;
                  _linkChosen = true;
                }),
              ),
            ),
          ),
          const SizedBox(height: 6),
          const AgentNote(
            'Stok dihitung dari bahan ini. Satuan yang bisa disamakan hanya '
            'g dengan kg dan ml dengan liter.',
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            AgentNote(_error!, color: AppColors.danger),
          ],
          const SizedBox(height: 16),
          PrimaryButton(label: 'Simpan bahan', onPressed: _submit),
        ],
      ),
    );
  }
}
