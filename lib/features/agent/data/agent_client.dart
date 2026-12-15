import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;
import 'package:http/http.dart' as http;

import '../../../core/config/app_config.dart';
import '../../scanner/data/ai_client.dart'
    show AiErrorCode, AiException, IdTokenSource;
import '../domain/agent_run.dart';

/// `POST /agent` (Contracts §4.6).
abstract class AgentClient {
  Future<AgentReply> run(AgentGoal goal, {required DateTime now});
}

/// Nomor pemasok dan isi Pantry tidak ikut dikirim: Worker membaca Pantry
/// sendiri memakai token pengguna.
Map<String, Object?> agentRequestBody(AgentGoal goal, {required DateTime now}) {
  final local = now.toLocal();
  return {
    'goal': goal.goal.trim(),
    'portions': goal.portions,
    'today': _calendarDate(local),
    'cookDate': _calendarDate(goal.cookDate),
    'utcOffsetMinutes': local.timeZoneOffset.inMinutes,
    'budget': goal.budget,
    'clarifications': [
      for (final c in goal.clarifications)
        {'question': c.question, 'answer': c.answer},
    ],
  };
}

String _calendarDate(DateTime date) {
  final d = date.toLocal();
  String two(int n) => '$n'.padLeft(2, '0');
  return '${d.year}-${two(d.month)}-${two(d.day)}';
}

AgentReply parseAgentReply(Object? json) =>
    AgentReply.tryParse(json) ??
    (throw const AiException(AiErrorCode.invalidResponse));

class HttpAgentClient implements AgentClient {
  HttpAgentClient({
    required this.baseUrl,
    required this.idToken,
    http.Client? client,
    this.timeout = AppConfig.aiTimeout,
  }) : _client = client ?? http.Client();

  final String baseUrl;
  final IdTokenSource idToken;
  final http.Client _client;
  final Duration timeout;

  /// Tidak pernah mengulang otomatis: satu permintaan memakai beberapa
  /// panggilan Gemini (Contracts §4.6).
  @override
  Future<AgentReply> run(AgentGoal goal, {required DateTime now}) async {
    final token = await idToken();
    if (token == null || token.isEmpty) {
      throw const AiException(AiErrorCode.unauthorized, 'Not signed in');
    }
    final http.Response response;
    try {
      response = await _client
          .post(
            Uri.parse(baseUrl).resolve('/agent'),
            headers: {
              'Authorization': 'Bearer $token',
              'Content-Type': 'application/json',
            },
            body: jsonEncode(agentRequestBody(goal, now: now)),
          )
          .timeout(timeout);
    } on TimeoutException {
      throw const AiException(AiErrorCode.timeout);
    } on http.ClientException catch (e) {
      throw AiException(AiErrorCode.network, e.message);
    }
    if (response.statusCode != 200) {
      throw AiException(AiException.codeForStatus(response.statusCode));
    }
    try {
      return parseAgentReply(jsonDecode(utf8.decode(response.bodyBytes)));
    } on FormatException {
      throw const AiException(AiErrorCode.invalidResponse);
    }
  }
}

/// Mode mock: menjawab dari `assets/fixtures/agent_responses.json`. Tujuan
/// yang memuat kata "tanya" memicu pertanyaan stok satu kali.
class MockAgentClient implements AgentClient {
  MockAgentClient({
    Future<String> Function()? loadFixture,
    this.latency = const Duration(milliseconds: 600),
  }) : _loadFixture =
           loadFixture ??
           (() =>
               rootBundle.loadString('assets/fixtures/agent_responses.json'));

  final Future<String> Function() _loadFixture;
  final Duration latency;
  bool _asked = false;

  @override
  Future<AgentReply> run(AgentGoal goal, {required DateTime now}) async {
    await Future<void>.delayed(latency);
    final fixture = jsonDecode(await _loadFixture()) as Map<String, Object?>;
    _asked = !_asked && goal.goal.toLowerCase().contains('tanya');
    return parseAgentReply(
      fixture[_asked ? 'needs_input' : 'awaiting_approval'],
    );
  }
}
