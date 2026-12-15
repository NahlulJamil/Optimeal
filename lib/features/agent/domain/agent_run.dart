/// Model Agen Dapur (Contracts §2.5–2.8, §3.7, §4.6).
///
/// `toMap` memakai `DateTime` apa adanya; penyimpanan yang mengubahnya menjadi
/// `Timestamp`. Pembacaan bersifat ketat: data yang rusak menghasilkan `null`
/// supaya rencana yang tidak lengkap tidak pernah bisa disetujui.
library;

enum AgentRunStatus {
  needsInput('needs_input'),
  awaitingApproval('awaiting_approval'),
  completed('completed');

  const AgentRunStatus(this.value);
  final String value;

  static AgentRunStatus? tryParse(Object? value) =>
      values.where((e) => e.value == value).firstOrNull;
}

enum AgentActionType {
  deductStock('deduct_stock'),
  saveShoppingList('save_shopping_list'),
  draftSupplierOrder('draft_supplier_order');

  const AgentActionType(this.value);
  final String value;

  static AgentActionType? tryParse(Object? value) =>
      values.where((e) => e.value == value).firstOrNull;
}

enum AgentActionStatus {
  pending,
  executed,
  rejected,
  failed;

  static AgentActionStatus? tryParse(Object? value) =>
      values.where((e) => e.name == value).firstOrNull;
}

enum PriceSource {
  pantry,
  user,
  estimate;

  static PriceSource? tryParse(Object? value) =>
      values.where((e) => e.name == value).firstOrNull;
}

/// Satu baris jejak langkah agen.
class AgentStep {
  const AgentStep({
    required this.order,
    required this.tool,
    required this.summary,
    required this.ok,
  });

  final int order;
  final String tool;
  final String summary;
  final bool ok;

  AgentStep withOrder(int order) =>
      AgentStep(order: order, tool: tool, summary: summary, ok: ok);

  static AgentStep? tryParse(Object? json) {
    if (json is! Map) return null;
    final order = _whole(json['order']);
    final summary = _text(json['summary']);
    if (order == null || summary == null) return null;
    return AgentStep(
      order: order,
      tool: _text(json['tool']) ?? '',
      summary: summary,
      ok: json['ok'] != false,
    );
  }

  Map<String, Object?> toMap() => {
    'order': order,
    'tool': tool,
    'summary': summary,
    'ok': ok,
  };
}

class AgentMenuIngredient {
  const AgentMenuIngredient({
    required this.name,
    required this.quantity,
    required this.unit,
    this.foodId,
  });

  final String name;

  /// `null` bila bahan tidak ada di Pantry.
  final String? foodId;

  /// Total untuk seluruh porsi.
  final num quantity;
  final String unit;

  static AgentMenuIngredient? tryParse(Object? json) {
    if (json is! Map) return null;
    final name = _text(json['name']);
    final quantity = _positive(json['quantity']);
    final unit = _text(json['unit']);
    if (name == null || quantity == null || unit == null) return null;
    return AgentMenuIngredient(
      name: name,
      foodId: _text(json['foodId']),
      quantity: quantity,
      unit: unit,
    );
  }

  Map<String, Object?> toMap() => {
    'name': name,
    'foodId': foodId,
    'quantity': quantity,
    'unit': unit,
  };
}

class AgentMenu {
  const AgentMenu({
    required this.name,
    required this.portions,
    required this.ingredients,
  });

  final String name;
  final int portions;
  final List<AgentMenuIngredient> ingredients;

  static AgentMenu? tryParse(Object? json) {
    if (json is! Map) return null;
    final name = _text(json['name']);
    final portions = _whole(json['portions']);
    final ingredients = _list(
      json['ingredients'],
      AgentMenuIngredient.tryParse,
    );
    if (name == null || portions == null || portions < 1) return null;
    if (ingredients == null || ingredients.isEmpty) return null;
    return AgentMenu(name: name, portions: portions, ingredients: ingredients);
  }

  Map<String, Object?> toMap() => {
    'name': name,
    'portions': portions,
    'ingredients': [for (final i in ingredients) i.toMap()],
  };
}

/// Butir belanja pada rencana, kartu persetujuan, dan daftar belanja.
class ShoppingItem {
  const ShoppingItem({
    required this.name,
    required this.quantity,
    required this.unit,
    required this.unitPrice,
    required this.priceSource,
    this.isBought = false,
  });

  final String name;
  final num quantity;
  final String unit;
  final num unitPrice;
  final PriceSource priceSource;

  /// Hanya dipakai pada daftar belanja yang sudah disimpan (Contracts §3.8).
  final bool isBought;

