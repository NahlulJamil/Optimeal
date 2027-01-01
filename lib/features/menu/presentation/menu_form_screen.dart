import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/connectivity/online_status.dart';
import '../../../core/connectivity/sync_status.dart';
import '../../../core/models/food_item.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_widgets.dart';
import '../../agent/presentation/widgets/agent_widgets.dart'
    show
        AgentCard,
        AgentFieldLabel,
        AgentNote,
        agentFieldDecoration,
        showAgentSnack;
import '../../pantry/application/pantry_providers.dart';
import '../application/menu_providers.dart';
import '../domain/menu_stock.dart';
import '../domain/warung_menu.dart';
import 'widgets/menu_ingredient_sheet.dart';
import 'widgets/menu_widgets.dart';

/// Membuka form di atas bottom navigation, seperti pada Figma.
Future<void> openMenuForm(BuildContext context, {WarungMenu? existing}) =>
    Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute<void>(
        builder: (_) => MenuFormScreen(existing: existing),
      ),
    );

/// Satu baris bahan pada langkah validasi.
class _Row {
  _Row(this.ingredient);

  MenuIngredientNeed ingredient;

  /// Bahan yang tidak dicentang tidak ikut disimpan.
  bool confirmed = true;
}

/// Tambah atau ubah menu (Figma 718:531 dan 718:619).
///
/// Langkah 1 mengisi nama dan target porsi, langkah 2 memeriksa bahan. Tidak
/// ada yang tersimpan sebelum tombol simpan ditekan (PRD §3.10). Foto,
/// kategori, jadwal masak, dan deskripsi pada frame belum ada di Contracts
/// §3.10, jadi tidak dibuat.
class MenuFormScreen extends ConsumerStatefulWidget {
  const MenuFormScreen({super.key, this.existing});

  final WarungMenu? existing;

  @override
  ConsumerState<MenuFormScreen> createState() => _MenuFormScreenState();
}

class _MenuFormScreenState extends ConsumerState<MenuFormScreen> {
  late final _name = TextEditingController(text: widget.existing?.name);
  late final _portions = TextEditingController(
    text: widget.existing?.dailyPortions.toString(),
  );
  late final _rows = [
    for (final i in widget.existing?.ingredients ?? const []) _Row(i),
  ];

  /// Dibuat sekali, supaya simpan ulang setelah gagal tidak membuat menu kembar.
  late final _menuId =
      widget.existing?.menuId ??
      'menu_${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}';

  bool _onIngredients = false;
  bool _busy = false;
  bool _changed = false;
  bool _fromAi = false;
  String? _nameError;
  String? _portionsError;

  @override
  void dispose() {
    _name.dispose();
    _portions.dispose();
    super.dispose();
  }

  int? get _portionCount {
    final value = int.tryParse(_portions.text.trim());
    return value != null && value >= 1 && value <= MenuLimits.dailyPortions
        ? value
        : null;
  }

  List<MenuIngredientNeed> get _confirmed => [
    for (final r in _rows)
      if (r.confirmed) r.ingredient,
  ];

  bool _validateBasics() {
    setState(() {
      _nameError = _name.text.trim().isEmpty ? 'Isi nama menu.' : null;
      _portionsError = _portionCount == null
          ? 'Isi 1 sampai ${MenuLimits.dailyPortions} porsi.'
          : null;
    });
    return _nameError == null && _portionsError == null;
  }

  void _toIngredients() {
    if (!_validateBasics()) return;
    FocusScope.of(context).unfocus();
    setState(() => _onIngredients = true);
  }

