import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/connectivity/online_status.dart';
import '../../../core/format/formatters.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_widgets.dart';
import '../../pantry/domain/shelf_life.dart';
import '../application/agent_providers.dart';
import '../domain/agent_run.dart';
import 'agent_run_screen.dart';
import 'shopping_lists_screen.dart';
import 'suppliers_screen.dart';
import 'widgets/agent_widgets.dart';

/// Agen Dapur: form tujuan, dampak, dan riwayat (PRD §3.9).
class AgentScreen extends ConsumerWidget {
  const AgentScreen({super.key, this.initialGoal});

  /// Mengisi form dari rencana lama ("Susun ulang").
  final AgentGoal? initialGoal;

  void _open(BuildContext context, Widget screen) =>
      Navigator.of(context)
          .push(MaterialPageRoute<void>(builder: (_) => screen));

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final runs = ref.watch(agentControllerProvider);
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const ScreenHeader(title: 'Agen Dapur'),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
                children: [
                  _GoalForm(initial: initialGoal),
                  const SizedBox(height: 16),
                  const _ImpactCard(),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: _LinkCard(
                          icon: Icons.shopping_basket_outlined,
                          label: 'Daftar belanja',
                          onTap: () =>
                              _open(context, const ShoppingListsScreen()),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _LinkCard(
                          icon: Icons.storefront_outlined,
                          label: 'Pemasok',
                          onTap: () => _open(context, const SuppliersScreen()),
                        ),
                      ),
                    ],
                  ),
                  const AgentSectionTitle('Riwayat'),
                  ..._history(context, ref, runs),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _history(
    BuildContext context,
    WidgetRef ref,
    AsyncValue<List<AgentRun>> runs,
  ) {
    final list = runs.value;
    if (list == null) {
      return [
        if (runs.hasError)
          StateMessage(
            icon: Icons.error_outline,
            title: 'Riwayat belum bisa dimuat',
            action: OutlinedButton(
              onPressed: () => ref.invalidate(agentControllerProvider),
              child: const Text('Coba lagi'),
            ),
          )
        else
          const Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: CircularProgressIndicator(),
            ),
          ),
      ];
    }
    if (list.isEmpty) {
      return const [
        AgentCard(
          child: AgentNote(
            'Belum ada rencana. Rencana yang disusun agen akan tersimpan di '
            'sini beserta keputusanmu.',
          ),
        ),
      ];
    }
    return [
      for (final run in list) ...[
        AgentCard(
          onTap: () => _open(context, AgentRunScreen(runId: run.runId)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                run.goal.goal,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  height: 1.3,
                ),
              ),
              const SizedBox(height: 4),
              AgentNote(
                '${run.goal.portions} porsi · masak '
                '${formatDisplayDate(run.goal.cookDate)}',
              ),
              const SizedBox(height: 10),
              runStatusChip(run),
            ],
          ),
        ),
        const SizedBox(height: 10),
      ],
    ];
  }
}

class _GoalForm extends ConsumerStatefulWidget {
  const _GoalForm({this.initial});

  final AgentGoal? initial;

  @override
  ConsumerState<_GoalForm> createState() => _GoalFormState();
}

class _GoalFormState extends ConsumerState<_GoalForm> {
  late final _goal = TextEditingController(text: widget.initial?.goal);
  late final _portions = TextEditingController(
    text: widget.initial?.portions.toString(),
  );
  late final _budget = TextEditingController(
    text: switch (widget.initial?.budget) {
      final budget? => formatNumber(budget),
      null => '',
    },
  );
  late DateTime _cookDate;
  bool _running = false;
  String? _error;

  DateTime get _today => dateOnly(ref.read(agentClockProvider)());

  @override
  void initState() {
    super.initState();
    final today = _today;
    final initial = widget.initial?.cookDate;
    // Bawaannya besok: menu biasanya disusun sehari sebelum memasak.
    _cookDate = initial != null && !initial.isBefore(today)
        ? initial
        : DateTime(today.year, today.month, today.day + 1);
  }

  @override
  void dispose() {
    _goal.dispose();
    _portions.dispose();
    _budget.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final today = _today;
    final picked = await showDatePicker(
      context: context,
      initialDate: _cookDate,
      firstDate: today,
      lastDate: DateTime(today.year, today.month, today.day + 30),
      helpText: 'Tanggal masak',
      cancelText: 'Batal',
      confirmText: 'Pilih',
    );
    if (picked != null) setState(() => _cookDate = picked);
  }

