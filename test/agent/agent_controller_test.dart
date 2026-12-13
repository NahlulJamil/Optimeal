import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:optimeal/core/connectivity/online_status.dart';
import 'package:optimeal/core/models/food_item.dart';
import 'package:optimeal/features/agent/application/agent_providers.dart';
import 'package:optimeal/features/agent/data/agent_client.dart';
import 'package:optimeal/features/agent/data/agent_store.dart';
import 'package:optimeal/features/agent/domain/agent_policy.dart';
import 'package:optimeal/features/agent/domain/agent_run.dart';
import 'package:optimeal/features/pantry/application/pantry_providers.dart';
import 'package:optimeal/features/profile/data/external_url_launcher.dart';
import 'package:optimeal/features/scanner/data/ai_client.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/fakes.dart';
import 'agent_fakes.dart';

/// Menjawab [replies] berurutan; jawaban terakhir dipakai terus.
class _FakeClient implements AgentClient {
  final List<AgentGoal> goals = [];
  List<AgentReply> replies = [];
  Object? failure;

  @override
  Future<AgentReply> run(AgentGoal goal, {required DateTime now}) async {
    goals.add(goal);
    if (failure case final f?) throw f;
    return replies.length == 1 ? replies.single : replies.removeAt(0);
  }
}

class _FlakyStore extends MemoryAgentStore {
  _FlakyStore({required super.pantry});

  bool failsToSave = false;

  @override
  Future<void> putRun(AgentRun run) async {
    if (failsToSave) throw StateError('offline');
    return super.putRun(run);
  }
}

const _step = AgentStep(order: 1, tool: 'get_stock', summary: 's', ok: true);

AgentReply _plan(List<AgentPayload> payloads) => AgentReply(
  steps: const [_step],
  plan: const AgentPlan(
    summary: 'ok',
    menus: [AgentMenu(name: 'Sup', portions: 4, ingredients: [])],
    shopping: [corn],
    overBudgetBy: 0,
  ),
  actions: [for (final (i, p) in payloads.indexed) action('a_${i + 1}', p)],
);

AgentReply _asks(String text, {String? foodId}) => AgentReply(
  steps: const [_step],
  question: AgentQuestion(text: text, stockFoodId: foodId),
);

/// Baby Spinach pada fixture: 200 g.
AgentPayload _useSpinach(num grams) =>
    DeductStockPayload([deduct('f_002', grams, unit: 'g')]);
const _shopping = ShoppingListPayload(title: 't', items: [corn]);
const _order = SupplierOrderPayload([
  OrderItem(name: 'Jagung', quantity: 1, unit: 'kg'),
]);

final _goal = AgentGoal(
  goal: 'Susun menu',
  portions: 4,
  cookDate: DateTime(2026, 12, 21),
);

