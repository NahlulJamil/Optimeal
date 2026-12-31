import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:optimeal/features/menu/application/menu_providers.dart';
import 'package:optimeal/features/menu/data/menu_ai_client.dart';
import 'package:optimeal/features/menu/domain/warung_menu.dart';
import 'package:optimeal/features/scanner/data/ai_client.dart';

Map<String, Object?> _doc([Map<String, Object?> changes = const {}]) => {
  'menuId': 'm1',
  'name': 'Dimsum Sawi',
  'dailyPortions': 20,
  'ingredients': [
    {'name': 'Sawi', 'pantryName': null, 'quantityPerPortion': 30, 'unit': 'g'},
  ],
  'createdAt': DateTime(2026, 12, 31),
  'updatedAt': DateTime(2026, 12, 31),
  ...changes,
};

void main() {
  group('WarungMenu (Contracts §3.10)', () {
    test('bolak-balik tanpa kehilangan data', () {
      final menu = WarungMenu.tryParse('m1', _doc())!;
      expect(menu.toMap(), _doc());
      expect(menu.need.ingredients.single.pantryName, isNull);
    });

    test('dokumen di luar batas ditolak', () {
      for (final bad in <Map<String, Object?>>[
        {'name': '  '},
        {'dailyPortions': 0},
        {'dailyPortions': 1001},
        {'dailyPortions': 1.5},
        {'ingredients': <Object?>[]},
        {'createdAt': null},
      ]) {
        expect(WarungMenu.tryParse('m1', _doc(bad)), isNull, reason: '$bad');
      }
    });

    test('bahan cacat dibuang dan jumlahnya maksimal 30', () {
      Map<String, Object?> item(Object? quantity, {Object? unit = 'g'}) => {
        'name': 'Sawi',
        'quantityPerPortion': quantity,
        'unit': unit,
      };
      expect(
        parseMenuIngredients([
          item(0),
          item(-1),
          item('30'),
          item(double.infinity),
          item(5, unit: ''),
          'Sawi',
          item(5),
        ]),
        hasLength(1),
      );
      expect(parseMenuIngredients(List.filled(40, item(5))), hasLength(30));
    });
  });

  test('nama Pantry hanya dicocokkan bila persis sama', () {
    const names = ['Sawi', 'Daging Ayam'];
    expect(matchPantryName(' sawi ', names), 'Sawi');
    expect(matchPantryName('Sawi Putih', names), isNull);
    expect(matchPantryName('Ayam', names), isNull);
  });

  group('POST /analyze-menu (Contracts §4.7)', () {
    HttpMenuAiClient client(
      Future<http.Response> Function(http.Request) handler,
    ) => HttpMenuAiClient(
      baseUrl: 'https://worker.test',
      idToken: () async => 'token-uji',
      client: MockClient(handler),
    );

    test('mengirim nama menu dan membaca bahan', () async {
      late http.Request sent;
      final fixture = jsonDecode(
        await File('assets/fixtures/ai_responses.json').readAsString(),
      ) as Map<String, Object?>;
      final result = await client((r) async {
        sent = r;
        return http.Response(jsonEncode(fixture['analyze-menu']), 200);
      }).analyze('Dimsum Sawi');

      expect(sent.url.path, '/analyze-menu');
      expect(sent.headers['Authorization'], 'Bearer token-uji');
      expect(jsonDecode(sent.body), {'name': 'Dimsum Sawi'});
      expect(result, hasLength(5));
      expect(result.first.quantityPerPortion, 30);
      expect(result.every((i) => i.pantryName == null), isTrue);
    });

    test('hanya 500 dan 504 yang diulang, paling banyak dua kali', () async {
      for (final (status, calls) in [(500, 3), (504, 3), (429, 1), (400, 1)]) {
        var count = 0;
        await expectLater(
          client((_) async {
            count++;
            return http.Response('{}', status);
          }).analyze('Dimsum'),
          throwsA(isA<AiException>()),
        );
        expect(count, calls, reason: 'HTTP $status');
      }
    });

    test('jawaban tanpa bahan dianggap gagal', () {
      expect(
        client((_) async => http.Response('{"ingredients":[]}', 200))
            .analyze('Dimsum'),
        throwsA(isA<AiException>()),
      );
    });
  });

  test('MenuReadiness tanpa Pantry tidak menyebut menu kurang', () {
    const readiness = MenuReadiness();
    expect(readiness.status, isNull);
    expect(readiness.short, isEmpty);
  });
}
