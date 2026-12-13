import 'dart:async';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/config/app_config.dart';
import '../../../core/connectivity/offline_error.dart';
import '../../../core/connectivity/online_status.dart';
import '../../pantry/application/pantry_providers.dart';
import '../../pantry/domain/shelf_life.dart';
import '../../profile/data/external_url_launcher.dart';
import '../../recipes/application/recipe_providers.dart'
    show recipeUserIdProvider, sharedPreferencesProvider;
import '../../recipes/domain/recipe_policy.dart'
    show checkGenerateQuota, pruneRequestTimes;
import '../../scanner/application/scanner_providers.dart'
    show idTokenSourceProvider;
import '../../scanner/data/ai_client.dart';
import '../data/agent_client.dart';
import '../data/agent_store.dart';
import '../domain/agent_policy.dart';
import '../domain/agent_records.dart';
import '../domain/agent_run.dart';

enum AgentFailure { offline, signedOut, quotaReached, whatsappUnavailable }

class AgentException implements Exception {
  const AgentException(this.failure, {this.retryAfter});

  final AgentFailure failure;

  /// Untuk [AgentFailure.quotaReached]: kapan agen bisa dipakai lagi.
  final DateTime? retryAfter;

  @override
  String toString() => 'AgentException($failure)';
}

final agentClockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

final agentClientProvider = Provider<AgentClient>((ref) {
  if (AppConfig.useMock) return MockAgentClient();
  return HttpAgentClient(
    baseUrl: AppConfig.aiProxyUrl,
    idToken: ref.watch(idTokenSourceProvider),
  );
});

/// `null` saat belum login.
final agentStoreProvider = Provider<AgentStore?>((ref) {
  if (AppConfig.useMock) {
    return MemoryAgentStore(pantry: ref.watch(pantryRepositoryProvider));
  }
  final uid = ref.watch(recipeUserIdProvider);
  return uid == null ? null : FirestoreAgentStore(userId: uid);
});

/// Riwayat agen, terbaru lebih dulu, beserta seluruh keputusannya.
///
/// Agen hanya mengusulkan. Data baru berubah lewat [approve] dan
/// [approveOrder], satu aksi per panggilan (PRD §3.9).
class AgentController extends AsyncNotifier<List<AgentRun>> {
  /// Rencana yang belum sempat tersimpan. Panggilan agen sudah terpakai, jadi
  /// hasilnya tetap ditampilkan dan disimpan ulang sebelum aksinya dijalankan.
  final Map<String, AgentRun> _unsaved = {};

  /// Pertanyaan yang belum dijawab, hanya selama aplikasi terbuka.
  final Map<String, AgentQuestion> _questions = {};
  AgentStore? _builtWith;

  DateTime _now() => ref.read(agentClockProvider)();

  AgentQuestion? questionFor(String runId) => _questions[runId];

  @override
  Future<List<AgentRun>> build() async {
    final store = ref.watch(agentStoreProvider);
    final online = ref.watch(onlineStatusProvider);
    if (!identical(store, _builtWith)) {
      _unsaved.clear();
      _questions.clear();
      _builtWith = store;
    }
    if (store == null) return const [];
    final stored = await store.fetchRuns(fromCache: !online);
    final ids = {for (final r in stored) r.runId};
    return [
      for (final r in _unsaved.values)
        if (!ids.contains(r.runId)) r,
      ...stored,
    ];
  }

  /// Menjalankan agen untuk tujuan baru. Dihitung ke kuota sebelum dikirim
  /// karena panggilan yang gagal pun memakai kuota Gemini.
  Future<AgentRun> start(AgentGoal goal) async {
    final (store, userId) = _requireOnline();
    final pantry = await ref.read(pantryControllerProvider.future);
    if (pantry.isEmpty) throw const AiException(AiErrorCode.emptyIngredients);

    final now = _now();
    final usage = AgentUsageStore(
      await ref.read(sharedPreferencesProvider.future),
      userId: userId,
    );
    final times = pruneRequestTimes(usage.read(), now: now);
    final quota = checkGenerateQuota(
      times,
      now: now,
      perHour: AgentLimits.perHour,
      perDay: AgentLimits.perDay,
    );
    if (!quota.allowed) {
      throw AgentException(
        AgentFailure.quotaReached,
        retryAfter: quota.retryAfter,
      );
    }
    await usage.write([...times, now]);

    return _ask(
      store,
      AgentRun(
        runId: 'run_${now.microsecondsSinceEpoch.toRadixString(36)}',
        userId: userId,
        goal: goal,
        status: AgentRunStatus.needsInput,
        createdAt: now,
        updatedAt: now,
      ),
      goal,
    );
  }

