import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:optimeal/core/connectivity/online_status.dart';
import 'package:optimeal/core/theme/app_theme.dart';
import 'package:optimeal/core/widgets/app_bottom_nav.dart';
import 'package:optimeal/core/widgets/app_widgets.dart';
import 'package:optimeal/features/menu/application/menu_providers.dart';
import 'package:optimeal/features/menu/data/menu_ai_client.dart';
import 'package:optimeal/features/menu/data/menu_store.dart';
import 'package:optimeal/features/menu/domain/menu_stock.dart';
import 'package:optimeal/features/menu/domain/warung_menu.dart';
import 'package:optimeal/features/menu/presentation/menu_screen.dart';
import 'package:optimeal/features/notification/application/notification_providers.dart';
import 'package:optimeal/features/pantry/application/pantry_providers.dart';
import 'package:optimeal/features/pantry/data/pantry_repository.dart';
import 'package:optimeal/features/scanner/data/ai_client.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/fakes.dart';

class _OfflineStatus extends OnlineStatus {
  @override
  bool build() => false;
}

class _FailingAi implements MenuAiClient {
  @override
  Future<List<MenuIngredientNeed>> analyze(String menuName) async =>
      throw const AiException(AiErrorCode.rateLimited);
}

WarungMenu _menu(
  String id,
  String name, {
  num perPortion = 5,
  String unit = 'g',
  String? pantryName = 'Baby Spinach',
}) => WarungMenu(
  menuId: id,
  name: name,
  dailyPortions: 20,
  ingredients: [
    MenuIngredientNeed(
      name: 'Bayam',
      quantityPerPortion: perPortion,
      unit: unit,
      pantryName: pantryName,
    ),
  ],
  createdAt: DateTime(2026, 12, 30),
  updatedAt: DateTime(2026, 12, 30),
);

/// Tanggal fixture tetap, jadi dibuat relatif terhadap hari ini.
String _freshFoods(String? raw, int daysLeft) {
  final foods = jsonDecode(raw!) as List<Object?>;
  final end = DateTime.now().add(Duration(days: daysLeft)).toIso8601String();
  return jsonEncode([
    for (final f in foods.cast<Map<String, Object?>>())
      {...f, 'estimatedEndDate': end},
  ]);
}

