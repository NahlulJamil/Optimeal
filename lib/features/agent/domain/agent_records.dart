import 'agent_run.dart';

/// `users/{uid}/shoppingLists/{listId}` (Contracts §3.8).
class ShoppingList {
  const ShoppingList({
    required this.listId,
    required this.userId,
    required this.runId,
    required this.title,
    required this.items,
    required this.createdAt,
    required this.updatedAt,
  });

  final String listId;
  final String userId;
  final String runId;
  final String title;
  final List<ShoppingItem> items;
  final DateTime createdAt;
  final DateTime updatedAt;

  int get total => shoppingTotal(items);
  int get boughtCount => items.where((i) => i.isBought).length;

  ShoppingList withItem(
    int index,
    ShoppingItem item, {
    required DateTime now,
  }) => ShoppingList(
    listId: listId,
    userId: userId,
    runId: runId,
    title: title,
    items: [for (final (i, old) in items.indexed) i == index ? item : old],
    createdAt: createdAt,
    updatedAt: now,
  );

  static ShoppingList? tryParse(String id, Map<String, Object?> data) {
    final raw = data['items'];
    final created = data['createdAt'];
    final updated = data['updatedAt'];
    if (raw is! List || created is! DateTime) return null;
    return ShoppingList(
      listId: id,
      userId: '${data['userId'] ?? ''}',
      runId: '${data['runId'] ?? ''}',
      title: '${data['title'] ?? 'Daftar belanja'}',
      items: [for (final e in raw) ?ShoppingItem.tryParse(e)],
      createdAt: created,
      updatedAt: updated is DateTime ? updated : created,
    );
  }

  Map<String, Object?> toMap() => {
    'listId': listId,
    'userId': userId,
    'runId': runId,
    'title': title,
    'items': [
      for (final i in items) {...i.toMap(), 'isBought': i.isBought},
    ],
    'total': total,
    'createdAt': createdAt,
    'updatedAt': updatedAt,
  };
}

/// `users/{uid}/suppliers/{supplierId}` (Contracts §3.9). Nomornya tidak
/// pernah dikirim ke Worker.
class Supplier {
  const Supplier({
    required this.supplierId,
    required this.userId,
    required this.name,
    required this.whatsappNumber,
    required this.createdAt,
    required this.updatedAt,
  });

  final String supplierId;
  final String userId;
  final String name;

  /// Format internasional, angka saja (`628…`).
  final String whatsappNumber;
  final DateTime createdAt;
  final DateTime updatedAt;

  static Supplier? tryParse(String id, Map<String, Object?> data) {
    final name = data['name'];
    final number = data['whatsappNumber'];
    final created = data['createdAt'];
    final updated = data['updatedAt'];
    if (name is! String || number is! String || created is! DateTime) {
      return null;
    }
    return Supplier(
      supplierId: id,
      userId: '${data['userId'] ?? ''}',
      name: name,
      whatsappNumber: number,
      createdAt: created,
      updatedAt: updated is DateTime ? updated : created,
    );
  }

  Map<String, Object?> toMap() => {
    'supplierId': supplierId,
    'userId': userId,
    'name': name,
    'whatsappNumber': whatsappNumber,
    'createdAt': createdAt,
    'updatedAt': updatedAt,
  };
}