  /// Melanjutkan dengan jawaban bebas. Tidak dihitung ke kuota (§6.7).
  Future<AgentRun> answerText(AgentRun run, String answer) {
    final (store, _) = _requireOnline();
    final question = _questions[run.runId]!;
    return _ask(store, run, run.goal.answered(question.text, answer.trim()));
  }

  /// Menyimpan jumlah stok yang diketik pengguna ke Pantry, lalu melanjutkan.
  Future<AgentRun> answerStock(AgentRun run, num quantity, String unit) async {
    final (store, _) = _requireOnline();
    final foodId = _questions[run.runId]!.stockFoodId;
    final pantry = await ref.read(pantryControllerProvider.future);
    final food = pantry.where((i) => i.foodId == foodId).firstOrNull;
    if (food != null) {
      await ref
          .read(pantryControllerProvider.notifier)
          .edit(food.copyWith(quantity: () => quantity, unit: () => unit));
    }
    return _ask(store, run, run.goal);
  }

  Future<AgentRun> _ask(AgentStore store, AgentRun run, AgentGoal goal) async {
    final reply = await ref.read(agentClientProvider).run(goal, now: _now());
    final next = run.copyWith(goal: goal).withReply(reply, now: _now());
    if (reply.question case final question?) {
      _questions[run.runId] = question;
    } else {
      _questions.remove(run.runId);
    }
    _unsaved[run.runId] = next;
    _show(next);
    try {
      await _save(store, next);
    } on Object catch (error) {
      debugPrint('Rencana agen belum tersimpan: $error');
    }
    return next;
  }

  /// Firestore tidak menjawab selama koneksi terputus, jadi waktunya dibatasi.
  Future<void> _save(AgentStore store, AgentRun run) async {
    await store.putRun(run).timeout(const Duration(seconds: 10));
    if (identical(_unsaved[run.runId], run)) _unsaved.remove(run.runId);
  }

  /// Menjalankan `deduct_stock` atau `save_shopping_list`.
  Future<AgentRun> approve(AgentRun run, AgentAction action) =>
      _decide(run, (store) async {
        switch (action.type) {
          case AgentActionType.deductStock:
            final result = await store.deduct(
              run.runId,
              action.actionId,
              now: _now(),
            );
            // Pantry yang dimuat ulang juga menjadwalkan ulang notifikasi.
            await ref
                .read(pantryControllerProvider.notifier)
                .applyExternalWrite(
                  updated: result.updated,
                  removedIds: result.removedIds,
                );
            return result.run;
          case AgentActionType.saveShoppingList:
            final (next, _) = await store.saveList(
              run.runId,
              action.actionId,
              now: _now(),
            );
            ref.invalidate(shoppingListsProvider);
            return next;
          case AgentActionType.draftSupplierOrder:
            throw ArgumentError('Pakai approveOrder');
        }
      });

  /// Membuka WhatsApp dengan pesan terisi. Pengguna yang menekan kirim, jadi
  /// status `executed` berarti "draf dibuka" (PRD §3.9 butir 8).
  Future<AgentRun> approveOrder(
    AgentRun run,
    AgentAction action,
    Supplier supplier,
  ) => _decide(run, (store) async {
    // Dicek dulu supaya draf tidak terbuka untuk aksi yang sudah diputuskan.
    await store.change(
      run.runId,
      (stored) =>
          updatePendingAction(stored, action.actionId, (a) => a, now: _now()),
    );
    final opened = await ref.read(externalUrlLauncherProvider)(
      whatsappUrl(supplier, action.payload as SupplierOrderPayload),
    );
    if (!opened) {
      throw const AgentException(AgentFailure.whatsappUnavailable);
    }
    return store.change(
      run.runId,
      (stored) => decideAction(
        stored,
        action.actionId,
        AgentActionStatus.executed,
        now: _now(),
      ),
    );
  });