  /// Selalu dihitung, tidak pernah dibaca dari luar.
  int get subtotal => (quantity * unitPrice).round();

  ShoppingItem copyWith({
    num? quantity,
    num? unitPrice,
    PriceSource? priceSource,
    bool? isBought,
  }) => ShoppingItem(
    name: name,
    unit: unit,
    quantity: quantity ?? this.quantity,
    unitPrice: unitPrice ?? this.unitPrice,
    priceSource: priceSource ?? this.priceSource,
    isBought: isBought ?? this.isBought,
  );

  static ShoppingItem? tryParse(Object? json) {
    if (json is! Map) return null;
    final name = _text(json['name']);
    final quantity = _positive(json['quantity']);
    final unit = _text(json['unit']);
    final price = json['unitPrice'];
    final source = PriceSource.tryParse(json['priceSource']);
    if (name == null || quantity == null || unit == null || source == null) {
      return null;
    }
    if (price is! num || !price.isFinite || price < 0) return null;
    return ShoppingItem(
      name: name,
      quantity: quantity,
      unit: unit,
      unitPrice: price,
      priceSource: source,
      isBought: json['isBought'] == true,
    );
  }

  Map<String, Object?> toMap() => {
    'name': name,
    'quantity': quantity,
    'unit': unit,
    'unitPrice': unitPrice,
    'subtotal': subtotal,
    'priceSource': priceSource.name,
  };
}

int shoppingTotal(Iterable<ShoppingItem> items) =>
    items.fold(0, (sum, item) => sum + item.subtotal);

class AgentPlan {
  const AgentPlan({
    required this.summary,
    required this.menus,
    required this.shopping,
    required this.overBudgetBy,
  });

  final String summary;
  final List<AgentMenu> menus;
  final List<ShoppingItem> shopping;
  final num overBudgetBy;

  int get total => shoppingTotal(shopping);

  static AgentPlan? tryParse(Object? json) {
    if (json is! Map) return null;
    final menus = _list(json['menus'], AgentMenu.tryParse);
    final shopping = json['shopping'];
    if (menus == null || menus.isEmpty || shopping is! Map) return null;
    final items = _list(shopping['items'], ShoppingItem.tryParse);
    final over = shopping['overBudgetBy'];
    if (items == null) return null;
    return AgentPlan(
      summary: _text(json['summary']) ?? '',
      menus: menus,
      shopping: items,
      overBudgetBy: over is num && over > 0 ? over : 0,
    );
  }

  Map<String, Object?> toMap() => {
    'summary': summary,
    'menus': [for (final m in menus) m.toMap()],
    'shopping': {
      'items': [for (final i in shopping) i.toMap()],
      'total': total,
      'overBudgetBy': overBudgetBy,
    },
  };
}

/// Isi aksi yang diusulkan agen, satu bentuk untuk tiap [AgentActionType].
sealed class AgentPayload {
  const AgentPayload();

  AgentActionType get type;
  Map<String, Object?> toMap();

  static AgentPayload? tryParse(AgentActionType type, Object? json) {
    if (json is! Map) return null;
    switch (type) {
      case AgentActionType.deductStock:
        final items = _list(json['items'], DeductItem.tryParse);
        if (items == null || items.isEmpty) return null;
        return DeductStockPayload(items);
      case AgentActionType.saveShoppingList:
        final items = _list(json['items'], ShoppingItem.tryParse);
        if (items == null || items.isEmpty) return null;
        return ShoppingListPayload(
          title: _text(json['title']) ?? 'Daftar belanja',
          items: items,
        );
      case AgentActionType.draftSupplierOrder:
        final items = _list(json['items'], OrderItem.tryParse);
        if (items == null || items.isEmpty) return null;
        return SupplierOrderPayload(items);
    }
  }
}

class DeductStockPayload extends AgentPayload {
  const DeductStockPayload(this.items);

  final List<DeductItem> items;

  @override
  AgentActionType get type => AgentActionType.deductStock;

  @override
  Map<String, Object?> toMap() => {
    'items': [for (final i in items) i.toMap()],
  };
}

class ShoppingListPayload extends AgentPayload {
  const ShoppingListPayload({required this.title, required this.items});

  final String title;
  final List<ShoppingItem> items;

  @override
  AgentActionType get type => AgentActionType.saveShoppingList;

  @override
  Map<String, Object?> toMap() => {
    'title': title,
    'items': [for (final i in items) i.toMap()],
  };
}

class SupplierOrderPayload extends AgentPayload {
  const SupplierOrderPayload(this.items);

