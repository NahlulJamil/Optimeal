import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/connectivity/online_status.dart';
import '../../../core/connectivity/sync_status.dart';
import '../../../core/format/formatters.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_widgets.dart';
import '../application/agent_providers.dart';
import '../domain/agent_run.dart';
import 'agent_screen.dart';
import 'widgets/agent_action_card.dart';
import 'widgets/agent_widgets.dart';

/// Satu rencana: jejak langkah, menu, belanja, dan kartu persetujuan. Dibuka
/// langsung setelah agen selesai, atau dari riwayat (PRD §4.8).
class AgentRunScreen extends ConsumerWidget {
  const AgentRunScreen({super.key, required this.runId});

  final String runId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final run = ref.watch(agentRunProvider(runId));
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const ScreenHeader(title: 'Rencana agen'),
            Expanded(
              child: run == null
                  ? const StateMessage(
                      icon: Icons.search_off,
                      title: 'Rencana ini tidak ditemukan',
                    )
                  : _RunBody(run: run),
            ),
          ],
        ),
      ),
    );
  }
}

class _RunBody extends ConsumerWidget {
  const _RunBody({required this.run});

  final AgentRun run;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final question = ref
        .watch(agentControllerProvider.notifier)
        .questionFor(run.runId);
    final plan = run.plan;
    final canWrite = !ref.watch(writeBlockedProvider);
    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
      children: [
        _GoalSummary(run: run),
        const AgentSectionTitle('Langkah agen'),
        _StepTrace(steps: run.steps),
        if (run.status == AgentRunStatus.needsInput) ...[
          const AgentSectionTitle('Agen bertanya'),
          if (question != null)
            _QuestionCard(
              // Pertanyaan baru memakai isian yang kosong lagi.
              key: ObjectKey(question),
              run: run,
              question: question,
            )
          else
            _RestartCard(goal: run.goal),
        ],
        if (plan != null) ...[
          const AgentSectionTitle('Rencana menu'),
          _PlanCard(plan: plan),
          if (plan.shopping.isNotEmpty) ...[
            const AgentSectionTitle('Perkiraan belanja'),
            _ShoppingCard(plan: plan),
          ],
        ],
        if (run.warnings.isNotEmpty) ...[
          const AgentSectionTitle('Perlu diperhatikan'),
          AgentCard(
            color: AppColors.dangerSoft,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final w in run.warnings)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: Text(
                      '• $w',
                      style: const TextStyle(fontSize: 13, height: 1.4),
                    ),
                  ),
              ],
            ),
          ),
        ],
        if (run.actions.isNotEmpty) ...[
          const AgentSectionTitle('Butuh persetujuanmu'),
          const AgentNote(
            'Putuskan satu per satu. Tidak ada yang dijalankan sebelum kamu '
            'setujui.',
          ),
          if (!canWrite) const OfflineHint(offlineActionMessage),
          for (final action in run.actions) ...[
            const SizedBox(height: 12),
            AgentActionCard(
              key: ValueKey(action.actionId),
              run: run,
              action: action,
              canWrite: canWrite,
            ),
          ],
        ],
        if (plan != null) ...[
          const SizedBox(height: 16),
          const AgentNote(
            'Jumlah bahan per porsi adalah rekomendasi, bukan jaminan. '
            'Periksa kondisi bahan sebelum dimasak.',
          ),
        ],
      ],
    );
  }
}

class _GoalSummary extends StatelessWidget {
  const _GoalSummary({required this.run});

  final AgentRun run;

  @override
  Widget build(BuildContext context) {
    final goal = run.goal;
    return AgentCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            goal.goal,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              height: 1.35,
            ),
          ),
          const SizedBox(height: 6),
          AgentNote(
            '${goal.portions} porsi · masak '
            '${formatDisplayDate(goal.cookDate)} · '
            '${goal.budget == null ? 'tanpa batas belanja' : 'batas '
                      '${formatRupiah(goal.budget!)}'}',
          ),
          for (final c in goal.clarifications) ...[
            const SizedBox(height: 8),
            AgentNote('${c.question}\nJawabanmu: ${c.answer}'),
          ],
          const SizedBox(height: 10),
          runStatusChip(run),
          if (run.rescuedValue > 0) ...[
            const SizedBox(height: 10),
            AgentNote(
              'Perkiraan nilai bahan terselamatkan: '
              '${formatRupiah(run.rescuedValue)}',
              color: AppColors.primary,
            ),
          ],
        ],
      ),
    );
  }
}

class _StepTrace extends StatelessWidget {
  const _StepTrace({required this.steps});

  final List<AgentStep> steps;

  static const _toolLabels = {
    'get_stock': 'Baca stok',
    'get_expiring_items': 'Cek masa simpan',
    'propose_menu': 'Susun menu',
    'calculate_shopping': 'Hitung belanja',
    'ask_user': 'Bertanya',
  };

