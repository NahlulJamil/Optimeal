import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_colors.dart';
import '../../domain/agent_run.dart';

/// Komponen bersama layar Agen Dapur. Layarnya belum ada di Figma (PRD §12.3
/// butir 18), jadi gayanya mengikuti kartu, field, dan chip yang sudah dipakai.

class AgentCard extends StatelessWidget {
  const AgentCard({super.key, required this.child, this.color, this.onTap});

  final Widget child;
  final Color? color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: color ?? AppColors.surface,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(16),
      side: color == null
          ? const BorderSide(color: AppColors.border)
          : BorderSide.none,
    ),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: Padding(padding: const EdgeInsets.all(16), child: child),
    ),
  );
}

class AgentSectionTitle extends StatelessWidget {
  const AgentSectionTitle(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 24, bottom: 10),
    child: Text(
      text,
      style: const TextStyle(
        fontSize: 16,
        fontWeight: FontWeight.w700,
        color: AppColors.textPrimary,
      ),
    ),
  );
}

class AgentFieldLabel extends StatelessWidget {
  const AgentFieldLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Text(
      text,
      style: const TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w600,
        color: AppColors.textLabel,
      ),
    ),
  );
}

InputDecoration agentFieldDecoration({String? hint, String? prefix}) {
  final border = OutlineInputBorder(
    borderRadius: BorderRadius.circular(12),
    borderSide: const BorderSide(color: AppColors.border),
  );
  return InputDecoration(
    hintText: hint,
    prefixText: prefix,
    isDense: true,
    filled: true,
    fillColor: AppColors.surface,
    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
    border: border,
    enabledBorder: border,
    focusedBorder: border.copyWith(
      borderSide: const BorderSide(color: AppColors.primary),
    ),
  );
}

/// Teks kecil abu-abu untuk keterangan.
class AgentNote extends StatelessWidget {
  const AgentNote(this.text, {super.key, this.color});

  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: TextStyle(
      fontSize: 12,
      height: 1.4,
      color: color ?? AppColors.textSecondary,
    ),
  );
}

/// Baris "nama … nilai" pada rencana, kartu, dan daftar belanja.
class AgentValueRow extends StatelessWidget {
  const AgentValueRow({
    super.key,
    required this.label,
    required this.value,
    this.note,
    this.noteColor,
    this.bold = false,
  });

  final String label;
  final String value;
  final String? note;
  final Color? noteColor;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      fontSize: 14,
      height: 1.3,
      fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
      color: AppColors.textPrimary,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: Text(label, style: style)),
              const SizedBox(width: 12),
              Flexible(
                child: Text(value, textAlign: TextAlign.end, style: style),
              ),
            ],
          ),
          if (note != null) AgentNote(note!, color: noteColor),
        ],
      ),
    );
  }
}

class AgentChip extends StatelessWidget {
  const AgentChip(this.text, {super.key, required this.color});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(999),
    ),
    child: Text(
      text,
      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: color),
    ),
  );
}

/// Teks jingga harus lebih gelap dari [AppColors.warning] agar terbaca pada
/// latar terang.
const Color agentWarningText = Color(0xFF8A4B08);

AgentChip runStatusChip(AgentRun run) => switch (run.status) {
  AgentRunStatus.needsInput => const AgentChip(
    'Perlu jawaban',
    color: agentWarningText,
  ),
  AgentRunStatus.awaitingApproval => AgentChip(
    '${run.actions.where((a) => a.isPending).length} menunggu persetujuan',
    color: agentWarningText,
  ),
  AgentRunStatus.completed => const AgentChip(
    'Selesai',
    color: AppColors.primary,
  ),
};

AgentChip actionStatusChip(AgentAction action) => switch (action.status) {
  AgentActionStatus.pending => const AgentChip(
    'Menunggu persetujuan',
    color: agentWarningText,
  ),
  AgentActionStatus.executed => AgentChip(
    action.type == AgentActionType.draftSupplierOrder
        ? 'Draf dibuka'
        : 'Dijalankan',
    color: AppColors.primary,
  ),
  AgentActionStatus.rejected => const AgentChip(
    'Ditolak',
    color: AppColors.textSecondary,
  ),
  AgentActionStatus.failed => const AgentChip(
    'Dibatalkan: stok berubah',
    color: AppColors.danger,
  ),
};

void showAgentSnack(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

Future<bool> confirmAgentDelete(
  BuildContext context, {
  required String title,
  required String message,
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
            style: TextButton.styleFrom(foregroundColor: AppColors.danger),
            child: const Text('Hapus'),
          ),
        ],
      ),
    ) ??
    false;