  Future<void> _run() async {
    final budgetText = _budget.text.trim();
    final budget = budgetText.isEmpty ? null : parseNumber(budgetText);
    final goal = AgentGoal(
      goal: _goal.text.trim(),
      portions: int.tryParse(_portions.text.trim()) ?? 0,
      cookDate: _cookDate,
      budget: budget,
    );
    final problem = budgetText.isNotEmpty && budget == null
        ? 'Tulis batas belanja dengan angka, mis. 150.000.'
        : goal.validate(today: _today);
    setState(() {
      _error = problem;
      _running = problem == null;
    });
    if (problem != null) return;
    FocusScope.of(context).unfocus();
    try {
      final run = await ref.read(agentControllerProvider.notifier).start(goal);
      if (!mounted) return;
      setState(() => _running = false);
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => AgentRunScreen(runId: run.runId),
        ),
      );
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _running = false;
        _error = agentErrorMessage(error);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final online = ref.watch(onlineStatusProvider);
    return AgentCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const AgentNote(
            'Tulis satu tujuan. Agen membaca Pantry, menyusun menu, dan '
            'menghitung belanja. Data baru berubah setelah kamu setujui.',
          ),
          const SizedBox(height: 16),
          const AgentFieldLabel('Tujuan'),
          TextField(
            key: const Key('agent-goal'),
            controller: _goal,
            minLines: 2,
            maxLines: 5,
            maxLength: AgentGoal.maxGoalLength,
            textCapitalization: TextCapitalization.sentences,
            decoration: agentFieldDecoration(
              hint:
                  'mis. Susun menu besok, habiskan stok yang hampir '
                  'kedaluwarsa',
            ).copyWith(counterText: ''),
          ),
          const SizedBox(height: 16),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const AgentFieldLabel('Jumlah porsi'),
                    TextField(
                      key: const Key('agent-portions'),
                      controller: _portions,
                      keyboardType: TextInputType.number,
                      decoration: agentFieldDecoration(hint: 'mis. 40'),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const AgentFieldLabel('Tanggal masak'),
                    OutlinedButton(
                      onPressed: _pickDate,
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(46),
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        alignment: Alignment.centerLeft,
                        foregroundColor: AppColors.textPrimary,
                        side: const BorderSide(color: AppColors.border),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: Text(formatDisplayDate(_cookDate)),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          const AgentFieldLabel('Batas belanja (opsional)'),
          TextField(
            key: const Key('agent-budget'),
            controller: _budget,
            keyboardType: TextInputType.number,
            decoration: agentFieldDecoration(
              hint: 'mis. 150.000',
              prefix: 'Rp',
            ),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(
                _error!,
                style: const TextStyle(color: AppColors.danger),
              ),
            ),
          const SizedBox(height: 16),
          PrimaryButton(
            label: 'Susun rencana',
            busy: _running,
            onPressed: online ? _run : null,
          ),
          if (_running)
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: AgentNote(
                'Agen sedang bekerja. Biasanya selesai dalam satu menit.',
              ),
            ),
          if (!online)
            const OfflineHint(
              'Kamu sedang offline. Agen Dapur membutuhkan koneksi internet.',
            ),
        ],
      ),
    );
  }
}

class _ImpactCard extends ConsumerWidget {
  const _ImpactCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final impact = ref.watch(agentImpactProvider);
    return AgentCard(
      color: AppColors.primarySoft,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Perkiraan nilai bahan terselamatkan',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: AppColors.primary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            formatRupiah(impact.rescuedValue),
            style: const TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w700,
              color: AppColors.primary,
            ),
          ),
          const SizedBox(height: 4),
          AgentNote(
            'Dihitung dari bahan dengan sisa masa simpan 3 hari atau kurang '
            'yang dipakai memasak.'
            '${impact.unpriced == 0 ? '' : ' ${impact.unpriced} bahan di '
                      'Pantry belum punya harga dan tidak ikut dihitung.'}',
          ),
        ],
      ),
    );
  }
}

class _LinkCard extends StatelessWidget {
  const _LinkCard({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => AgentCard(
    onTap: onTap,
    child: Row(
      children: [
        Icon(icon, size: 20, color: AppColors.primary),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            label,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
        ),
      ],
    ),
  );
}