  @override
  Widget build(BuildContext context) => AgentCard(
    child: Column(
      children: [
        for (final step in steps)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  step.ok ? Icons.check_circle : Icons.refresh,
                  size: 18,
                  color: step.ok ? AppColors.primary : agentWarningText,
                  semanticLabel: step.ok ? 'Berhasil' : 'Diulang agen',
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _toolLabels[step.tool] ?? step.tool,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      AgentNote(step.summary),
                    ],
                  ),
                ),
              ],
            ),
          ),
      ],
    ),
  );
}

class _QuestionCard extends ConsumerStatefulWidget {
  const _QuestionCard({super.key, required this.run, required this.question});

  final AgentRun run;
  final AgentQuestion question;

  @override
  ConsumerState<_QuestionCard> createState() => _QuestionCardState();
}

class _QuestionCardState extends ConsumerState<_QuestionCard> {
  final _answer = TextEditingController();
  final _unit = TextEditingController();
  bool _busy = false;
  String? _error;

  bool get _asksStock => widget.question.stockFoodId != null;

  @override
  void dispose() {
    _answer.dispose();
    _unit.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final quantity = parseNumber(_answer.text);
    final unit = _unit.text.trim();
    final problem = _asksStock
        ? (quantity == null || quantity <= 0 || unit.isEmpty
              ? 'Isi jumlah dan satuan, mis. 2 kg.'
              : null)
        : (_answer.text.trim().isEmpty ? 'Tulis jawabanmu dulu.' : null);
    setState(() {
      _error = problem;
      _busy = problem == null;
    });
    if (problem != null) return;
    final controller = ref.read(agentControllerProvider.notifier);
    try {
      _asksStock
          ? await controller.answerStock(widget.run, quantity!, unit)
          : await controller.answerText(widget.run, _answer.text);
    } on Object catch (error) {
      if (mounted) setState(() => _error = agentErrorMessage(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final online = ref.watch(onlineStatusProvider);
    return AgentCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            widget.question.text,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              height: 1.35,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                flex: 2,
                child: TextField(
                  key: const Key('agent-answer'),
                  controller: _answer,
                  maxLength: 300,
                  keyboardType: _asksStock
                      ? const TextInputType.numberWithOptions(decimal: true)
                      : TextInputType.text,
                  decoration: agentFieldDecoration(
                    hint: _asksStock ? 'Jumlah' : 'Jawabanmu',
                  ).copyWith(counterText: ''),
                ),
              ),
              if (_asksStock) ...[
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    key: const Key('agent-answer-unit'),
                    controller: _unit,
                    decoration: agentFieldDecoration(hint: 'Satuan, mis. kg'),
                  ),
                ),
              ],
            ],
          ),
          if (_asksStock)
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: AgentNote('Jawabanmu juga disimpan ke Pantry.'),
            ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: AgentNote(_error!, color: AppColors.danger),
            ),
          const SizedBox(height: 12),
          PrimaryButton(
            label: 'Jawab dan lanjutkan',
            busy: _busy,
            onPressed: online ? _submit : null,
          ),
        ],
      ),
    );
  }
}

/// Pertanyaan hanya hidup selama aplikasi terbuka, jadi riwayat lama
/// dilanjutkan dengan menjalankan tujuan yang sama.
class _RestartCard extends StatelessWidget {
  const _RestartCard({required this.goal});

  final AgentGoal goal;

  @override
  Widget build(BuildContext context) => AgentCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const AgentNote(
          'Rencana ini berhenti sebelum pertanyaan agen dijawab.',
        ),
        const SizedBox(height: 12),
        PrimaryButton(
          label: 'Susun ulang',
          onPressed: () => Navigator.of(context).pushReplacement(
            MaterialPageRoute<void>(
              builder: (_) => AgentScreen(initialGoal: goal),
            ),
          ),
        ),
      ],
    ),
  );
}

class _PlanCard extends StatelessWidget {
  const _PlanCard({required this.plan});

  final AgentPlan plan;

  @override
  Widget build(BuildContext context) => AgentCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (plan.summary.isNotEmpty) AgentNote(plan.summary),
        for (final menu in plan.menus) ...[
          const SizedBox(height: 12),
          Text(
            '${menu.name} · ${menu.portions} porsi',
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          for (final i in menu.ingredients)
            AgentValueRow(
              label: i.name,
              value: '${formatNumber(i.quantity)} ${i.unit}',
              // Stoknya bisa hanya cukup sebagian; sisanya ada di belanja.
              note: i.foodId == null ? null : 'Memakai stok Pantry',
              noteColor: AppColors.primary,
            ),
        ],
      ],
    ),
  );
}

class _ShoppingCard extends StatelessWidget {
  const _ShoppingCard({required this.plan});

  final AgentPlan plan;

  @override
  Widget build(BuildContext context) => AgentCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final i in plan.shopping) ShoppingItemRow(i),
        const Divider(color: AppColors.border),
        AgentValueRow(
          label: 'Total',
          value: formatRupiah(plan.total),
          bold: true,
          note: plan.overBudgetBy > 0
              ? 'Melebihi batas ${formatRupiah(plan.overBudgetBy)}'
              : null,
          noteColor: AppColors.danger,
        ),
      ],
    ),
  );
}
