import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;
import 'package:http/http.dart' as http;

import '../../../core/config/app_config.dart';
import '../../scanner/data/ai_client.dart'
    show AiErrorCode, AiException, IdTokenSource;
import '../domain/menu_stock.dart';
import '../domain/warung_menu.dart';

/// `POST /analyze-menu` (Contracts §4.7). Hasilnya hanya usulan; pemilik yang
/// memeriksa dan menyimpannya.
abstract class MenuAiClient {
  Future<List<MenuIngredientNeed>> analyze(String menuName);
}

List<MenuIngredientNeed> parseAnalyzeMenu(Object? json) {
  final ingredients = parseMenuIngredients(
    json is Map ? json['ingredients'] : null,
  );
  if (ingredients.isEmpty) {
    throw const AiException(AiErrorCode.invalidResponse, 'No ingredients');
  }
  return ingredients;
}

class HttpMenuAiClient implements MenuAiClient {
  HttpMenuAiClient({
    required this.baseUrl,
    required this.idToken,
    http.Client? client,
    this.timeout = AppConfig.aiTimeout,
    this.maxRetries = AppConfig.aiMaxRetries,
  }) : _client = client ?? http.Client();

  final String baseUrl;
  final IdTokenSource idToken;
  final http.Client _client;
  final Duration timeout;
  final int maxRetries;

  /// Hanya 500 dan 504 yang diulang (Contracts §4.1).
  @override
  Future<List<MenuIngredientNeed>> analyze(String menuName) async {
    final token = await idToken();
    if (token == null || token.isEmpty) {
      throw const AiException(AiErrorCode.unauthorized, 'Not signed in');
    }
    for (var attempt = 0; ; attempt++) {
      try {
        return await _request(menuName, token);
      } on AiException catch (e) {
        if (!e.retryable || attempt >= maxRetries) rethrow;
      }
    }
  }

  Future<List<MenuIngredientNeed>> _request(String name, String token) async {
    try {
      final response = await _client
          .post(
            Uri.parse(baseUrl).resolve('/analyze-menu'),
            headers: {
              'Authorization': 'Bearer $token',
              'Content-Type': 'application/json',
            },
            body: jsonEncode({'name': name}),
          )
          .timeout(timeout);
      if (response.statusCode != 200) {
        throw AiException(AiException.codeForStatus(response.statusCode));
      }
      return parseAnalyzeMenu(jsonDecode(utf8.decode(response.bodyBytes)));
    } on TimeoutException {
      throw const AiException(AiErrorCode.timeout);
    } on http.ClientException catch (e) {
      throw AiException(AiErrorCode.network, e.message);
    } on FormatException {
      throw const AiException(AiErrorCode.invalidResponse);
    }
  }
}

/// Mode mock: selalu menjawab contoh dari `assets/fixtures/ai_responses.json`.
class MockMenuAiClient implements MenuAiClient {
  MockMenuAiClient({
    Future<String> Function()? loadFixture,
    this.latency = const Duration(milliseconds: 600),
  }) : _loadFixture =
           loadFixture ??
           (() => rootBundle.loadString('assets/fixtures/ai_responses.json'));

  final Future<String> Function() _loadFixture;
  final Duration latency;

  @override
  Future<List<MenuIngredientNeed>> analyze(String menuName) async {
    await Future<void>.delayed(latency);
    final fixture = jsonDecode(await _loadFixture()) as Map<String, Object?>;
    return parseAnalyzeMenu(fixture['analyze-menu']);
  }
}