  Future<AgentRun> reject(AgentRun run, AgentAction action) => _decide(
    run,
    (store) => store.change(
      run.runId,
      (stored) => decideAction(
        stored,
        action.actionId,
        AgentActionStatus.rejected,
        now: _now(),
      ),
    ),
  );

  /// Menyimpan hasil edit. Aksinya tetap menunggu persetujuan.
  Future<AgentRun> edit(
    AgentRun run,
    AgentAction action,
    AgentPayload payload,
  ) => _decide(
    run,
    (store) => store.change(
      run.runId,
      (stored) => editAction(stored, action.actionId, payload, now: _now()),
    ),
  );

  Future<AgentRun> _decide(
    AgentRun run,
    Future<AgentRun> Function(AgentStore store) decide,
  ) async {
    final (store, _) = _requireOnline();
    if (_unsaved[run.runId] case final unsaved?) await _save(store, unsaved);
    try {
      final next = await decide(store);
      _show(next);
      return next;
    } on ActionAlreadyDecided {
      // Tampilkan keputusan yang sebenarnya tersimpan.
      ref.invalidateSelf();
      rethrow;
    }
  }

  (AgentStore, String) _requireOnline() {
    if (!ref.read(onlineStatusProvider)) {
      throw const AgentException(AgentFailure.offline);
    }
    final store = ref.read(agentStoreProvider);
    final userId = ref.read(recipeUserIdProvider);
    if (store == null || userId == null) {
      throw const AgentException(AgentFailure.signedOut);
    }
    return (store, userId);
  }

  void _show(AgentRun run) {
    final runs = state.value ?? const <AgentRun>[];
    final known = runs.any((r) => r.runId == run.runId);
    state = AsyncData([
      if (!known) run,
      for (final r in runs) r.runId == run.runId ? run : r,
    ]);
  }
}

final agentControllerProvider =
    AsyncNotifierProvider<AgentController, List<AgentRun>>(AgentController.new);

final agentRunProvider = Provider.family<AgentRun?, String>(
  (ref, runId) => ref
      .watch(agentControllerProvider)
      .value
      ?.where((r) => r.runId == runId)
      .firstOrNull,
);

/// Dampak terukur (PRD §3.9). [unpriced] adalah bahan di Pantry yang belum
/// punya harga, sehingga tidak ikut terhitung bila dipakai.
typedef AgentImpact = ({num rescuedValue, int unpriced});

final agentImpactProvider = Provider<AgentImpact>((ref) {
  final runs = ref.watch(agentControllerProvider).value ?? const [];
  final pantry = ref.watch(pantryControllerProvider).value ?? const [];
  return (
    rescuedValue: runs.fold<num>(0, (sum, r) => sum + r.rescuedValue),
    unpriced: pantry.where((i) => i.unitPrice == null).length,
  );
});

class ShoppingListsController extends AsyncNotifier<List<ShoppingList>> {
  @override
  Future<List<ShoppingList>> build() async {
    final store = ref.watch(agentStoreProvider);
    final online = ref.watch(onlineStatusProvider);
    return await store?.fetchLists(fromCache: !online) ?? const [];
  }

  Future<void> setBought(ShoppingList list, int index, bool bought) async {
    final next = list.withItem(
      index,
      list.items[index].copyWith(isBought: bought),
      now: ref.read(agentClockProvider)(),
    );
    void show(ShoppingList shown) => state = AsyncData([
      for (final l in state.value ?? const <ShoppingList>[])
        l.listId == list.listId ? shown : l,
    ]);
    show(next);
    try {
      await ref.read(agentStoreProvider)?.putList(next);
    } on Object {
      show(list);
      rethrow;
    }
  }

  Future<void> remove(String listId) async {
    await ref.read(agentStoreProvider)?.deleteList(listId);
    state = AsyncData([
      for (final l in state.value ?? const <ShoppingList>[])
        if (l.listId != listId) l,
    ]);
  }
}

final shoppingListsProvider =
    AsyncNotifierProvider<ShoppingListsController, List<ShoppingList>>(
      ShoppingListsController.new,
    );

