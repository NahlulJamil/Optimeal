import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:optimeal/core/connectivity/online_status.dart';
import 'package:optimeal/features/agent/application/agent_providers.dart';
import 'package:optimeal/features/agent/data/agent_client.dart';
import 'package:optimeal/features/agent/data/agent_store.dart';
import 'package:optimeal/features/agent/presentation/agent_screen.dart';
import 'package:optimeal/features/pantry/application/pantry_providers.dart';
import 'package:optimeal/features/pantry/data/pantry_repository.dart';
import 'package:optimeal/features/profile/data/external_url_launcher.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/fakes.dart';
import 'agent_fakes.dart';

/// Alur penuh lewat layar memakai fixture mode mock.
void main() {
  late ProviderContainer container;
  late MemoryAgentStore store;

  Future<void> open(WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    // Layar ponsel kecil dan tinggi, supaya semua kartu ikut dibangun dan
    // teks yang meluap ketahuan.
    tester.view.physicalSize = const Size(360, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    // Berkas dibaca lebih dulu; sisanya berjalan di waktu tiruan.
    final foods = await tester.runAsync(loadFoodFixture);
    final repository = MockPantryRepository(loadFixture: () async => foods!);
    store = MemoryAgentStore(pantry: repository);
    final fixture = await tester.runAsync(loadAgentFixture);
    container = ProviderContainer(
      overrides: [
        pantryRepositoryProvider.overrideWithValue(repository),
        photoStoreProvider.overrideWithValue(MemoryPhotoStore()),
        agentStoreProvider.overrideWithValue(store),
        agentClockProvider.overrideWithValue(() => agentNow),
        agentClientProvider.overrideWithValue(
          MockAgentClient(
            loadFixture: () async => fixture!,
            latency: Duration.zero,
          ),
        ),
        externalUrlLauncherProvider.overrideWithValue((_) async => true),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: AgentScreen()),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> submit(WidgetTester tester, String goal) async {
    await tester.enterText(find.byKey(const Key('agent-goal')), goal);
    await tester.enterText(find.byKey(const Key('agent-portions')), '4');
    await tester.enterText(find.byKey(const Key('agent-budget')), '150.000');
    await tester.tap(find.text('Susun rencana'));
    await tester.pumpAndSettle();
  }

  num? spinach() => container
      .read(pantryControllerProvider)
      .value!
      .where((i) => i.foodId == 'f_002')
      .firstOrNull
      ?.quantity;

  testWidgets('tujuan → rencana → setujui, edit, tolak → riwayat', (
    tester,
  ) async {
    await open(tester);
    await submit(tester, 'Susun menu besok');

    expect(find.text('Baca stok'), findsOneWidget);
    expect(find.text('Sayur Bening Bayam · 4 porsi'), findsOneWidget);
    expect(find.text('Memakai stok Pantry'), findsOneWidget);
    expect(find.text('Rp14.000/kg (perkiraan)'), findsWidgets);
    expect(find.text('200 g → 50 g'), findsOneWidget);
    expect(find.text('Setujui'), findsNWidgets(2));
    expect(spinach(), 200);

    // Edit pengurangan stok menjadi habis; dampaknya harus disebutkan.
    await tester.tap(find.text('Edit').last);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('edit-quantity-Baby Spinach')),
      '200',
    );
    await tester.tap(find.text('Simpan perubahan'));
    await tester.pumpAndSettle();
    expect(find.text('200 g → 0 g'), findsOneWidget);
    expect(find.textContaining('dihapus dari Pantry'), findsOneWidget);
    expect(find.text('Diedit'), findsOneWidget);
    expect(spinach(), 200);

    await tester.tap(find.text('Setujui').last);
    await tester.pumpAndSettle();
    expect(spinach(), isNull);
    expect(find.text('Dijalankan'), findsOneWidget);

    await tester.tap(find.text('Tolak'));
    await tester.pumpAndSettle();
    expect(find.text('Ditolak'), findsOneWidget);
    expect(await store.fetchLists(), isEmpty);

    await tester.tap(find.byTooltip('Kembali'));
    await tester.pumpAndSettle();
    expect(find.text('Selesai'), findsOneWidget);
  });

  testWidgets('agen bertanya stok, jawabannya disimpan ke Pantry', (
    tester,
  ) async {
    await open(tester);
    await submit(tester, 'Tanya dulu bila stok kosong');
    expect(find.text('Berapa stok bayam saat ini?'), findsOneWidget);

    await tester.tap(find.text('Jawab dan lanjutkan'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Isi jumlah dan satuan'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('agent-answer')), '300');
    await tester.enterText(find.byKey(const Key('agent-answer-unit')), 'g');
    await tester.tap(find.text('Jawab dan lanjutkan'));
    await tester.pumpAndSettle();
    expect(spinach(), 300);
    expect(find.text('300 g → 150 g'), findsOneWidget);
  });

  testWidgets('stok tidak cukup: Setujui terkunci sampai diedit', (
    tester,
  ) async {
    await open(tester);
    await submit(tester, 'Susun menu besok');
    final food = container
        .read(pantryControllerProvider)
        .value!
        .firstWhere((i) => i.foodId == 'f_002');
    await container
        .read(pantryControllerProvider.notifier)
        .edit(food.copyWith(quantity: () => 100));
    await tester.pumpAndSettle();
    expect(find.textContaining('Stok sekarang 100 g'), findsOneWidget);
    final approve = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Setujui').last,
    );
    expect(approve.onPressed, isNull);
  });

  testWidgets('isian salah dijelaskan tanpa memanggil agen', (tester) async {
    await open(tester);
    await tester.tap(find.text('Susun rencana'));
    await tester.pumpAndSettle();
    expect(find.text('Tulis dulu tujuan memasaknya.'), findsOneWidget);
    expect(await store.fetchRuns(), isEmpty);
  });

  testWidgets('offline: tombol nonaktif dengan penjelasan', (tester) async {
    await open(tester);
    container.read(onlineStatusProvider.notifier).set(false);
    await tester.pumpAndSettle();
    expect(find.textContaining('Kamu sedang offline'), findsOneWidget);
    final button = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Susun rencana'),
    );
    expect(button.onPressed, isNull);
  });

  testWidgets('menambah pemasok menormalkan nomornya', (tester) async {
    await open(tester);
    await tester.tap(find.text('Pemasok'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tambah pemasok'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('supplier-name')), 'Bu Tini');
    await tester.enterText(find.byKey(const Key('supplier-number')), '123');
    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();
    expect(find.textContaining('belum benar'), findsOneWidget);
    await tester.enterText(
      find.byKey(const Key('supplier-number')),
      '0812 3456 7890',
    );
    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();
    expect(find.text('+6281234567890'), findsOneWidget);
  });
}