  Future<void> _analyze() async {
    if (!_validateBasics()) return;
    FocusScope.of(context).unfocus();
    if (_rows.isNotEmpty) {
      final replace = await _confirm(
        title: 'Ganti daftar bahan?',
        message: 'Usulan AI akan menggantikan bahan yang sudah ada di form.',
        action: 'Ganti',
      );
      if (!replace || !mounted) return;
    }
    setState(() => _busy = true);
    try {
      final suggested = await ref
          .read(menuAiClientProvider)
          .analyze(_name.text.trim());
      final names = pantryNames(await _pantry());
      if (!mounted) return;
      setState(() {
        _rows
          ..clear()
          ..addAll([
            for (final i in suggested)
              _Row(
                MenuIngredientNeed(
                  name: i.name,
                  quantityPerPortion: i.quantityPerPortion,
                  unit: i.unit,
                  pantryName: matchPantryName(i.name, names),
                ),
              ),
          ]);
        _changed = true;
        _fromAi = true;
        _onIngredients = true;
      });
    } on Object catch (error) {
      if (mounted) showAgentSnack(context, menuErrorMessage(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Usulan AI tetap berguna walau Pantry gagal dibaca.
  Future<List<FoodItem>> _pantry() async {
    try {
      return await ref.read(pantryControllerProvider.future);
    } on Object {
      return const [];
    }
  }

  Future<void> _editRow([_Row? row]) async {
    final result = await showMenuIngredientSheet(
      context,
      existing: row?.ingredient,
      takenNames: {
        for (final r in _rows)
          if (r != row) r.ingredient.name.trim().toLowerCase(),
      },
    );
    if (result == null || !mounted) return;
    setState(() {
      if (row == null) {
        _rows.add(_Row(result));
      } else {
        row
          ..ingredient = result
          ..confirmed = true;
      }
      _changed = true;
    });
  }

  Future<void> _save() async {
    setState(() => _busy = true);
    final now = DateTime.now();
    try {
      await ref
          .read(menusProvider.notifier)
          .save(
            WarungMenu(
              menuId: _menuId,
              name: _name.text.trim(),
              dailyPortions: _portionCount!,
              ingredients: _confirmed,
              createdAt: widget.existing?.createdAt ?? now,
              updatedAt: now,
            ),
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text('${_name.text.trim()} tersimpan.')),
        );
      Navigator.of(context).pop();
    } on Object catch (error) {
      if (!mounted) return;
      setState(() => _busy = false);
      showAgentSnack(context, menuErrorMessage(error));
    }
  }

  Future<void> _back() async {
    if (_onIngredients) {
      if (!_busy) setState(() => _onIngredients = false);
      return;
    }
    if (_changed) {
      final leave = await _confirm(
        title: 'Buang perubahan?',
        message: 'Menu ini belum disimpan.',
        action: 'Buang',
      );
      if (!leave || !mounted) return;
    }
    Navigator.of(context).pop();
  }

  Future<bool> _confirm({
    required String title,
    required String message,
    required String action,
  }) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(title),
          content: Text(message),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Batal'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(action),
            ),
          ],
        ),
      ) ??
      false;

  @override
  Widget build(BuildContext context) {
    final canWrite = !ref.watch(writeBlockedProvider);
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_back());
      },
      child: Scaffold(
        backgroundColor: AppColors.background,
        body: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _header(),
              Expanded(
                child: _onIngredients
                    ? _ingredientStep(canWrite)
                    : _basicStep(canWrite),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _header() => Padding(
    padding: const EdgeInsets.fromLTRB(24, 12, 24, 8),
    child: Row(
      children: [
        CircleIconButton(
          icon: Icons.arrow_back,
          tooltip: 'Kembali',
          size: 40,
          onPressed: _back,
        ),
        Expanded(
          child: Column(
            children: [
              Text(
                _onIngredients
                    ? 'Periksa Bahan'
                    : widget.existing == null
                    ? 'Tambah Menu Baru'
                    : 'Ubah Menu',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (_onIngredients)
                Text(
                  '${_name.text.trim()} · $_portionCount porsi/hari',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: AppColors.textSecondary,
                  ),
                ),
            ],
          ),
        ),
        MenuBadge(
          _onIngredients ? '2 / 2' : '1 / 2',
          color: AppColors.primary,
          background: MenuColors.aiSoft,
        ),
      ],
    ),
  );

  // -------------------------------------------------------------------------
  // Langkah 1
  // -------------------------------------------------------------------------

  Widget _basicStep(bool canWrite) => ListView(
    padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
    children: [
      const AgentFieldLabel('Nama Menu Jualan'),
      TextField(
        key: const Key('menu-name'),
        controller: _name,
        enabled: !_busy,
        maxLength: MenuLimits.name,
        textCapitalization: TextCapitalization.words,
        onChanged: (_) => _changed = true,
        decoration: agentFieldDecoration(hint: 'mis. Dimsum Sawi').copyWith(
          counterText: '',
          errorText: _nameError,
          prefixIcon: const Icon(Icons.restaurant, size: 20),
        ),
      ),
      const SizedBox(height: 14),
      const AgentFieldLabel('Target Porsi per Hari'),
      TextField(
        key: const Key('menu-portions'),
        controller: _portions,
        enabled: !_busy,
        keyboardType: TextInputType.number,
        inputFormatters: [
          FilteringTextInputFormatter.digitsOnly,
          LengthLimitingTextInputFormatter(4),
        ],
        onChanged: (_) => _changed = true,
        decoration: agentFieldDecoration(hint: 'mis. 20')
            .copyWith(suffixText: 'porsi', errorText: _portionsError),
      ),
      const SizedBox(height: 18),
      const _AiCard(
        title: 'Prediksi Bahan Baku dengan AI',
        message:
            'AI mengusulkan bahan dan takaran per porsi. Kamu memeriksanya '
            'dulu sebelum disimpan.',
      ),
      const SizedBox(height: 18),
      PrimaryButton(
        label: 'Analisis Bahan dengan AI',
        busy: _busy,
        onPressed: canWrite ? _analyze : null,
      ),
      if (!canWrite) const OfflineHint(offlineActionMessage),
      const SizedBox(height: 6),
      TextButton(
        onPressed: _busy ? null : _toIngredients,
        child: Text(
          _rows.isEmpty
              ? 'Atau isi daftar bahan secara manual'
              : 'Lanjut ke daftar bahan',
        ),
      ),
    ],
  );

  // -------------------------------------------------------------------------
  // Langkah 2
  // -------------------------------------------------------------------------

  Widget _ingredientStep(bool canWrite) {
    final readiness = ref.watch(menuReadinessProvider)(
      MenuNeed(
        name: _name.text,
        dailyPortions: _portionCount!,
        ingredients: [for (final r in _rows) r.ingredient],
      ),
    );
    final lines = readiness.lines;
    final confirmed = _confirmed.length;
    final full = _rows.length >= MenuLimits.ingredients;
    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 6, 24, 24),
      children: [
        _AiCard(
          title: _fromAi
              ? 'AI mengusulkan ${_rows.length} bahan'
              : 'Bahan untuk satu porsi',
          message:
              'Periksa takaran dan hubungkan ke bahan Pantry. Bahan yang tidak '
              'dicentang tidak disimpan.',
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            const Expanded(
              child: Text(
                'Daftar Bahan',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
              ),
            ),
            Text(
              '$confirmed/${_rows.length} dipakai',
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: AppColors.primary,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        for (final (index, row) in _rows.indexed) ...[
          _IngredientTile(
            row: row,
            line: lines.elementAtOrNull(index),
            enabled: !_busy,
            onToggle: () => setState(() {
              row.confirmed = !row.confirmed;
              _changed = true;
            }),
            onEdit: () => _editRow(row),
            onRemove: () => setState(() {
              _rows.remove(row);
              _changed = true;
            }),
          ),
          const SizedBox(height: 8),
        ],
        OutlinedButton.icon(
          onPressed: _busy || full ? null : _editRow,
          icon: const Icon(Icons.add, size: 18),
          label: const Text('Tambah bahan manual'),
          style: OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(44),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
        ),
        if (full)
          const Padding(
            padding: EdgeInsets.only(top: 6),
            child: AgentNote('Maksimal ${MenuLimits.ingredients} bahan.'),
          ),
        if (confirmed > 0 && lines.isNotEmpty) ...[
          const SizedBox(height: 12),
          _Summary([
            for (final (index, row) in _rows.indexed)
              if (row.confirmed) lines[index],
          ]),
        ],
        const SizedBox(height: 16),
        PrimaryButton(
          label: 'Simpan ke Menu Saya',
          busy: _busy,
          onPressed: canWrite && confirmed > 0 ? _save : null,
        ),
        if (!canWrite)
          const OfflineHint(offlineActionMessage)
        else if (confirmed == 0)
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: AgentNote('Tambahkan minimal satu bahan untuk menyimpan.'),
          ),
      ],
    );
  }
}

