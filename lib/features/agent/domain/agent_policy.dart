import '../../../core/format/formatters.dart';
import '../../../core/models/food_item.dart';
import '../../pantry/domain/shelf_life.dart';
import 'agent_records.dart';
import 'agent_run.dart';

/// Batas pemakaian per pengguna (Contracts §6.7).
abstract final class AgentLimits {
  static const int perHour = 5;
  static const int perDay = 15;

  /// Bahan dengan sisa hari sampai sekian dihitung terselamatkan (§6.9).
  static const int rescuedWithinDays = 3;
}

/// Aksi ini sudah diputuskan, mis. dari perangkat lain (PRD §3.9 butir 9).
class ActionAlreadyDecided implements Exception {
  const ActionAlreadyDecided();
}

/// Mengubah satu aksi yang masih `pending`. Semua keputusan lewat sini supaya
/// satu aksi tidak bisa dijalankan dua kali.
AgentRun updatePendingAction(
  AgentRun run,
  String actionId,
  AgentAction Function(AgentAction action) change, {
  required DateTime now,
}) {
  if (run.action(actionId)?.isPending != true) {
    throw const ActionAlreadyDecided();
  }
  final actions = [
    for (final a in run.actions) a.actionId == actionId ? change(a) : a,
  ];
  return run.copyWith(
    actions: actions,
    status: actions.any((a) => a.isPending)
        ? AgentRunStatus.awaitingApproval
        : AgentRunStatus.completed,
    updatedAt: now,
  );
}

AgentRun decideAction(
  AgentRun run,
  String actionId,
  AgentActionStatus status, {
  required DateTime now,
}) => updatePendingAction(
  run,
  actionId,
  (a) => a.copyWith(status: status, decidedAt: now),
  now: now,
);

AgentRun editAction(
  AgentRun run,
  String actionId,
  AgentPayload payload, {
  required DateTime now,
}) => updatePendingAction(run, actionId, (a) {
  if (payload.type != a.type) throw ArgumentError('Jenis aksi berbeda');
  return a.copyWith(payload: payload, wasEdited: true);
}, now: now);

/// Hasil menjalankan `deduct_stock` terhadap stok terbaru.
class DeductionResult {
  const DeductionResult(
    this.run, {
    this.updated = const [],
    this.removedIds = const {},
  });

  /// Aksinya sudah `executed`, atau `failed` bila stok tidak cukup.
  final AgentRun run;

  /// Bahan dengan sisa stok baru.
  final List<FoodItem> updated;

  /// Bahan yang habis dan harus dihapus.
  final Set<String> removedIds;
}

/// Contracts §6.8–6.9. Murni perhitungan: [stock] adalah isi Pantry yang baru
/// dibaca, dan pemanggil menulis hasilnya dalam satu transaksi.
DeductionResult applyDeduction(
  AgentRun run,
  String actionId,
  Map<String, FoodItem> stock, {
  required DateTime now,
}) {
  final payload = run.action(actionId)?.payload;
  if (payload is! DeductStockPayload) throw const ActionAlreadyDecided();

  final remaining = <String, num>{};
  final items = <DeductItem>[];
  num rescued = 0;
  for (final item in payload.items) {
    final food = stock[item.foodId];
    final before = remaining[item.foodId] ?? food?.quantity;
    if (food == null || before == null || !canDeduct(item, food, before)) {
      return DeductionResult(
        decideAction(run, actionId, AgentActionStatus.failed, now: now),
      );
    }
    final after = round3(before - item.quantity);
    remaining[item.foodId] = after;
    items.add(item.copyWith(stockBefore: before, stockAfter: after));
    if (daysLeft(food, now: now) <= AgentLimits.rescuedWithinDays) {
      rescued += item.quantity * (food.unitPrice ?? 0);
    }
  }

  final decided = updatePendingAction(
    run,
    actionId,
    (a) => a.copyWith(
      payload: DeductStockPayload(items),
      status: AgentActionStatus.executed,
      decidedAt: now,
    ),
    now: now,
  );
  return DeductionResult(
    decided.copyWith(rescuedValue: rescued.round()),
    updated: [
      for (final MapEntry(:key, :value) in remaining.entries)
        if (value > 0)
          stock[key]!.copyWith(quantity: () => value, updatedAt: now.toUtc()),
    ],
    removedIds: {
      for (final MapEntry(:key, :value) in remaining.entries)
        if (value <= 0) key,
    },
  );
}

/// Satuan masih sama dan stok [available] mencukupi.
bool canDeduct(DeductItem item, FoodItem food, num available) =>
    food.unit?.trim() == item.unit.trim() &&
    item.quantity > 0 &&
    round3(available - item.quantity) >= 0;

/// Membuang sisa pembulatan biner (0.3 - 0.1), sama seperti Worker.
num round3(num value) {
  final rounded = (value * 1000).round() / 1000;
  return rounded == rounded.roundToDouble() ? rounded.toInt() : rounded;
}

/// `0812-3456-7890`, `+62 812…`, atau `62812…` → `62812…`. `null` bila bukan
/// nomor yang masuk akal.
String? normalizeWhatsappNumber(String input) {
  final compact = input.replaceAll(RegExp(r'[\s().-]'), '');
  if (!RegExp(r'^\+?\d+$').hasMatch(compact)) return null;
  final digits = compact.startsWith('+')
      ? compact.substring(1)
      : compact.startsWith('0')
      ? '62${compact.substring(1)}'
      : compact.startsWith('8')
      ? '62$compact'
      : compact;
  return RegExp(r'^[1-9]\d{9,14}$').hasMatch(digits) ? digits : null;
}

/// Teks pesanan disusun aplikasi, bukan AI (Contracts §3.7).
String supplierMessage(Supplier supplier, SupplierOrderPayload order) => [
  'Halo ${supplier.name}, saya ingin memesan:',
  for (final i in order.items)
    '- ${i.name} ${formatNumber(i.quantity)} ${i.unit}',
  '',
  'Mohon info harga dan ketersediaannya. Terima kasih.',
].join('\n');

String whatsappUrl(Supplier supplier, SupplierOrderPayload order) =>
    'https://wa.me/${supplier.whatsappNumber}'
    '?text=${Uri.encodeComponent(supplierMessage(supplier, order))}';
