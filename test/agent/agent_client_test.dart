import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:optimeal/features/agent/data/agent_client.dart';
import 'package:optimeal/features/agent/domain/agent_run.dart';
import 'package:optimeal/features/scanner/data/ai_client.dart';

import 'agent_fakes.dart';

final _goal = AgentGoal(
  goal: ' Susun menu ',
  portions: 40,
  cookDate: DateTime(2026, 12, 21),
  budget: 150000,
).answered('Ada tamu?', 'Tidak');

Matcher _throwsAi(AiErrorCode code) =>
    throwsA(isA<AiException>().having((e) => e.code, 'code', code));

void main() {
  HttpAgentClient client(
    MockClient http, {
    Duration timeout = const Duration(seconds: 5),
  }) => HttpAgentClient(
    baseUrl: 'https://worker.test',
    idToken: () async => 'token',
    client: http,
    timeout: timeout,
  );

  test('mengirim tanggal kalender, zona waktu, dan token', () async {
    final body = (jsonDecode(await loadAgentFixture()) as Map)['needs_input'];
    late http.Request sent;
    final reply = await client(
      MockClient((request) async {
        sent = request;
        return http.Response.bytes(utf8.encode(jsonEncode(body)), 200);
      }),
    ).run(_goal, now: agentNow);

    expect(sent.url.path, '/agent');
    expect(sent.headers['Authorization'], 'Bearer token');
    expect(jsonDecode(sent.body), {
      'goal': 'Susun menu',
      'portions': 40,
      'today': '2026-12-20',
      'cookDate': '2026-12-21',
      'utcOffsetMinutes': agentNow.timeZoneOffset.inMinutes,
      'budget': 150000,
      'clarifications': [
        {'question': 'Ada tamu?', 'answer': 'Tidak'},
      ],
    });
    expect(reply.question!.stockFoodId, 'f_002');
  });

  test('tidak pernah mengulang otomatis, termasuk 500 dan 504', () async {
    for (final (status, code) in [
      (500, AiErrorCode.aiFailure),
      (504, AiErrorCode.timeout),
      (429, AiErrorCode.rateLimited),
      (401, AiErrorCode.unauthorized),
    ]) {
      var calls = 0;
      await expectLater(
        client(
          MockClient((_) async {
            calls++;
            return http.Response('{}', status);
          }),
        ).run(_goal, now: agentNow),
        _throwsAi(code),
      );
      expect(calls, 1);
    }
  });

  test('timeout dan jawaban rusak menjadi AiException', () async {
    await expectLater(
      client(
        MockClient((_) async {
          await Future<void>.delayed(const Duration(seconds: 1));
          return http.Response('{}', 200);
        }),
        timeout: const Duration(milliseconds: 20),
      ).run(_goal, now: agentNow),
      _throwsAi(AiErrorCode.timeout),
    );
    for (final body in ['bukan json', '{}']) {
      await expectLater(
        client(MockClient((_) async => http.Response(body, 200)))
            .run(_goal, now: agentNow),
        _throwsAi(AiErrorCode.invalidResponse),
      );
    }
  });
}
