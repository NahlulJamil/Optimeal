import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/config/app_config.dart';
import '../../../core/connectivity/offline_error.dart';
import '../../../core/connectivity/online_status.dart';
import '../../../core/connectivity/sync_status.dart';
import '../../../core/models/food_item.dart';
import '../../notification/application/notification_providers.dart'
    show expiringSoonProvider;
import '../../pantry/application/pantry_providers.dart';
import '../../pantry/domain/shelf_life.dart';
import '../../recipes/application/recipe_providers.dart'
    show recipeUserIdProvider;
import '../../scanner/application/scanner_providers.dart'
    show idTokenSourceProvider;
import '../../scanner/data/ai_client.dart' show AiErrorCode, AiException;
import '../data/menu_ai_client.dart';
import '../data/menu_store.dart';
import '../domain/menu_stock.dart';
import '../domain/warung_menu.dart';

/// Bagian tab Menu (PRD §3.10).
enum MenuSection { mine, ideas }

class MenuSectionController extends Notifier<MenuSection> {
  @override
  MenuSection build() => MenuSection.mine;

  void select(MenuSection section) => state = section;
}

final menuSectionProvider =
    NotifierProvider<MenuSectionController, MenuSection>(
      MenuSectionController.new,
    );

/// `null` saat belum login.
final menuStoreProvider = Provider<MenuStore?>((ref) {
  if (AppConfig.useMock) return MemoryMenuStore();
  final uid = ref.watch(recipeUserIdProvider);
  return uid == null ? null : FirestoreMenuStore(userId: uid);
});

final menuAiClientProvider = Provider<MenuAiClient>((ref) {
  if (AppConfig.useMock) return MockMenuAiClient();
  return HttpMenuAiClient(
    baseUrl: AppConfig.aiProxyUrl,
    idToken: ref.watch(idTokenSourceProvider),
  );
});

/// Perubahan ditolak karena perangkat offline atau belum login.
class MenuWriteBlocked implements Exception {
  const MenuWriteBlocked();
}

/// Menu milik pemilik, urut nama.
class MenusController extends AsyncNotifier<List<WarungMenu>> {
  @override
  Future<List<WarungMenu>> build() async {
    final store = ref.watch(menuStoreProvider);
    final online = ref.watch(onlineStatusProvider);
    return _sorted(await store?.fetchAll(fromCache: !online) ?? const []);
  }

  Future<void> save(WarungMenu menu) async {
    await _writableStore().put(menu);
    state = AsyncData(
      _sorted([
        for (final m in state.value ?? const <WarungMenu>[])
          if (m.menuId != menu.menuId) m,
        menu,
      ]),
    );
  }

  Future<void> remove(String menuId) async {
    await _writableStore().delete(menuId);
    state = AsyncData([
      for (final m in state.value ?? const <WarungMenu>[])
        if (m.menuId != menuId) m,
    ]);
  }

  MenuStore _writableStore() {
    final store = ref.read(menuStoreProvider);
    if (store == null || ref.read(writeBlockedProvider)) {
      throw const MenuWriteBlocked();
    }
    return store;
  }

  static List<WarungMenu> _sorted(Iterable<WarungMenu> menus) =>
      [...menus]
        ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
}

final menusProvider = AsyncNotifierProvider<MenusController, List<WarungMenu>>(
  MenusController.new,
);

/// Isi `reminderMenusProvider` supaya pengingat masa simpan menyebut menu
/// (PRD §3.6 aturan 8). Dipasang di `main.dart`.
List<MenuNeed> reminderMenus(Ref ref) => [
  for (final m in ref.watch(menusProvider).value ?? const <WarungMenu>[])
    m.need,
];

/// Semua bahan Pantry bernama [pantryName], termasuk yang lewat estimasi.
List<FoodItem> _foodsNamed(String? pantryName, Iterable<FoodItem> pantry) {
  final key = (pantryName ?? '').trim().toLowerCase();
  return [
    if (key.isNotEmpty)
      for (final f in pantry)
        if (f.name.trim().toLowerCase() == key) f,
  ];
}