  final List<OrderItem> items;

  @override
  AgentActionType get type => AgentActionType.draftSupplierOrder;

  @override
  Map<String, Object?> toMap() => {
    'items': [for (final i in items) i.toMap()],
  };
}

class DeductItem {
  const DeductItem({
    required this.foodId,
    required this.name,
    required this.quantity,
    required this.unit,
    required this.stockBefore,
    required this.stockAfter,
  });

  final String foodId;
  final String name;
  final num quantity;

  /// Satuan yang tersimpan di Pantry.
  final String unit;
  final num stockBefore;
  final num stockAfter;

  DeductItem copyWith({num? quantity, num? stockBefore, num? stockAfter}) =>
      DeductItem(
        foodId: foodId,
        name: name,
        unit: unit,
        quantity: quantity ?? this.quantity,
        stockBefore: stockBefore ?? this.stockBefore,
        stockAfter: stockAfter ?? this.stockAfter,
      );

  static DeductItem? tryParse(Object? json) {
    if (json is! Map) return null;
    final foodId = _text(json['foodId']);
    final name = _text(json['name']);
    final quantity = _positive(json['quantity']);
    final unit = _text(json['unit']);
    final before = json['stockBefore'];
    final after = json['stockAfter'];
    if (foodId == null || name == null || quantity == null || unit == null) {
      return null;
    }
    // ID dipakai sebagai path dokumen Firestore.
    if (foodId.contains('/') || before is! num || after is! num) return null;
    return DeductItem(
      foodId: foodId,
      name: name,
      quantity: quantity,
      unit: unit,
      stockBefore: before,
      stockAfter: after,
    );
  }

  Map<String, Object?> toMap() => {
    'foodId': foodId,
    'name': name,
    'quantity': quantity,
    'unit': unit,
    'stockBefore': stockBefore,
    'stockAfter': stockAfter,
  };
}

class OrderItem {
  const OrderItem({
    required this.name,
    required this.quantity,
    required this.unit,
  });

  final String name;
  final num quantity;
  final String unit;

  OrderItem copyWith({num? quantity}) =>
      OrderItem(name: name, unit: unit, quantity: quantity ?? this.quantity);

  static OrderItem? tryParse(Object? json) {
    if (json is! Map) return null;
    final name = _text(json['name']);
    final quantity = _positive(json['quantity']);
    final unit = _text(json['unit']);
    if (name == null || quantity == null || unit == null) return null;
    return OrderItem(name: name, quantity: quantity, unit: unit);
  }

  Map<String, Object?> toMap() => {
    'name': name,
    'quantity': quantity,
    'unit': unit,
  };
}

class AgentAction {
  const AgentAction({
    required this.actionId,
    required this.title,
    required this.reason,
    required this.payload,
    this.status = AgentActionStatus.pending,
    this.wasEdited = false,
    this.decidedAt,
  });

  final String actionId;
  final String title;
  final String reason;
  final AgentPayload payload;
  final AgentActionStatus status;
  final bool wasEdited;
  final DateTime? decidedAt;

  AgentActionType get type => payload.type;
  bool get isPending => status == AgentActionStatus.pending;

  AgentAction copyWith({
    AgentPayload? payload,
    AgentActionStatus? status,
    bool? wasEdited,
    DateTime? decidedAt,
  }) => AgentAction(
    actionId: actionId,
    title: title,
    reason: reason,
    payload: payload ?? this.payload,
    status: status ?? this.status,
    wasEdited: wasEdited ?? this.wasEdited,
    decidedAt: decidedAt ?? this.decidedAt,
  );

  static AgentAction? tryParse(Object? json) {
    if (json is! Map) return null;
    final id = _text(json['actionId']);
    final type = AgentActionType.tryParse(json['type']);
    final status = AgentActionStatus.tryParse(json['status']);
    if (id == null || type == null || status == null) return null;
    final payload = AgentPayload.tryParse(type, json['payload']);
    if (payload == null) return null;
    return AgentAction(
      actionId: id,
      title: _text(json['title']) ?? '',
      reason: _text(json['reason']) ?? '',
      payload: payload,
      status: status,
      wasEdited: json['wasEdited'] == true,
      decidedAt: _date(json['decidedAt']),
    );
  }

  Map<String, Object?> toMap() => {
    'actionId': actionId,
    'type': type.value,
    'title': title,
    'reason': reason,
    'payload': payload.toMap(),
    'status': status.name,
    'wasEdited': wasEdited,
    'decidedAt': decidedAt,
  };
}

typedef Clarification = ({String question, String answer});

