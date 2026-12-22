import 'dart:async';
import 'dart:convert';

import 'package:flex_split/models/workout_models.dart';
import 'package:flex_split/services/api_client.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  test('checkHealth calls /health without Authorization header', () async {
    final mock = MockClient((request) async {
      expect(request.url.toString(), 'http://127.0.0.1:8765/api/health');
      expect(request.headers.containsKey('Authorization'), isFalse);
      return http.Response(
        jsonEncode({
          'status': 'ok',
          'service': 'flex-split-backend',
          'version': '0.1.0',
          'server_time': '2026-01-05T10:30:00Z',
        }),
        200,
      );
    });

    final client = FlexSplitApiClient(
      baseUrl: 'http://127.0.0.1:8765/api/',
      authToken: 'secret-token',
      httpClient: mock,
    );
    final health = await client.checkHealth();
    expect(health.status, 'ok');
    expect(health.version, '0.1.0');
  });

  test(
    'fetchSessions sends Bearer token and throws ApiException on 401',
    () async {
      final mock = MockClient((request) async {
        expect(request.headers['Authorization'], 'Bearer bad-token');
        return http.Response(
          jsonEncode({'error': 'missing or invalid bearer token'}),
          401,
        );
      });

      final client = FlexSplitApiClient(
        baseUrl: 'http://127.0.0.1:8765/api',
        authToken: 'bad-token',
        httpClient: mock,
      );
      expect(
        () => client.fetchSessions(),
        throwsA(isA<ApiException>().having((e) => e.statusCode, 'code', 401)),
      );
    },
  );

  test('syncSessions posts client_sessions and parses merged result', () async {
    final session = SessionRecord(
      week: 1,
      dayKey: 'upper1',
      profile: 'gym',
      date: '2026-01-05',
      updatedAt: DateTime.parse('2026-01-05T10:00:00Z'),
      exercises: const [],
    );

    final mock = MockClient((request) async {
      expect(request.method, 'POST');
      expect(request.url.path, '/api/sync');
      expect(request.headers['Authorization'], 'Bearer valid-token');
      final sent = jsonDecode(request.body) as Map<String, dynamic>;
      expect((sent['client_sessions'] as Map).containsKey('w1_upper1'), isTrue);
      return http.Response(
        jsonEncode({
          'merged_sessions': {'w1_upper1': session.toJson()},
          'updated_on_server': ['w1_upper1'],
          'hook_executed': false,
        }),
        200,
      );
    });

    final client = FlexSplitApiClient(
      baseUrl: 'http://127.0.0.1:8765/api',
      authToken: 'valid-token',
      httpClient: mock,
    );
    final res = await client.syncSessions({'w1_upper1': session});
    expect(res.updatedOnServer, ['w1_upper1']);
    expect(res.mergedSessions['w1_upper1']?.profile, 'gym');
  });

  test('checkHealth throws TimeoutException when server hangs', () async {
    final mock = MockClient((_) async {
      await Future<void>.delayed(const Duration(milliseconds: 250));
      return http.Response('{}', 200);
    });

    final client = FlexSplitApiClient(
      baseUrl: 'http://127.0.0.1:8765/api',
      timeout: const Duration(milliseconds: 50),
      httpClient: mock,
    );
    expect(() => client.checkHealth(), throwsA(isA<TimeoutException>()));
  });

  test('deleteSession sends DELETE with Bearer token', () async {
    final mock = MockClient((request) async {
      expect(request.method, 'DELETE');
      expect(request.url.path, '/api/sessions/1/upper1');
      expect(request.headers['Authorization'], 'Bearer valid-token');
      return http.Response(
        jsonEncode({'deleted': true, 'session_key': 'w1_upper1'}),
        200,
      );
    });

    final client = FlexSplitApiClient(
      baseUrl: 'http://127.0.0.1:8765/api',
      authToken: 'valid-token',
      httpClient: mock,
    );
    await client.deleteSession(1, 'upper1');
  });

  test('saveProgram sends PUT /program with Bearer token', () async {
    const program = ProgramData(
      schemaVersion: 1,
      programName: 'Custom Split',
      availableProfiles: [ProfileSpec(key: 'gym', label: 'Gym')],
      weeks: [
        WeekSpec(
          week: 1,
          days: [DaySpec(dayKey: 'day1', label: 'Day 1', profiles: {})],
        ),
      ],
    );

    final mock = MockClient((request) async {
      expect(request.method, 'PUT');
      expect(request.url.path, '/api/program');
      expect(request.headers['Authorization'], 'Bearer valid-token');
      return http.Response(jsonEncode(program.toJson()), 200);
    });

    final client = FlexSplitApiClient(
      baseUrl: 'http://127.0.0.1:8765/api',
      authToken: 'valid-token',
      httpClient: mock,
    );
    final saved = await client.saveProgram(program);
    expect(saved.programName, 'Custom Split');
  });
}