void main() {
  late _FakeClient client;
  late _FlakyStore store;
  late ProviderContainer container;
  late DateTime now;
  late List<String> opened;
  late bool canOpen;

  AgentController controller() =>
      container.read(agentControllerProvider.notifier);
  Future<List<FoodItem>> pantry() =>
      container.read(pantryControllerProvider.future);
  Future<num?> spinach() async =>
      (await pantry()).where((i) => i.foodId == 'f_002').firstOrNull?.quantity;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    client = _FakeClient();
    now = agentNow;
    opened = [];
    canOpen = true;
    final repository = fixtureRepository();
    store = _FlakyStore(pantry: repository);
    container = ProviderContainer(
      overrides: [
        pantryRepositoryProvider.overrideWithValue(repository),
        photoStoreProvider.overrideWithValue(MemoryPhotoStore()),
        agentClientProvider.overrideWithValue(client),
        agentStoreProvider.overrideWithValue(store),
        agentClockProvider.overrideWithValue(() => now),
        externalUrlLauncherProvider.overrideWithValue((url) async {
          opened.add(url);
          return canOpen;
        }),
      ],
    );
    addTearDown(container.dispose);
    container.listen(agentControllerProvider, (_, _) {});
    await container.read(agentControllerProvider.future);
  });

  test('menyusun rencana tidak mengubah data apa pun', () async {
    final before = [for (final i in await pantry()) i.toJson()];
    client.replies = [
      _plan([_shopping, _useSpinach(150), _order]),
    ];
    final result = await controller().start(_goal);

    expect(result.status, AgentRunStatus.awaitingApproval);
    expect([for (final i in await pantry()) i.toJson()], before);
    expect(await store.fetchLists(), isEmpty);
    expect(opened, isEmpty);
    expect((await store.fetchRuns()).single.runId, result.runId);
  });

  test('menyetujui pengurangan stok memperbarui Pantry satu kali', () async {
    client.replies = [
      _plan([_useSpinach(150)]),
    ];
    final planned = await controller().start(_goal);
    final pending = planned.action('a_1')!;
    final done = await controller().approve(planned, pending);

    expect(done.action('a_1')!.status, AgentActionStatus.executed);
    expect(await spinach(), 50);
    // Persetujuan kedua memakai salinan lama yang masih `pending`.
    await expectLater(
      controller().approve(planned, pending),
      throwsA(isA<ActionAlreadyDecided>()),
    );
    expect(await spinach(), 50);
  });

  test('stok yang keburu berkurang membatalkan aksi', () async {
    client.replies = [
      _plan([_useSpinach(150)]),
    ];
    final planned = await controller().start(_goal);
    final food = (await pantry()).firstWhere((i) => i.foodId == 'f_002');
    await container
        .read(pantryControllerProvider.notifier)
        .edit(food.copyWith(quantity: () => 100));

    final done = await controller().approve(planned, planned.action('a_1')!);
    expect(done.action('a_1')!.status, AgentActionStatus.failed);
    expect(await spinach(), 100);
  });

  test('bahan yang habis hilang dari Pantry', () async {
    client.replies = [
      _plan([_useSpinach(200)]),
    ];
    final planned = await controller().start(_goal);
    await controller().approve(planned, planned.action('a_1')!);
    expect((await pantry()).any((i) => i.foodId == 'f_002'), isFalse);
  });

  test('nilai hasil edit yang dijalankan', () async {
    client.replies = [
      _plan([_useSpinach(150)]),
    ];
    final planned = await controller().start(_goal);
    final edited = await controller().edit(
      planned,
      planned.action('a_1')!,
      _useSpinach(20),
    );
    expect(await spinach(), 200);
    await controller().approve(edited, edited.action('a_1')!);
    expect(await spinach(), 180);
  });

  test('menolak tidak mengubah data dan tetap tercatat', () async {
    client.replies = [
      _plan([_shopping]),
    ];
    final planned = await controller().start(_goal);
    final done = await controller().reject(planned, planned.action('a_1')!);
    expect(done.status, AgentRunStatus.completed);
    expect(await store.fetchLists(), isEmpty);
    expect(
      (await store.fetchRuns()).single.action('a_1')!.status,
      AgentActionStatus.rejected,
    );
  });

  test('daftar belanja tersimpan setelah disetujui', () async {
    client.replies = [
      _plan([_shopping]),
    ];
    final planned = await controller().start(_goal);
    await controller().approve(planned, planned.action('a_1')!);
    final list = (await container.read(shoppingListsProvider.future)).single;
    expect((list.total, list.runId), (42000, planned.runId));

    await container
        .read(shoppingListsProvider.notifier)
        .setBought(list, 0, true);
    expect((await store.fetchLists()).single.boughtCount, 1);
  });

  test('draf WhatsApp: gagal dibuka berarti aksi tetap menunggu', () async {
    client.replies = [
      _plan([_order]),
    ];
    final planned = await controller().start(_goal);
    final supplier = await container
        .read(suppliersProvider.notifier)
        .save(name: 'Bu Tini', whatsappNumber: '6281234567890');

    canOpen = false;
    await expectLater(
      controller().approveOrder(planned, planned.action('a_1')!, supplier),
      throwsA(isA<AgentException>()),
    );
    expect((await store.fetchRuns()).single.action('a_1')!.isPending, isTrue);

    canOpen = true;
    await controller().approveOrder(planned, planned.action('a_1')!, supplier);
    expect(opened, hasLength(2));
    await expectLater(
      controller().approveOrder(planned, planned.action('a_1')!, supplier),
      throwsA(isA<ActionAlreadyDecided>()),
    );
    expect(opened, hasLength(2));
  });

  test('menjawab stok menyimpan ke Pantry lalu melanjutkan', () async {
    client.replies = [
      _asks('Berapa?', foodId: 'f_002'),
      _plan([_shopping]),
    ];
    final asking = await controller().start(_goal);
    expect(asking.status, AgentRunStatus.needsInput);
    final next = await controller().answerStock(asking, 3, 'kg');

    expect(await spinach(), 3);
    expect(next.runId, asking.runId);
    expect(next.steps.map((s) => s.order), [1, 2]);
    expect(controller().questionFor(next.runId), isNull);
    expect(await store.fetchRuns(), hasLength(1));
  });

  test('jawaban bebas dikirim ulang beserta pertanyaannya', () async {
    client.replies = [_asks('Ada tamu?'), _plan(const [])];
    final asking = await controller().start(_goal);
    final next = await controller().answerText(asking, ' Tidak ');
    expect(client.goals.last.clarifications, [
      (question: 'Ada tamu?', answer: 'Tidak'),
    ]);
    expect(next.goal.clarifications, hasLength(1));
  });

  test('batas 5 per jam; melanjutkan tidak dihitung', () async {
    client.replies = [_asks('Ada tamu?')];
    late AgentRun last;
    for (var i = 0; i < AgentLimits.perHour; i++) {
      last = await controller().start(_goal);
      now = now.add(const Duration(minutes: 1));
    }
    await controller().answerText(last, 'Tidak');
    await expectLater(
      controller().start(_goal),
      throwsA(
        isA<AgentException>().having(
          (e) => e.failure,
          'failure',
          AgentFailure.quotaReached,
        ),
      ),
    );
    expect(client.goals, hasLength(AgentLimits.perHour + 1));
    now = now.add(const Duration(hours: 1));
    await controller().start(_goal);
  });

  test('batas 15 per hari walau batas per jam belum tercapai', () async {
    client.replies = [_plan(const [])];
    final first = now;
    for (var i = 0; i < AgentLimits.perDay; i++) {
      await controller().start(_goal);
      now = now.add(const Duration(minutes: 61));
    }
    await expectLater(
      controller().start(_goal),
      throwsA(
        isA<AgentException>().having(
          (e) => e.failure,
          'failure',
          AgentFailure.quotaReached,
        ),
      ),
    );
    expect(client.goals, hasLength(AgentLimits.perDay));
    now = first.add(const Duration(days: 1));
    await controller().start(_goal);
  });

  test('rencana yang gagal tersimpan tetap bisa dijalankan', () async {
    client.replies = [
      _plan([_shopping]),
    ];
    store.failsToSave = true;
    final planned = await controller().start(_goal);
    container.invalidate(agentControllerProvider);
    expect(
      (await container.read(agentControllerProvider.future)).single.runId,
      planned.runId,
    );

    store.failsToSave = false;
    final done = await controller().approve(planned, planned.action('a_1')!);
    expect(done.status, AgentRunStatus.completed);
  });

  test('offline tidak memanggil agen', () async {
    client.replies = [_plan(const [])];
    container.read(onlineStatusProvider.notifier).set(false);
    await expectLater(
      controller().start(_goal),
      throwsA(isA<AgentException>()),
    );
    expect(client.goals, isEmpty);
  });

  test('kegagalan agen tidak menambah riwayat', () async {
    client.failure = const AiException(AiErrorCode.timeout);
    await expectLater(controller().start(_goal), throwsA(isA<AiException>()));
    expect(await store.fetchRuns(), isEmpty);
  });
}
