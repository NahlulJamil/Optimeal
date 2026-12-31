import 'package:cloud_firestore/cloud_firestore.dart';

import '../../agent/data/agent_store.dart'
    show fromFirestoreMap, toFirestoreMap;
import '../domain/warung_menu.dart';

/// Penyimpanan menu warung (Contracts §3.10).
abstract class MenuStore {
  Future<List<WarungMenu>> fetchAll({bool fromCache = false});
  Future<void> put(WarungMenu menu);
  Future<void> delete(String menuId);
}

/// Mode mock dan tes.
class MemoryMenuStore implements MenuStore {
  MemoryMenuStore([Iterable<WarungMenu> menus = const []])
    : _menus = {for (final m in menus) m.menuId: m};

  final Map<String, WarungMenu> _menus;

  @override
  Future<List<WarungMenu>> fetchAll({bool fromCache = false}) async =>
      _menus.values.toList();

  @override
  Future<void> put(WarungMenu menu) async => _menus[menu.menuId] = menu;

  @override
  Future<void> delete(String menuId) async => _menus.remove(menuId);
}

class FirestoreMenuStore implements MenuStore {
  FirestoreMenuStore({required String userId, FirebaseFirestore? firestore})
    : _menus = (firestore ?? FirebaseFirestore.instance)
          .collection('users')
          .doc(userId)
          .collection('menus');

  /// Firestore tidak menjawab selama koneksi terputus, jadi waktunya dibatasi.
  static const _writeTimeout = Duration(seconds: 10);

  final CollectionReference<Map<String, dynamic>> _menus;

  @override
  Future<List<WarungMenu>> fetchAll({bool fromCache = false}) async {
    final snapshot = await _menus.get(
      GetOptions(source: fromCache ? Source.cache : Source.serverAndCache),
    );
    return [
      for (final doc in snapshot.docs)
        ?WarungMenu.tryParse(doc.id, fromFirestoreMap(doc.data())),
    ];
  }

  @override
  Future<void> put(WarungMenu menu) => _menus
      .doc(menu.menuId)
      .set(toFirestoreMap(menu.toMap()))
      .timeout(_writeTimeout);

  @override
  Future<void> delete(String menuId) =>
      _menus.doc(menuId).delete().timeout(_writeTimeout);
}
