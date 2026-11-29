import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:optimeal/features/home/presentation/home_screen.dart';
import 'package:optimeal/features/notification/application/notification_providers.dart';
import 'package:optimeal/features/notification/data/notification_service.dart';
import 'package:optimeal/features/notification/domain/notification_planner.dart';
import 'package:optimeal/features/pantry/application/pantry_providers.dart';
import 'package:optimeal/features/pantry/data/pantry_repository.dart';
import 'package:optimeal/features/pantry/presentation/food_detail_screen.dart';
import 'package:optimeal/features/pantry/presentation/pantry_screen.dart';
import 'package:optimeal/features/profile/presentation/about_screen.dart';
import 'package:optimeal/features/profile/presentation/profile_screen.dart';
import 'package:optimeal/features/recipes/application/recipe_providers.dart';
import 'package:optimeal/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/fakes.dart';

class _SilentNotifications implements NotificationService {
  @override
  Stream<String> get taps => const Stream.empty();
  @override
  Future<void> init() async {}
  @override
  Future<void> requestPermissions() async {}
  @override
  Future<void> cancelAll() async {}
  @override
  Future<String?> launchPayload() async => null;
  @override
  Future<void> replaceAll(
    List<PlannedNotification> plan,
    NotificationSettings settings,
  ) async {}
}

/// Android system back inside the signed-in app.
void main() {
  /// Reads synchronously: real file I/O never completes inside `testWidgets`.
  Future<String> read(String path) async => File(path).readAsStringSync();

  late List<MethodCall> platformCalls;

  bool appClosed() =>
      platformCalls.any((c) => c.method == 'SystemNavigator.pop');

  /// Some tabs animate forever, so wait a fixed time instead of settling.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> pumpShell(WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.binding.setSurfaceSize(const Size(402, 874));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    platformCalls = [];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        platformCalls.add(call);
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          pantryRepositoryProvider.overrideWithValue(
            MockPantryRepository(
              loadFixture: () => read('assets/fixtures/food_items.json'),
            ),
          ),
          photoStoreProvider.overrideWithValue(MemoryPhotoStore()),
          notificationServiceProvider.overrideWithValue(_SilentNotifications()),
          recipeFixtureLoaderProvider.overrideWithValue(
            () => read('assets/fixtures/recipes.json'),
          ),
        ],
        child: const MaterialApp(home: AppShell()),
      ),
    );
    await settle(tester);
  }

  Future<void> open(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await settle(tester);
  }

  Future<void> back(WidgetTester tester) async {
    await tester.binding.handlePopRoute();
    await settle(tester);
  }

  testWidgets('closes a pushed screen, then goes Home, then leaves', (
    tester,
  ) async {
    await pumpShell(tester);
    await open(tester, find.text('Pantry').last);
    await open(tester, find.text('Strawberries').last);
    expect(find.byType(FoodDetailScreen), findsOneWidget);

    await back(tester);
    expect(find.byType(FoodDetailScreen), findsNothing);
    expect(find.byType(PantryScreen), findsOneWidget);
    expect(appClosed(), isFalse);

    await back(tester);
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(appClosed(), isFalse);

    await back(tester);
    expect(appClosed(), isTrue);
  });

  testWidgets('returns from a Profile sub-screen to Profile', (tester) async {
    await pumpShell(tester);
    await open(tester, find.text('Profile').last);
    await open(tester, find.text('About'));
    expect(find.byType(AboutScreen), findsOneWidget);

    await back(tester);

    expect(find.byType(AboutScreen), findsNothing);
    expect(find.byType(ProfileScreen), findsOneWidget);
    expect(appClosed(), isFalse);
  });

  testWidgets('leaves a screen open in another tab where it was', (
    tester,
  ) async {
    await pumpShell(tester);
    await open(tester, find.text('Pantry').last);
    await open(tester, find.text('Strawberries').last);
    await open(tester, find.text('Profile').last);

    await back(tester); // Profile has nothing to close: go Home.
    await open(tester, find.text('Pantry').last);

    expect(find.byType(FoodDetailScreen), findsOneWidget);
    expect(appClosed(), isFalse);
  });
}
