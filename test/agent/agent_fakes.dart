import 'dart:io';

import 'package:optimeal/core/models/food_item.dart';
import 'package:optimeal/features/agent/domain/agent_run.dart';

/// "Hari ini" pada semua tes agen.
final agentNow = DateTime(2026, 12, 20, 10);

FoodItem food(
  String id, {
  String name = 'Bayam',
  num? quantity = 2.5,
  String? unit = 'kg',
  num? unitPrice = 12000,
  int daysLeft = 2,
}) => FoodItem(
  foodId: id,
  userId: 'u',
  name: name,
  category: 'Vegetables',
  quantity: quantity,
  unit: unit,
  unitPrice: unitPrice,
  storageLocation: StorageLocation.fridge,
  purchaseDate: DateTime(2026, 12, 15),
  shelfLifeDays: 5 + daysLeft,
  estimatedEndDate: DateTime(2026, 12, 20 + daysLeft),
  hasPhoto: false,
  createdAt: DateTime(2026, 12, 15),
  updatedAt: DateTime(2026, 12, 15),
);

/// Angka stok sengaja salah: aplikasi harus memakai stok terbaru.
DeductItem deduct(String id, num quantity, {String unit = 'kg'}) => DeductItem(
  foodId: id,
  name: 'Bayam',
  quantity: quantity,
  unit: unit,
  stockBefore: 99,
  stockAfter: 99,
);

const corn = ShoppingItem(
  name: 'Jagung manis',
  quantity: 3,
  unit: 'kg',
  unitPrice: 14000,
  priceSource: PriceSource.estimate,
);

AgentAction action(String id, AgentPayload payload) =>
    AgentAction(actionId: id, title: id, reason: 'alasan', payload: payload);

AgentRun run(List<AgentAction> actions) => AgentRun(
  runId: 'run_1',
  userId: 'u',
  goal: AgentGoal(
    goal: 'Susun menu besok',
    portions: 40,
    cookDate: DateTime(2026, 12, 21),
    budget: 150000,
  ),
  status: AgentRunStatus.awaitingApproval,
  steps: const [
    AgentStep(order: 1, tool: 'get_stock', summary: 'Baca', ok: true),
  ],
  actions: actions,
  createdAt: agentNow,
  updatedAt: agentNow,
);

Future<String> loadAgentFixture() =>
    File('assets/fixtures/agent_responses.json').readAsString();