class SuppliersController extends AsyncNotifier<List<Supplier>> {
  static List<Supplier> _sorted(Iterable<Supplier> s) =>
      [...s]
        ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

  @override
  Future<List<Supplier>> build() async {
    final store = ref.watch(agentStoreProvider);
    final online = ref.watch(onlineStatusProvider);
    return _sorted(await store?.fetchSuppliers(fromCache: !online) ?? const []);
  }

  /// Menambah pemasok, atau mengubah [existing]. [whatsappNumber] sudah dalam
  /// format internasional.
  Future<Supplier> save({
    Supplier? existing,
    required String name,
    required String whatsappNumber,
  }) async {
    final store = ref.read(agentStoreProvider);
    final userId = ref.read(recipeUserIdProvider);
    if (store == null || userId == null) {
      throw const AgentException(AgentFailure.signedOut);
    }
    final now = ref.read(agentClockProvider)();
    final supplier = Supplier(
      supplierId:
          existing?.supplierId ??
          'sup_${now.microsecondsSinceEpoch.toRadixString(36)}',
      userId: userId,
      name: name.trim(),
      whatsappNumber: whatsappNumber,
      createdAt: existing?.createdAt ?? now,
      updatedAt: now,
    );
    await store.putSupplier(supplier);
    state = AsyncData(
      _sorted([
        for (final s in state.value ?? const <Supplier>[])
          if (s.supplierId != supplier.supplierId) s,
        supplier,
      ]),
    );
    return supplier;
  }

  Future<void> remove(String supplierId) async {
    await ref.read(agentStoreProvider)?.deleteSupplier(supplierId);
    state = AsyncData([
      for (final s in state.value ?? const <Supplier>[])
        if (s.supplierId != supplierId) s,
    ]);
  }
}

final suppliersProvider =
    AsyncNotifierProvider<SuppliersController, List<Supplier>>(
      SuppliersController.new,
    );

/// Pesan untuk pengguna; tidak pernah menampilkan detail internal.
String agentErrorMessage(Object error, {DateTime? now}) {
  if (error is AgentException) {
    return switch (error.failure) {
      AgentFailure.offline =>
        'Kamu sedang offline. Agen Dapur membutuhkan koneksi internet.',
      AgentFailure.signedOut => 'Silakan masuk kembali.',
      AgentFailure.quotaReached => _quotaMessage(
        error.retryAfter,
        now ?? DateTime.now(),
      ),
      AgentFailure.whatsappUnavailable =>
        'WhatsApp tidak bisa dibuka. Aksi ini masih menunggu persetujuanmu.',
    };
  }
  if (error is ActionAlreadyDecided) {
    return 'Aksi ini sudah diputuskan sebelumnya.';
  }
  if (error is AiException) {
    return switch (error.code) {
      AiErrorCode.emptyIngredients =>
        'Pantry masih kosong. Tambahkan bahan dulu.',
      AiErrorCode.rateLimited =>
        'Layanan AI sedang sibuk. Coba lagi beberapa saat lagi.',
      AiErrorCode.timeout =>
        'Agen terlalu lama menjawab. Tidak ada data yang berubah, coba lagi.',
      AiErrorCode.unauthorized => 'Sesi kamu berakhir. Silakan masuk kembali.',
      AiErrorCode.network =>
        'Server tidak terjangkau. Periksa koneksi lalu coba lagi.',
      _ => 'Agen belum berhasil menyusun rencana. Coba lagi.',
    };
  }
  if (error is TimeoutException || isOfflineError(error)) {
    return 'Koneksi terputus. Tidak ada data yang berubah, coba lagi.';
  }
  return 'Terjadi kesalahan. Coba lagi.';
}

String _quotaMessage(DateTime? retryAfter, DateTime now) {
  const reached = 'Batas pemakaian Agen Dapur tercapai.';
  if (retryAfter == null) return '$reached Coba lagi nanti.';
  final t = retryAfter.toLocal();
  final clock =
      '${'${t.hour}'.padLeft(2, '0')}.${'${t.minute}'.padLeft(2, '0')}';
  final day = calendarDaysBetween(now, t) == 0 ? '' : ' besok';
  return '$reached Coba lagi$day pukul $clock.';
}
