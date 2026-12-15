import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:optimeal/features/agent/data/agent_store.dart';
import 'package:optimeal/features/agent/domain/agent_policy.dart';
import 'package:optimeal/features/agent/domain/agent_records.dart';
import 'package:optimeal/features/agent/domain/agent_run.dart';

import 'agent_fakes.dart';

void main() {
  group('applyDeduction', () {
    AgentRun deductRun(List<DeductItem> items) =>
        run([action('a_1', DeductStockPayload(items))]);

    test('memakai stok terbaru, bukan stok saat rencana dibuat', () {
      final result = applyDeduction(deductRun([deduct('f', 2)]), 'a_1', {
        'f': food('f'),
      }, now: agentNow);
      final done = result.run.action('a_1')!;
      final item = (done.payload as DeductStockPayload).items.single;
      expect(done.status, AgentActionStatus.executed);
      expect((item.stockBefore, item.stockAfter), (2.5, 0.5));
      expect(result.updated.single.quantity, 0.5);
      expect(result.updated.single.unitPrice, 12000);
      expect(result.run.status, AgentRunStatus.completed);
      expect(result.run.rescuedValue, 24000);
    });

    test('bahan habis dihapus, tanpa sisa pembulatan biner', () {
      final result = applyDeduction(
        deductRun([deduct('f', 0.1), deduct('f', 0.2)]),
        'a_1',
        {'f': food('f', quantity: 0.3)},
        now: agentNow,
      );
      expect(result.updated, isEmpty);
      expect(result.removedIds, {'f'});
    });

    test('satu bahan kurang membatalkan semuanya', () {
      for (final stock in [
        {'a': food('a'), 'b': food('b', quantity: 1)},
        {'a': food('a'), 'b': food('b', unit: 'ikat')},
        {'a': food('a'), 'b': food('b', quantity: null)},
        {'a': food('a')},
      ]) {
        final result = applyDeduction(
          deductRun([deduct('a', 1), deduct('b', 2)]),
          'a_1',
          stock,
          now: agentNow,
        );
        expect(result.run.action('a_1')!.status, AgentActionStatus.failed);
        expect(result.updated, isEmpty);
        expect(result.removedIds, isEmpty);
        expect(result.run.rescuedValue, 0);
      }
    });

    test('nilai terselamatkan hanya untuk sisa ≤ 3 hari dan berharga', () {
      final result = applyDeduction(
        deductRun([deduct('a', 1), deduct('b', 1), deduct('c', 1)]),
        'a_1',
        {
          'a': food('a', daysLeft: 3),
          'b': food('b', daysLeft: 4),
          'c': food('c', daysLeft: 1, unitPrice: null),
        },
        now: agentNow,
      );
      expect(result.run.rescuedValue, 12000);
    });

    test('tidak bisa dijalankan dua kali', () {
      final stock = {'f': food('f')};
      final once = applyDeduction(
        deductRun([deduct('f', 1)]),
        'a_1',
        stock,
        now: agentNow,
      ).run;
      expect(
        () => applyDeduction(once, 'a_1', stock, now: agentNow),
        throwsA(isA<ActionAlreadyDecided>()),
      );
    });
  });

  test('rencana selesai setelah aksi terakhir diputuskan', () {
    final start = run([
      action('a_1', const ShoppingListPayload(title: 't', items: [corn])),
      action('a_2', DeductStockPayload([deduct('f', 1)])),
    ]);
    final one = decideAction(
      start,
      'a_1',
      AgentActionStatus.rejected,
      now: agentNow,
    );
    expect(one.status, AgentRunStatus.awaitingApproval);
    expect(one.action('a_1')!.decidedAt, agentNow);
    final two = decideAction(
      one,
      'a_2',
      AgentActionStatus.rejected,
      now: agentNow,
    );
    expect(two.status, AgentRunStatus.completed);
  });

  test('edit menandai aksi dan tetap menunggu persetujuan', () {
    final edited = editAction(
      run([
        action('a_1', DeductStockPayload([deduct('f', 2)])),
      ]),
      'a_1',
      DeductStockPayload([deduct('f', 1)]),
      now: agentNow,
    ).action('a_1')!;
    expect((edited.wasEdited, edited.isPending), (true, true));
  });

  test('nomor WhatsApp dinormalkan', () {
    for (final input in [
      '0812-3456-7890',
      '+62 812 3456 7890',
      '6281234567890',
      '81234567890',
    ]) {
      expect(normalizeWhatsappNumber(input), '6281234567890', reason: input);
    }
    for (final bad in ['', '0812', 'abc', '0812x3456789', '+0812345678901']) {
      expect(normalizeWhatsappNumber(bad), isNull, reason: bad);
    }
  });

  test('draf WhatsApp memuat semua bahan dan aman di URL', () {
    final url = whatsappUrl(
      Supplier(
        supplierId: 's',
        userId: 'u',
        name: 'Bu Tini & Anak',
        whatsappNumber: '6281234567890',
        createdAt: agentNow,
        updatedAt: agentNow,
      ),
      const SupplierOrderPayload([
        OrderItem(name: 'Jagung manis', quantity: 2.5, unit: 'kg'),
      ]),
    );
    final uri = Uri.parse(url);
    expect((uri.host, uri.path), ('wa.me', '/6281234567890'));
    expect(uri.queryParameters['text'], contains('Bu Tini & Anak'));
    expect(uri.queryParameters['text'], contains('- Jagung manis 2,5 kg'));
    expect(url, isNot(contains('+')));
  });

  test('validasi tujuan', () {
    String? check({String goal = 'x', int portions = 1, int day = 20}) =>
        AgentGoal(
          goal: goal,
          portions: portions,
          cookDate: DateTime(2026, 12, day),
        ).validate(today: DateTime(2026, 12, 20));
    expect(check(), isNull);
    expect(check(goal: ' '), isNotNull);
    expect(check(goal: 'x' * 501), isNotNull);
    expect(check(portions: 0), isNotNull);
    expect(check(portions: 501), isNotNull);
    expect(check(day: 19), isNotNull);
  });

  test('riwayat utuh setelah bolak-balik lewat format Firestore', () {
    final original = decideAction(
      run([
        action('a_1', const ShoppingListPayload(title: 't', items: [corn])),
        action('a_2', DeductStockPayload([deduct('f', 2)])),
      ]),
      'a_1',
      AgentActionStatus.executed,
      now: agentNow,
    );
    final doc = toFirestoreMap(original.toMap());
    expect(doc['cookDate'], isA<Timestamp>());
    expect(
      ((doc['actions']! as List).first as Map)['decidedAt'],
      isA<Timestamp>(),
    );
    final back = AgentRun.tryParse('run_1', fromFirestoreMap(doc))!;
    expect(back.toMap(), original.toMap());
  });

  test('jawaban agen yang rusak ditolak seluruhnya', () async {
    final fixture = await loadAgentFixture();
    Map<String, Object?> reply() =>
        (jsonDecode(fixture) as Map)['awaiting_approval']
            as Map<String, Object?>;
    List<Object?> actionsOf(Map<String, Object?> r) =>
        r['actions']! as List<Object?>;

    expect(AgentReply.tryParse(reply()), isNotNull);

    expect(AgentReply.tryParse(reply()..['plan'] = null), isNull);

    final decided = reply();
    (actionsOf(decided).first! as Map)['status'] = 'executed';
    expect(AgentReply.tryParse(decided), isNull);

    final negative = reply();
    final payload = (actionsOf(negative).last! as Map)['payload'] as Map;
    ((payload['items'] as List).first as Map)['quantity'] = -5;
    expect(AgentReply.tryParse(negative), isNull);
  });
}
