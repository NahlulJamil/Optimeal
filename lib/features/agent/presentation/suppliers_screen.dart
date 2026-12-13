import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/connectivity/online_status.dart';
import '../../../core/connectivity/sync_status.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_widgets.dart';
import '../application/agent_providers.dart';
import '../domain/agent_policy.dart';
import '../domain/agent_records.dart';
import 'widgets/agent_widgets.dart';

/// Pemasok berisi nama dan nomor WhatsApp (PRD §3.9).
class SuppliersScreen extends ConsumerWidget {
  const SuppliersScreen({super.key});

  Future<void> _delete(
    BuildContext context,
    WidgetRef ref,
    Supplier supplier,
  ) async {
    final confirmed = await confirmAgentDelete(
      context,
      title: 'Hapus pemasok ini?',
      message: '${supplier.name} akan dihapus dari daftar pemasok.',
    );
    if (!confirmed) return;
    try {
      await ref.read(suppliersProvider.notifier).remove(supplier.supplierId);
    } on Object catch (error) {
      if (context.mounted) showAgentSnack(context, agentErrorMessage(error));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final suppliers = ref.watch(suppliersProvider);
    final canWrite = !ref.watch(writeBlockedProvider);
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const ScreenHeader(title: 'Pemasok'),
            Expanded(
              child: suppliers.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (_, _) => StateMessage(
                  icon: Icons.error_outline,
                  title: 'Pemasok belum bisa dimuat',
                  action: OutlinedButton(
                    onPressed: () => ref.invalidate(suppliersProvider),
                    child: const Text('Coba lagi'),
                  ),
                ),
                data: (list) => list.isEmpty
                    ? const StateMessage(
                        icon: Icons.storefront_outlined,
                        title: 'Belum ada pemasok',
                        message:
                            'Tambahkan pemasok agar agen bisa menyiapkan draf '
                            'pesanan WhatsApp.',
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
                        itemCount: list.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 10),
                        itemBuilder: (context, i) => AgentCard(
                          onTap: canWrite
                              ? () =>
                                    showSupplierForm(context, existing: list[i])
                              : null,
                          child: Row(
                            children: [
                              Expanded(child: _SupplierText(list[i])),
                              IconButton(
                                tooltip: 'Hapus ${list[i].name}',
                                onPressed: canWrite
                                    ? () => _delete(context, ref, list[i])
                                    : null,
                                icon: const Icon(Icons.delete_outline),
                              ),
                            ],
                          ),
                        ),
                      ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
              child: Column(
                children: [
                  PrimaryButton(
                    label: 'Tambah pemasok',
                    onPressed: canWrite
                        ? () => showSupplierForm(context)
                        : null,
                  ),
                  if (!canWrite) const OfflineHint(offlineActionMessage),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SupplierText extends StatelessWidget {
  const _SupplierText(this.supplier);

  final Supplier supplier;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        supplier.name,
        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
      ),
      const SizedBox(height: 2),
      AgentNote('+${supplier.whatsappNumber}'),
    ],
  );
}

/// Memilih pemasok untuk draf pesanan, atau menambah yang baru.
Future<Supplier?> pickSupplier(BuildContext context) =>
    showModalBottomSheet<Supplier>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: AppColors.background,
      builder: (_) => const _SupplierPicker(),
    );

class _SupplierPicker extends ConsumerWidget {
  const _SupplierPicker();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final suppliers = ref.watch(suppliersProvider);
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Pesan ke siapa?',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 12),
            if (suppliers.isLoading && !suppliers.hasValue)
              const Center(child: CircularProgressIndicator()),
            if (suppliers.hasError)
              const AgentNote(
                'Daftar pemasok belum bisa dimuat.',
                color: AppColors.danger,
              ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final s in suppliers.value ?? const <Supplier>[]) ...[
                    AgentCard(
                      onTap: () => Navigator.of(context).pop(s),
                      child: _SupplierText(s),
                    ),
                    const SizedBox(height: 10),
                  ],
                ],
              ),
            ),
            PrimaryButton(
              label: 'Tambah pemasok',
              onPressed: () async {
                final added = await showSupplierForm(context);
                if (added != null && context.mounted) {
                  Navigator.of(context).pop(added);
                }
              },
            ),
          ],
        ),
      ),
    );
  }
}

Future<Supplier?> showSupplierForm(
  BuildContext context, {
  Supplier? existing,
}) => showDialog<Supplier>(
  context: context,
  builder: (_) => _SupplierForm(existing: existing),
);

class _SupplierForm extends ConsumerStatefulWidget {
  const _SupplierForm({this.existing});

  final Supplier? existing;

  @override
  ConsumerState<_SupplierForm> createState() => _SupplierFormState();
}

class _SupplierFormState extends ConsumerState<_SupplierForm> {
  late final _name = TextEditingController(text: widget.existing?.name);
  late final _number = TextEditingController(
    text: switch (widget.existing) {
      final s? => '+${s.whatsappNumber}',
      null => '',
    },
  );
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _number.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final number = normalizeWhatsappNumber(_number.text);
    final problem = _name.text.trim().isEmpty
        ? 'Isi nama pemasok.'
        : number == null
        ? 'Nomor WhatsApp belum benar, mis. 0812 3456 7890.'
        : null;
    setState(() {
      _error = problem;
      _busy = problem == null;
    });
    if (problem != null) return;
    try {
      final supplier = await ref
          .read(suppliersProvider.notifier)
          .save(
            existing: widget.existing,
            name: _name.text,
            whatsappNumber: number!,
          );
      if (mounted) Navigator.of(context).pop(supplier);
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = agentErrorMessage(error);
      });
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.existing == null ? 'Tambah pemasok' : 'Ubah pemasok'),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const AgentFieldLabel('Nama'),
          TextField(
            key: const Key('supplier-name'),
            controller: _name,
            maxLength: 60,
            textCapitalization: TextCapitalization.words,
            decoration: agentFieldDecoration(hint: 'mis. Bu Tini Sayur')
                .copyWith(counterText: ''),
          ),
          const SizedBox(height: 12),
          const AgentFieldLabel('Nomor WhatsApp'),
          TextField(
            key: const Key('supplier-number'),
            controller: _number,
            keyboardType: TextInputType.phone,
            decoration: agentFieldDecoration(hint: 'mis. 0812 3456 7890'),
          ),
          const SizedBox(height: 8),
          const AgentNote('Nomor ini tidak pernah dikirim ke layanan AI.'),
          if (_error != null) ...[
            const SizedBox(height: 8),
            AgentNote(_error!, color: AppColors.danger),
          ],
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Batal'),
      ),
      TextButton(onPressed: _busy ? null : _save, child: const Text('Simpan')),
    ],
  );
}