/// Satu bahan menu, siap ditampilkan.
class MenuLine {
  MenuLine(this.stock, List<FoodItem> foods, Iterable<FoodItem> expiringSoon)
    : locations = {
        for (final f in foods)
          if (daysLeft(f) >= 0) f.storageLocation.label,
      },
      hasPastEstimate = foods.any((f) => daysLeft(f) < 0),
      expiresIn = foods
          .where(expiringSoon.contains)
          .map((f) => daysLeft(f))
          .fold(null, (min, d) => min == null || d < min ? d : min);

  final MenuIngredientStock stock;
  final Set<String> locations;

  /// Ada bahan yang lewat estimasi masa simpan, jadi tidak ikut dihitung.
  final bool hasPastEstimate;

  /// Sisa hari bahan yang mendekati batas masa simpan; `null` bila tidak ada.
  final int? expiresIn;

  MenuIngredientNeed get ingredient => stock.ingredient;
  bool get isEnough => stock.status == MenuStockStatus.enough;
  bool get isShort => stock.status == MenuStockStatus.short;
}

/// Menu beserta kesiapan stoknya. [status] dan [lines] kosong selama Pantry
/// belum terbaca, supaya menu tidak keliru disebut kurang.
class MenuReadiness {
  const MenuReadiness({this.status, this.lines = const []});

  final MenuStockStatus? status;
  final List<MenuLine> lines;

  int get enoughCount => lines.where((l) => l.isEnough).length;
  List<MenuLine> get short => [
    for (final l in lines)
      if (l.isShort) l,
  ];

  /// Bahan yang mendekati batas, paling mendesak lebih dulu.
  List<MenuLine> get expiring => [
    for (final l in lines)
      if (l.expiresIn != null) l,
  ]..sort((a, b) => a.expiresIn!.compareTo(b.expiresIn!));
}

/// Menghitung kesiapan stok dari Pantry terbaru. Dipakai daftar, detail, dan
/// form (untuk menu yang belum disimpan).
final menuReadinessProvider = Provider<MenuReadiness Function(MenuNeed menu)>((
  ref,
) {
  final pantry = ref.watch(pantryControllerProvider).value;
  final expiring = ref.watch(expiringSoonProvider);
  return (menu) {
    if (pantry == null) return const MenuReadiness();
    final stock = evaluateMenuStock(menu, pantry);
    return MenuReadiness(
      status: stock.status,
      lines: [
        for (final i in stock.ingredients)
          MenuLine(i, _foodsNamed(i.ingredient.pantryName, pantry), expiring),
      ],
    );
  };
});

/// Nama bahan Pantry tanpa kembar, untuk dihubungkan ke bahan menu.
List<String> pantryNames(Iterable<FoodItem> pantry) {
  final names = <String, String>{};
  for (final f in pantry) {
    final name = f.name.trim();
    if (name.isEmpty || name.length > MenuLimits.ingredientName) continue;
    names.putIfAbsent(name.toLowerCase(), () => name);
  }
  return names.values.toList()
    ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
}

/// Nama Pantry yang persis sama dengan [ingredientName] (tanpa membedakan
/// huruf besar). Nama yang hanya mirip tidak ditebak.
String? matchPantryName(String ingredientName, Iterable<String> names) {
  final key = ingredientName.trim().toLowerCase();
  return names.where((n) => n.toLowerCase() == key).firstOrNull;
}

/// Pesan untuk pengguna; tidak pernah menampilkan detail internal.
String menuErrorMessage(Object error) {
  if (error is MenuWriteBlocked) return offlineActionMessage;
  if (error is AiException) {
    return switch (error.code) {
      AiErrorCode.rateLimited =>
        'Layanan AI sedang sibuk. Coba lagi nanti atau isi bahan manual.',
      AiErrorCode.unauthorized => 'Sesi kamu berakhir. Silakan masuk kembali.',
      AiErrorCode.network =>
        'Server tidak terjangkau. Periksa koneksi atau isi bahan manual.',
      _ => 'AI belum berhasil mengusulkan bahan. Coba lagi atau isi manual.',
    };
  }
  if (error is TimeoutException || isOfflineError(error)) {
    return 'Koneksi terputus. Perubahan belum dipastikan tersimpan, coba lagi.';
  }
  return 'Terjadi kesalahan. Coba lagi.';
}