void main() {
  // Font asli, supaya teks yang meluap terukur seperti di ponsel.
  setUpAll(() async {
    final inter = FontLoader('Inter');
    for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
      inter.addFont(rootBundle.load('assets/fonts/Inter-$weight.ttf'));
    }
    await inter.load();
  });

  late ProviderContainer container;
  late MemoryMenuStore store;

  Future<void> open(
    WidgetTester tester, {
    List<WarungMenu> menus = const [],
    bool offline = false,
    MenuAiClient? ai,
    double textScale = 1,
    int daysLeft = 10,
  }) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(360, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final foods = _freshFoods(await tester.runAsync(loadFoodFixture), daysLeft);
    final aiFixture = await tester.runAsync(
      () => File('assets/fixtures/ai_responses.json').readAsString(),
    );
    store = MemoryMenuStore(menus);
    container = ProviderContainer(
      overrides: [
        pantryRepositoryProvider.overrideWithValue(
          MockPantryRepository(loadFixture: () async => foods),
        ),
        photoStoreProvider.overrideWithValue(MemoryPhotoStore()),
        menuStoreProvider.overrideWithValue(store),
        reminderMenusProvider.overrideWith(reminderMenus),
        menuAiClientProvider.overrideWithValue(
          ai ??
              MockMenuAiClient(
                loadFixture: () async => aiFixture!,
                latency: Duration.zero,
              ),
        ),
        if (offline) onlineStatusProvider.overrideWith(_OfflineStatus.new),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AppTheme.light(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
          home: const MenuScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> fillBasics(WidgetTester tester) async {
    await tester.enterText(find.byKey(const Key('menu-name')), 'Dimsum Sawi');
    await tester.enterText(find.byKey(const Key('menu-portions')), '20');
  }

  VoidCallback? primary(WidgetTester tester, String label) => tester
      .widget<PrimaryButton>(find.widgetWithText(PrimaryButton, label))
      .onPressed;

  testWidgets('usulan AI baru tersimpan setelah pemilik menyimpan', (
    tester,
  ) async {
    await open(tester);
    expect(find.text('Belum ada menu'), findsOneWidget);
    await tester.tap(find.text('Tambah menu pertama'));
    await tester.pumpAndSettle();

    // Isian kosong ditolak sebelum memanggil AI.
    await tester.tap(find.text('Analisis Bahan dengan AI'));
    await tester.pumpAndSettle();
    expect(find.text('Isi nama menu.'), findsOneWidget);

    await fillBasics(tester);
    await tester.tap(find.text('Analisis Bahan dengan AI'));
    await tester.pumpAndSettle();
    expect(find.text('AI mengusulkan 5 bahan'), findsOneWidget);
    expect(await store.fetchAll(), isEmpty);

    // Satu dihapus, satu tidak dicentang.
    await tester.tap(find.byTooltip('Hapus Kecap asin'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(Checkbox).last);
    await tester.pumpAndSettle();
    expect(find.text('3/4 dipakai'), findsOneWidget);

    // Sawi dihubungkan ke bahan Pantry.
    await tester.tap(find.text('Sawi'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('ingredient-pantry')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Baby Spinach').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Simpan bahan'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Simpan ke Menu Saya'));
    await tester.pumpAndSettle();
    final saved = (await store.fetchAll()).single;
    expect(saved.name, 'Dimsum Sawi');
    expect(saved.dailyPortions, 20);
    expect(saved.ingredients.map((i) => i.name), [
      'Sawi',
      'Kulit dimsum',
      'Daging ayam',
    ]);
    expect(saved.ingredients.first.pantryName, 'Baby Spinach');

    // 20 × 30 g = 600 g, Pantry 200 g.
    expect(find.text('Bahan Kurang (1)'), findsOneWidget);
    expect(find.text('Kurang: Sawi (400 g)'), findsOneWidget);
    // Pengingat masa simpan ikut mengenal menu ini.
    expect(container.read(reminderMenusProvider).single.name, 'Dimsum Sawi');
  });

  testWidgets('AI gagal: bahan tetap bisa diisi manual', (tester) async {
    await open(tester, ai: _FailingAi());
    await tester.tap(find.text('Tambah'));
    await tester.pumpAndSettle();
    await fillBasics(tester);
    await tester.tap(find.text('Analisis Bahan dengan AI'));
    await tester.pumpAndSettle();
    expect(find.textContaining('sedang sibuk'), findsOneWidget);

    await tester.tap(find.text('Atau isi daftar bahan secara manual'));
    await tester.pumpAndSettle();
    expect(primary(tester, 'Simpan ke Menu Saya'), isNull);
    await tester.tap(find.text('Tambah bahan manual'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('ingredient-name')),
      'baby spinach',
    );
    await tester.enterText(find.byKey(const Key('ingredient-quantity')), '0');
    await tester.enterText(find.byKey(const Key('ingredient-unit')), 'g');
    await tester.tap(find.text('Simpan bahan'));
    await tester.pumpAndSettle();
    expect(find.textContaining('lebih dari 0'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('ingredient-quantity')), '2,5');
    await tester.tap(find.text('Simpan bahan'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Simpan ke Menu Saya'));
    await tester.pumpAndSettle();

    final item = (await store.fetchAll()).single.ingredients.single;
    expect(item.quantityPerPortion, 2.5);
    expect(item.pantryName, 'Baby Spinach');
    expect(find.text('Stok Cukup'), findsOneWidget);
  });

  testWidgets('ubah mempertahankan id, lalu hapus dengan konfirmasi', (
    tester,
  ) async {
    await open(tester, menus: [_menu('m1', 'Sayur Bening')]);
    await tester.tap(find.text('Sayur Bening'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Butuh 100 g/hari · Pantry: 200 g'),
      findsOneWidget,
    );

    await tester.tap(find.text('Ubah menu'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('menu-portions')), '60');
    await tester.tap(find.text('Lanjut ke daftar bahan'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Simpan ke Menu Saya'));
    await tester.pumpAndSettle();
    expect(find.text('Kurang 100 g'), findsOneWidget);
    final saved = (await store.fetchAll()).single;
    expect(saved.menuId, 'm1');
    expect(saved.createdAt, DateTime(2026, 12, 30));

    await tester.tap(find.text('Hapus'));
    await tester.pumpAndSettle();
    expect(await store.fetchAll(), hasLength(1));
    await tester.tap(find.text('Hapus').last);
    await tester.pumpAndSettle();
    expect(await store.fetchAll(), isEmpty);
    expect(find.text('Belum ada menu'), findsOneWidget);
  });

  testWidgets('tiga status, filter, dan pencarian', (tester) async {
    await open(
      tester,
      menus: [
        _menu('a', 'Menu Cukup'),
        _menu('b', 'Menu Kurang', perPortion: 50),
        _menu('c', 'Menu Tanpa Pantry', pantryName: null),
      ],
    );
    expect(find.text('Stok Cukup'), findsOneWidget);
    expect(find.text('Bahan Kurang (1)'), findsOneWidget);
    expect(find.text('Belum bisa dicek'), findsOneWidget);

    await tester.tap(find.text('Kurang (1)'));
    await tester.pumpAndSettle();
    expect(find.text('Menu Kurang'), findsOneWidget);
    expect(find.text('Menu Cukup'), findsNothing);

    await tester.tap(find.text('Semua (3)'));
    await tester.enterText(find.byType(TextField), 'tanpa');
    await tester.pumpAndSettle();
    expect(find.text('Menu Tanpa Pantry'), findsOneWidget);
    expect(find.text('Menu Kurang'), findsNothing);
  });

  testWidgets(
    'bahan mendekati batas diprioritaskan, yang lewat tidak dihitung',
    (tester) async {
      await open(tester, daysLeft: 1, menus: [_menu('a', 'Sayur Bening')]);
      expect(find.text('Prioritas Olah'), findsOneWidget);
      expect(find.text('Prioritas (1)'), findsOneWidget);
      expect(
        find.textContaining('mendekati batas masa simpan'),
        findsOneWidget,
      );

      await open(tester, daysLeft: -2, menus: [_menu('a', 'Sayur Bening')]);
      expect(find.text('Bahan Kurang (1)'), findsOneWidget);
      await tester.tap(find.text('Sayur Bening'));
      await tester.pumpAndSettle();
      expect(find.textContaining('tidak dihitung'), findsOneWidget);
    },
  );

  testWidgets('offline: menu terbaca, semua perubahan nonaktif', (
    tester,
  ) async {
    await open(tester, offline: true, menus: [_menu('m1', 'Sayur Bening')]);
    expect(
      tester
          .widget<ButtonStyleButton>(
            find.ancestor(
              of: find.text('Tambah'),
              matching: find.bySubtype<FilledButton>(),
            ),
          )
          .onPressed,
      isNull,
    );
    await tester.tap(find.text('Sayur Bening'));
    await tester.pumpAndSettle();
    expect(primary(tester, 'Ubah menu'), isNull);
    expect(
      tester
          .widget<OutlinedButton>(find.widgetWithText(OutlinedButton, 'Hapus'))
          .onPressed,
      isNull,
    );
    await expectLater(
      container.read(menusProvider.notifier).save(_menu('m2', 'Lain')),
      throwsA(isA<MenuWriteBlocked>()),
    );
    expect(await store.fetchAll(), hasLength(1));
  });

  testWidgets('koneksi putus saat mengisi form menonaktifkan simpan', (
    tester,
  ) async {
    await open(tester);
    await tester.tap(find.text('Tambah'));
    await tester.pumpAndSettle();
    await fillBasics(tester);
    await tester.tap(find.text('Analisis Bahan dengan AI'));
    await tester.pumpAndSettle();
    expect(primary(tester, 'Simpan ke Menu Saya'), isNotNull);

    container.read(onlineStatusProvider.notifier).set(false);
    await tester.pumpAndSettle();
    expect(primary(tester, 'Simpan ke Menu Saya'), isNull);
    expect(find.text('Sawi'), findsOneWidget);
  });

  testWidgets('kembali dari langkah bahan tidak membuang isian', (
    tester,
  ) async {
    await open(tester);
    await tester.tap(find.text('Tambah'));
    await tester.pumpAndSettle();
    await fillBasics(tester);
    await tester.tap(find.text('Analisis Bahan dengan AI'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Kembali'));
    await tester.pumpAndSettle();
    expect(find.text('Dimsum Sawi'), findsOneWidget);
    expect(find.text('Lanjut ke daftar bahan'), findsOneWidget);

    await tester.tap(find.byTooltip('Kembali'));
    await tester.pumpAndSettle();
    expect(find.text('Buang perubahan?'), findsOneWidget);
    await tester.tap(find.text('Buang'));
    await tester.pumpAndSettle();
    expect(find.text('Belum ada menu'), findsOneWidget);
    expect(await store.fetchAll(), isEmpty);
  });

  testWidgets('huruf besar tidak membuat layar meluap', (tester) async {
    await open(
      tester,
      textScale: 1.5,
      menus: [_menu('b', 'Ayam Geprek Sambal Bawang Spesial', perPortion: 50)],
    );
    await tester.tap(find.textContaining('Ayam Geprek'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ubah menu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lanjut ke daftar bahan'));
    await tester.pumpAndSettle();
    expect(find.text('Periksa Bahan'), findsOneWidget);
  });

  testWidgets('tab bernama Menu dan Ide Menu menampilkan resep', (
    tester,
  ) async {
    await open(tester);
    await tester.tap(find.text('Ide Menu'));
    await tester.pumpAndSettle();
    expect(find.text('Daftar Menu'), findsNothing);
    expect(container.read(menuSectionProvider), MenuSection.ideas);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          bottomNavigationBar: AppBottomNav(
            current: AppTab.menu,
            onTabSelected: (_) {},
            onAddPressed: () {},
          ),
        ),
      ),
    );
    expect(find.text('Menu'), findsOneWidget);
    expect(find.text('Resep'), findsNothing);
  });
}
