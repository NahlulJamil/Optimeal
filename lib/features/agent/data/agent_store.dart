import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/models/food_item.dart';
import '../../pantry/data/firestore_pantry_repository.dart';
import '../../pantry/data/pantry_repository.dart';
import '../domain/agent_policy.dart';
import '../domain/agent_records.dart';
import '../domain/agent_run.dart';

/// Riwayat agen, daftar belanja, dan pemasok (Contracts §3.7–3.9).
///
/// [change], [saveList], dan [deduct] membaca ulang `AgentRun` yang tersimpan
/// lalu menulis dalam satu transaksi, jadi persetujuan dari dua layar atau dua
/// perangkat tidak pernah menjalankan aksi yang sama dua kali.
abstract class AgentStore {
  /// Terbaru lebih dulu.
  Future<List<AgentRun>> fetchRuns({bool fromCache = false});
  Future<void> putRun(AgentRun run);

  /// Menerapkan [update] pada versi tersimpan tanpa efek lain.
  Future<AgentRun> change(
    String runId,
    AgentRun Function(AgentRun stored) update,
  );

  /// Menjalankan `save_shopping_list`.
  Future<(AgentRun, ShoppingList)> saveList(
    String runId,
    String actionId, {
    required DateTime now,
  });

  /// Menjalankan `deduct_stock` terhadap stok terbaru.
  Future<DeductionResult> deduct(
    String runId,
    String actionId, {
    required DateTime now,
  });

  Future<List<ShoppingList>> fetchLists({bool fromCache = false});
  Future<void> putList(ShoppingList list);
  Future<void> deleteList(String listId);

  Future<List<Supplier>> fetchSuppliers({bool fromCache = false});
  Future<void> putSupplier(Supplier supplier);
  Future<void> deleteSupplier(String supplierId);
}

/// Riwayat yang diminta tidak ada di server.
class AgentRunMissing implements Exception {
  const AgentRunMissing();
}

(AgentRun, ShoppingList) _executeSaveList(
  AgentRun run,
  String actionId,
  DateTime now,
) {
  final decided = decideAction(
    run,
    actionId,
    AgentActionStatus.executed,
    now: now,
  );
  final payload = run.action(actionId)!.payload as ShoppingListPayload;
  return (
    decided,
    ShoppingList(
      listId: '${run.runId}_$actionId',
      userId: run.userId,
      runId: run.runId,
      title: payload.title,
      items: payload.items,
      createdAt: now,
      updatedAt: now,
    ),
  );
}

/// Mode mock dan tes. Perubahan stok diteruskan ke [pantry] yang sama dengan
/// layar Pantry.
class MemoryAgentStore implements AgentStore {
  MemoryAgentStore({required this.pantry});

  final PantryRepository pantry;
  final Map<String, AgentRun> _runs = {};
  final Map<String, ShoppingList> _lists = {};
  final Map<String, Supplier> _suppliers = {};

  AgentRun _run(String runId) =>
      _runs[runId] ?? (throw const AgentRunMissing());

  @override
  Future<List<AgentRun>> fetchRuns({bool fromCache = false}) async =>
      _runs.values.toList()..sort((a, b) => b.createdAt.compareTo(a.createdAt));

  @override
  Future<void> putRun(AgentRun run) async => _runs[run.runId] = run;

  @override
  Future<AgentRun> change(
    String runId,
    AgentRun Function(AgentRun stored) update,
  ) async => _runs[runId] = update(_run(runId));

  @override
  Future<(AgentRun, ShoppingList)> saveList(
    String runId,
    String actionId, {
    required DateTime now,
  }) async {
    final result = _executeSaveList(_run(runId), actionId, now);
    _runs[runId] = result.$1;
    _lists[result.$2.listId] = result.$2;
    return result;
  }

  @override
  Future<DeductionResult> deduct(
    String runId,
    String actionId, {
    required DateTime now,
  }) async {
    final stock = {
      for (final i in (await pantry.fetchAll()).items) i.foodId: i,
    };
    final result = applyDeduction(_run(runId), actionId, stock, now: now);
    // Dicatat sebelum `await` berikutnya supaya ketukan ganda tertahan.
    _runs[runId] = result.run;
    for (final item in result.updated) {
      await pantry.update(item);
    }
    for (final id in result.removedIds) {
      await pantry.delete(id);
    }
    return result;
  }

  @override
  Future<List<ShoppingList>> fetchLists({bool fromCache = false}) async =>
      _lists.values.toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

  @override
  Future<void> putList(ShoppingList list) async => _lists[list.listId] = list;

  @override
  Future<void> deleteList(String listId) async => _lists.remove(listId);

  @override
  Future<List<Supplier>> fetchSuppliers({bool fromCache = false}) async =>
      _suppliers.values.toList();

  @override
  Future<void> putSupplier(Supplier supplier) async =>
      _suppliers[supplier.supplierId] = supplier;

  @override
  Future<void> deleteSupplier(String supplierId) async =>
      _suppliers.remove(supplierId);
}

class FirestoreAgentStore implements AgentStore {
  FirestoreAgentStore({required this.userId, FirebaseFirestore? firestore})
    : _db = firestore ?? FirebaseFirestore.instance;

  static const _historyLimit = 50;

  final String userId;
  final FirebaseFirestore _db;

  CollectionReference<Map<String, dynamic>> _collection(String name) =>
      _db.collection('users').doc(userId).collection(name);

  late final _runs = _collection('agentRuns');
  late final _lists = _collection('shoppingLists');
  late final _suppliers = _collection('suppliers');
  late final _pantry = _collection('pantry');

