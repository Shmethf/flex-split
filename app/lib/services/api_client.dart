import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/workout_models.dart';

class ApiException implements Exception {
  const ApiException(this.statusCode, this.message);

  final int statusCode;
  final String message;

  @override
  String toString() => 'ApiException($statusCode): $message';
}

class FlexSplitApiClient {
  FlexSplitApiClient({
    required this.baseUrl,
    this.authToken = '',
    this.timeout = const Duration(seconds: 6),
    http.Client? httpClient,
  }) : _client = httpClient ?? http.Client();

  final String baseUrl;
  final String authToken;
  final Duration timeout;
  final http.Client _client;

  Uri _uri(String path) {
    final normalizedBase = baseUrl.trim().replaceAll(RegExp(r'/+$'), '');
    final normalizedPath = path.startsWith('/') ? path : '/$path';
    return Uri.parse('$normalizedBase$normalizedPath');
  }

  Map<String, String> _headers({bool includeAuth = true}) {
    final headers = <String, String>{
      'Content-Type': 'application/json',
      'Accept': 'application/json',
    };
    final trimmed = authToken.trim();
    if (includeAuth && trimmed.isNotEmpty) {
      headers['Authorization'] = 'Bearer $trimmed';
    }
    return headers;
  }

  Map<String, dynamic> _decodeJson(http.Response response) {
    if (response.statusCode >= 200 && response.statusCode < 300) {
      return jsonDecode(response.body) as Map<String, dynamic>;
    }
    var message = 'Request failed with status ${response.statusCode}';
    try {
      final decoded = jsonDecode(response.body);
      if (decoded is Map<String, dynamic> && decoded['error'] is String) {
        message = decoded['error'] as String;
      }
    } catch (_) {
      // Preserve fallback message when error body is not JSON.
    }
    throw ApiException(response.statusCode, message);
  }

  Future<HealthStatus> checkHealth() async {
    final response = await _client
        .get(_uri('/health'), headers: _headers(includeAuth: false))
        .timeout(timeout);
    return HealthStatus.fromJson(_decodeJson(response));
  }

  Future<ProgramData> fetchProgram() async {
    final response = await _client
        .get(_uri('/program'), headers: _headers())
        .timeout(timeout);
    return ProgramData.fromJson(_decodeJson(response));
  }

  Future<ProgramData> saveProgram(ProgramData program) async {
    final response = await _client
        .put(
          _uri('/program'),
          headers: _headers(),
          body: jsonEncode(program.toJson()),
        )
        .timeout(timeout);
    return ProgramData.fromJson(_decodeJson(response));
  }

  Future<WorkoutLog> fetchSessions() async {
    final response = await _client
        .get(_uri('/sessions'), headers: _headers())
        .timeout(timeout);
    return WorkoutLog.fromJson(_decodeJson(response));
  }

  Future<SessionRecord> saveSession(SessionRecord session) async {
    final response = await _client
        .put(
          _uri('/sessions/${session.week}/${session.dayKey}'),
          headers: _headers(),
          body: jsonEncode(session.toJson()),
        )
        .timeout(timeout);
    final decoded = _decodeJson(response);
    return SessionRecord.fromJson(decoded['session'] as Map<String, dynamic>);
  }

  Future<void> deleteSession(int week, String dayKey) async {
    final response = await _client
        .delete(_uri('/sessions/$week/$dayKey'), headers: _headers())
        .timeout(timeout);
    _decodeJson(response);
  }

  Future<SyncResponse> syncSessions(
    Map<String, SessionRecord> clientSessions,
  ) async {
    final payload = {
      'client_sessions': clientSessions.map(
        (key, value) => MapEntry(key, value.toJson()),
      ),
    };
    final response = await _client
        .post(_uri('/sync'), headers: _headers(), body: jsonEncode(payload))
        .timeout(timeout);
    return SyncResponse.fromJson(_decodeJson(response));
  }
}