class _AiCard extends StatelessWidget {
  const _AiCard({required this.title, required this.message});

  final String title;
  final String message;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
    decoration: BoxDecoration(
      color: MenuColors.aiSoft,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: MenuColors.aiBorder),
    ),
    child: Row(
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: AppColors.primary,
            borderRadius: BorderRadius.circular(11),
          ),
          child: const Icon(
            Icons.auto_awesome,
            size: 18,
            color: AppColors.surface,
          ),
        ),
        const SizedBox(width: 11),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: AppColors.primary,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                message,
                style: const TextStyle(
                  fontSize: 11.5,
                  height: 1.4,
                  color: Color(0xFF3E5244),
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class _IngredientTile extends StatelessWidget {
  const _IngredientTile({
    required this.row,
    required this.line,
    required this.enabled,
    required this.onToggle,
    required this.onEdit,
    required this.onRemove,
  });

  final _Row row;

  /// `null` selama Pantry belum terbaca.
  final MenuLine? line;
  final bool enabled;
  final VoidCallback onToggle;
  final VoidCallback onEdit;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final i = row.ingredient;
    final status = line == null ? null : lineStatus(line!);
    return AgentCard(
      onTap: enabled ? onEdit : null,
      child: Row(
        children: [
          SizedBox(
            width: 28,
            height: 32,
            child: Checkbox(
              value: row.confirmed,
              onChanged: enabled ? (_) => onToggle() : null,
              semanticLabel: 'Pakai ${i.name}',
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  i.name,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${amount(i.quantityPerPortion, i.unit)} per porsi',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (line case final l?) ...[
                  const SizedBox(height: 2),
                  Text(
                    (i.pantryName ?? '').isEmpty
                        ? stockNote(l)
                        : '${stockNote(l)} · ${status!.label}',
                    style: TextStyle(
                      fontSize: 11,
                      height: 1.35,
                      color: status!.color,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const Icon(
            Icons.edit_outlined,
            size: 16,
            color: AppColors.textSecondary,
          ),
          IconButton(
            tooltip: 'Hapus ${i.name}',
            onPressed: enabled ? onRemove : null,
            icon: const Icon(Icons.delete_outline, size: 20),
          ),
        ],
      ),
    );
  }
}

/// Ringkasan kecocokan dengan Pantry. Tiap bahan dihitung sekali.
class _Summary extends StatelessWidget {
  const _Summary(this.lines);

  final List<MenuLine> lines;

  @override
  Widget build(BuildContext context) {
    final enough = lines.where((l) => l.isEnough);
    final expiring = enough.where((l) => l.expiresIn != null).length;
    Widget cell(int count, String label, Color color) => Expanded(
      child: Column(
        children: [
          Text(
            '$count',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 10.5,
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.statTile,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          cell(enough.length - expiring, 'Stok aman', MenuColors.ok),
          cell(expiring, 'Mendekati batas', MenuColors.urgent),
          cell(
            lines.length - enough.length,
            'Kurang / belum dicek',
            MenuColors.short,
          ),
        ],
      ),
    );
  }
}