  /// Dokumen yang rusak dilewati supaya sisanya tetap terbaca.
  Future<List<T>> _fetch<T extends Object>(
    Query<Map<String, dynamic>> query,
    bool fromCache,
    T? Function(String id, Map<String, Object?> data) parse,
  ) async {
    final snapshot = await query.get(
      GetOptions(source: fromCache ? Source.cache : Source.serverAndCache),
    );
    return [
      for (final doc in snapshot.docs)
        ?parse(doc.id, fromFirestoreMap(doc.data())),
    ];
  }

  Future<AgentRun> _readRun(Transaction tx, String runId) async {
    final doc = await tx.get(_runs.doc(runId));
    final data = doc.data();
    final run = data == null
        ? null
        : AgentRun.tryParse(runId, fromFirestoreMap(data));
    return run ?? (throw const AgentRunMissing());
  }

  @override
  Future<List<AgentRun>> fetchRuns({bool fromCache = false}) => _fetch(
    _runs.orderBy('createdAt', descending: true).limit(_historyLimit),
    fromCache,
    AgentRun.tryParse,
  );

  @override
  Future<void> putRun(AgentRun run) =>
      _runs.doc(run.runId).set(toFirestoreMap(run.toMap()));

  @override
  Future<AgentRun> change(
    String runId,
    AgentRun Function(AgentRun stored) update,
  ) => _db.runTransaction((tx) async {
    final next = update(await _readRun(tx, runId));
    tx.set(_runs.doc(runId), toFirestoreMap(next.toMap()));
    return next;
  });

  @override
  Future<(AgentRun, ShoppingList)> saveList(
    String runId,
    String actionId, {
    required DateTime now,
  }) => _db.runTransaction((tx) async {
    final (run, list) = _executeSaveList(
      await _readRun(tx, runId),
      actionId,
      now,
    );
    tx
      ..set(_lists.doc(list.listId), toFirestoreMap(list.toMap()))
      ..set(_runs.doc(runId), toFirestoreMap(run.toMap()));
    return (run, list);
  });

  @override
  Future<DeductionResult> deduct(
    String runId,
    String actionId, {
    required DateTime now,
  }) => _db.runTransaction((tx) async {
    final run = await _readRun(tx, runId);
    final payload = run.action(actionId)?.payload;
    final stock = <String, FoodItem>{};
    if (payload is DeductStockPayload) {
      for (final id in {for (final i in payload.items) i.foodId}) {
        final doc = await tx.get(_pantry.doc(id));
        final data = doc.data();
        final food = data == null ? null : foodItemFromFirestore(id, data);
        if (food != null) stock[id] = food;
      }
    }
    final result = applyDeduction(run, actionId, stock, now: now);
    for (final item in result.updated) {
      tx.update(_pantry.doc(item.foodId), {
        'quantity': item.quantity,
        'updatedAt': Timestamp.fromDate(item.updatedAt),
      });
    }
    for (final id in result.removedIds) {
      tx.delete(_pantry.doc(id));
    }
    tx.set(_runs.doc(runId), toFirestoreMap(result.run.toMap()));
    return result;
  });

  @override
  Future<List<ShoppingList>> fetchLists({bool fromCache = false}) => _fetch(
    _lists.orderBy('createdAt', descending: true).limit(_historyLimit),
    fromCache,
    ShoppingList.tryParse,
  );

  @override
  Future<void> putList(ShoppingList list) =>
      _lists.doc(list.listId).set(toFirestoreMap(list.toMap()));

  @override
  Future<void> deleteList(String listId) => _lists.doc(listId).delete();

  @override
  Future<List<Supplier>> fetchSuppliers({bool fromCache = false}) =>
      _fetch(_suppliers, fromCache, Supplier.tryParse);

  @override
  Future<void> putSupplier(Supplier supplier) =>
      _suppliers.doc(supplier.supplierId).set(toFirestoreMap(supplier.toMap()));

  @override
  Future<void> deleteSupplier(String supplierId) =>
      _suppliers.doc(supplierId).delete();
}

/// `DateTime` → `Timestamp` di semua tingkat (Contracts §1).
Map<String, Object?> toFirestoreMap(Map<String, Object?> data) => {
  for (final MapEntry(:key, :value) in data.entries) key: _encode(value),
};

Object? _encode(Object? value) => switch (value) {
  DateTime() => Timestamp.fromDate(value),
  Map() => toFirestoreMap(value.cast<String, Object?>()),
  List() => [for (final e in value) _encode(e)],
  _ => value,
};

/// `Timestamp` → `DateTime` lokal di semua tingkat.
Map<String, Object?> fromFirestoreMap(Map<String, Object?> data) => {
  for (final MapEntry(:key, :value) in data.entries) key: _decode(value),
};

Object? _decode(Object? value) => switch (value) {
  Timestamp() => value.toDate(),
  Map() => fromFirestoreMap(value.cast<String, Object?>()),
  List() => [for (final e in value) _decode(e)],
  _ => value,
};

/// Waktu pemakaian agen di perangkat untuk batas 5/jam dan 15/hari.
class AgentUsageStore {
  AgentUsageStore(this._prefs, {required this.userId});

  final SharedPreferences _prefs;
  final String userId;

  String get _key => 'agent.runTimes.$userId';

  List<DateTime> read() => [
    for (final s in _prefs.getStringList(_key) ?? const <String>[])
      ?DateTime.tryParse(s),
  ];

  Future<void> write(Iterable<DateTime> times) => _prefs.setStringList(_key, [
    for (final t in times) t.toUtc().toIso8601String(),
  ]);

  /// Dipanggil saat logout.
  Future<void> clear() => _prefs.remove(_key);
}