/// Isian pengguna. `/agent` bersifat stateless, jadi data yang sama dikirim
/// ulang setiap kali agen melanjutkan setelah bertanya.
class AgentGoal {
  const AgentGoal({
    required this.goal,
    required this.portions,
    required this.cookDate,
    this.budget,
    this.clarifications = const [],
  });

  static const maxGoalLength = 500;
  static const maxPortions = 500;

  final String goal;
  final int portions;

  /// Pukul 00:00 lokal.
  final DateTime cookDate;

  /// Rupiah; `null` berarti tanpa batas.
  final num? budget;
  final List<Clarification> clarifications;

  AgentGoal answered(String question, String answer) => AgentGoal(
    goal: goal,
    portions: portions,
    cookDate: cookDate,
    budget: budget,
    clarifications: [...clarifications, (question: question, answer: answer)],
  );

  /// Pesan kesalahan, atau `null` bila boleh dikirim.
  String? validate({required DateTime today}) {
    if (goal.trim().isEmpty) return 'Tulis dulu tujuan memasaknya.';
    if (goal.trim().length > maxGoalLength) {
      return 'Tujuan maksimal $maxGoalLength karakter.';
    }
    if (portions < 1 || portions > maxPortions) {
      return 'Jumlah porsi harus 1 sampai $maxPortions.';
    }
    if (cookDate.isBefore(today)) {
      return 'Tanggal masak tidak boleh sebelum hari ini.';
    }
    if (budget != null && budget! < 0) return 'Batas belanja tidak valid.';
    return null;
  }
}

/// Pertanyaan agen bila data kurang.
class AgentQuestion {
  const AgentQuestion({required this.text, this.stockFoodId});

  final String text;

  /// Terisi untuk `stock_quantity`: bahan yang jumlahnya ditanyakan. `null`
  /// untuk `free_text`.
  final String? stockFoodId;

  static AgentQuestion? tryParse(Object? json) {
    if (json is! Map) return null;
    final text = _text(json['text']);
    final foodId = _text(json['foodId']);
    if (text == null) return null;
    return switch (json['kind']) {
      'stock_quantity' when foodId != null => AgentQuestion(
        text: text,
        stockFoodId: foodId,
      ),
      'free_text' => AgentQuestion(text: text),
      _ => null,
    };
  }
}

/// Jawaban `POST /agent` yang sudah divalidasi.
class AgentReply {
  const AgentReply({
    required this.steps,
    this.question,
    this.plan,
    this.actions = const [],
    this.warnings = const [],
  });

  /// Tepat salah satu dari [question] dan [plan] terisi.
  final AgentQuestion? question;
  final AgentPlan? plan;
  final List<AgentStep> steps;
  final List<AgentAction> actions;
  final List<String> warnings;

  static AgentReply? tryParse(Object? json) {
    if (json is! Map) return null;
    final steps = _list(json['steps'], AgentStep.tryParse);
    final actions = _list(json['actions'], AgentAction.tryParse);
    if (steps == null || actions == null) return null;
    switch (AgentRunStatus.tryParse(json['status'])) {
      case AgentRunStatus.needsInput:
        final question = AgentQuestion.tryParse(json['question']);
        if (question == null) return null;
        return AgentReply(steps: steps, question: question);
      case AgentRunStatus.awaitingApproval:
        final plan = AgentPlan.tryParse(json['plan']);
        // Worker tidak pernah boleh mengirim aksi yang sudah diputuskan.
        if (plan == null || actions.any((a) => !a.isPending)) return null;
        return AgentReply(
          steps: steps,
          plan: plan,
          actions: actions,
          warnings: _texts(json['warnings']),
        );
      case AgentRunStatus.completed || null:
        return null;
    }
  }
}

/// Satu jalannya agen beserta keputusan pengguna (riwayat).
class AgentRun {
  const AgentRun({
    required this.runId,
    required this.userId,
    required this.goal,
    required this.status,
    required this.createdAt,
    required this.updatedAt,
    this.steps = const [],
    this.plan,
    this.actions = const [],
    this.warnings = const [],
    this.rescuedValue = 0,
  });

  final String runId;
  final String userId;
  final AgentGoal goal;
  final AgentRunStatus status;
  final List<AgentStep> steps;
  final AgentPlan? plan;
  final List<AgentAction> actions;
  final List<String> warnings;

  /// Nilai bahan terselamatkan (Rp), terisi saat `deduct_stock` dijalankan.
  final num rescuedValue;
  final DateTime createdAt;
  final DateTime updatedAt;

  AgentAction? action(String actionId) =>
      actions.where((a) => a.actionId == actionId).firstOrNull;

  AgentRun copyWith({
    AgentGoal? goal,
    AgentRunStatus? status,
    List<AgentStep>? steps,
    AgentPlan? plan,
    List<AgentAction>? actions,
    List<String>? warnings,
    num? rescuedValue,
    DateTime? updatedAt,
  }) => AgentRun(
    runId: runId,
    userId: userId,
    goal: goal ?? this.goal,
    status: status ?? this.status,
    steps: steps ?? this.steps,
    plan: plan ?? this.plan,
    actions: actions ?? this.actions,
    warnings: warnings ?? this.warnings,
    rescuedValue: rescuedValue ?? this.rescuedValue,
    createdAt: createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
  );

  /// Menggabungkan jawaban agen. Langkah dari putaran sebelumnya tetap
  /// terlihat, jadi jejaknya utuh walau agen sempat bertanya.
  AgentRun withReply(AgentReply reply, {required DateTime now}) => copyWith(
    status: reply.question != null
        ? AgentRunStatus.needsInput
        : reply.actions.isEmpty
        ? AgentRunStatus.completed
        : AgentRunStatus.awaitingApproval,
    steps: [
      ...steps,
      for (final (i, step) in reply.steps.indexed)
        step.withOrder(steps.length + i + 1),
    ],
    plan: reply.plan,
    actions: reply.actions,
    warnings: reply.warnings,
    updatedAt: now,
  );

  static AgentRun? tryParse(String id, Map<String, Object?> data) {
    final goal = _text(data['goal']);
    final portions = _whole(data['portions']);
    final cookDate = _date(data['cookDate']);
    final status = AgentRunStatus.tryParse(data['status']);
    final steps = _list(data['steps'], AgentStep.tryParse);
    final actions = _list(data['actions'], AgentAction.tryParse);
    final created = _date(data['createdAt']);
    final budget = data['budget'];
    final rescued = data['rescuedValue'];
    if (goal == null || portions == null || cookDate == null) return null;
    if (status == null || steps == null || actions == null || created == null) {
      return null;
    }
    return AgentRun(
      runId: id,
      userId: _text(data['userId']) ?? '',
      goal: AgentGoal(
        goal: goal,
        portions: portions,
        cookDate: cookDate,
        budget: budget is num ? budget : null,
        clarifications: [
          if (data['clarifications'] case final List<Object?> list)
            for (final e in list)
              if (e is Map)
                (
                  question: _text(e['question']) ?? '',
                  answer: _text(e['answer']) ?? '',
                ),
        ],
      ),
      status: status,
      steps: steps,
      plan: AgentPlan.tryParse(data['plan']),
      actions: actions,
      warnings: _texts(data['warnings']),
      rescuedValue: rescued is num ? rescued : 0,
      createdAt: created,
      updatedAt: _date(data['updatedAt']) ?? created,
    );
  }

  Map<String, Object?> toMap() => {
    'runId': runId,
    'userId': userId,
    'goal': goal.goal,
    'portions': goal.portions,
    'cookDate': goal.cookDate,
    'budget': goal.budget,
    'status': status.value,
    'clarifications': [
      for (final c in goal.clarifications)
        {'question': c.question, 'answer': c.answer},
    ],
    'steps': [for (final s in steps) s.toMap()],
    'plan': plan?.toMap(),
    'actions': [for (final a in actions) a.toMap()],
    'warnings': warnings,
    'rescuedValue': rescuedValue,
    'createdAt': createdAt,
    'updatedAt': updatedAt,
  };
}

String? _text(Object? value) =>
    value is String && value.trim().isNotEmpty ? value.trim() : null;

int? _whole(Object? value) =>
    value is num && value.isFinite && value == value.roundToDouble()
    ? value.toInt()
    : null;

num? _positive(Object? value) =>
    value is num && value.isFinite && value > 0 ? value : null;

DateTime? _date(Object? value) => switch (value) {
  DateTime() => value,
  String() => DateTime.tryParse(value),
  _ => null,
};

List<String> _texts(Object? value) => [
  if (value is List)
    for (final e in value) ?_text(e),
];

/// `null` bila bukan daftar atau ada satu saja butir yang rusak: butir yang
/// hilang diam-diam akan mengubah arti rencana yang disetujui pengguna.
List<T>? _list<T extends Object>(Object? value, T? Function(Object?) parse) {
  if (value is! List) return null;
  final result = <T>[];
  for (final e in value) {
    final parsed = parse(e);
    if (parsed == null) return null;
    result.add(parsed);
  }
  return result;
}
