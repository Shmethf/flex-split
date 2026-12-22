import 'dart:convert';

import 'package:flex_split/models/workout_models.dart';
import 'package:flex_split/services/api_client.dart';
import 'package:flex_split/state/tracker_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });
  test('testConnection reports reachable but unauthenticated on 401', () async {
    final controller = TrackerController(
      clientFactory: (settings) => FlexSplitApiClient(
        baseUrl: settings.apiBaseUrl,
        authToken: settings.authToken,
        httpClient: MockClient((request) async {
          if (request.url.path.endsWith('/health')) {
            return http.Response(
              jsonEncode({
                'status': 'ok',
                'service': 'flex-split-backend',
                'version': '0.1.0',
                'server_time': '2026-01-05T10:30:00Z',
              }),
              200,
            );
          }
          return http.Response(
            jsonEncode({'error': 'missing or invalid bearer token'}),
            401,
          );
        }),
      ),
    );

    final result = await controller.testConnection(
      const ServerSettings(
        apiBaseUrl: 'http://127.0.0.1:8765/api',
        authToken: 'wrong-token',
      ),
    );
    expect(result.reachable, isTrue);
    expect(result.authenticated, isFalse);
    expect(result.message, contains('401'));
  });

  test(
    'testConnection reports connected and authenticated when valid',
    () async {
      final controller = TrackerController(
        clientFactory: (settings) => FlexSplitApiClient(
          baseUrl: settings.apiBaseUrl,
          authToken: settings.authToken,
          httpClient: MockClient((request) async {
            if (request.url.path.endsWith('/health')) {
              return http.Response(
                jsonEncode({
                  'status': 'ok',
                  'service': 'flex-split-backend',
                  'version': '0.1.0',
                  'server_time': '2026-01-05T10:30:00Z',
                }),
                200,
              );
            }
            expect(request.headers['Authorization'], 'Bearer valid-token');
            return http.Response(
              jsonEncode({'schema_version': 1, 'sessions': {}}),
              200,
            );
          }),
        ),
      );

      final result = await controller.testConnection(
        const ServerSettings(
          apiBaseUrl: 'http://127.0.0.1:8765/api',
          authToken: 'valid-token',
        ),
      );
      expect(result.reachable, isTrue);
      expect(result.authenticated, isTrue);
      expect(result.message, contains('Connected & authenticated'));
    },
  );

  test(
    'deleteSession removes locally, queues offline, and sends DELETE on sync',
    () async {
      var isOnline = false;
      var deleteCalls = 0;
      final serverSessions = <String, dynamic>{
        'w1_upper1': {
          'week': 1,
          'day_key': 'upper1',
          'profile': 'gym',
          'date': '2026-01-05',
          'updated_at': '2026-01-05T10:00:00Z',
          'exercises': [],
        },
      };
      final programJson = {
        'schema_version': 1,
        'program_name': 'Test',
        'available_profiles': [
          {'key': 'gym', 'label': 'Gym'},
        ],
        'weeks': [],
      };

      final controller = TrackerController(
        clientFactory: (settings) => FlexSplitApiClient(
          baseUrl: settings.apiBaseUrl,
          httpClient: MockClient((request) async {
            if (!isOnline) {
              throw http.ClientException('offline');
            }
            if (request.url.path.endsWith('/health')) {
              return http.Response(
                jsonEncode({
                  'status': 'ok',
                  'service': 'flex-split-backend',
                  'version': '1.0.0',
                  'server_time': '2026-01-05T10:30:00Z',
                }),
                200,
              );
            }
            if (request.url.path.endsWith('/program')) {
              return http.Response(jsonEncode(programJson), 200);
            }
            if (request.method == 'DELETE' &&
                request.url.path.endsWith('/sessions/1/upper1')) {
              deleteCalls++;
              serverSessions.remove('w1_upper1');
              return http.Response(
                jsonEncode({'deleted': true, 'session_key': 'w1_upper1'}),
                200,
              );
            }
            if (request.url.path.endsWith('/sync')) {
              final body = jsonDecode(request.body) as Map<String, dynamic>;
              final clientSessions = Map<String, dynamic>.from(
                body['client_sessions'] as Map<String, dynamic>,
              );
              final merged = {...serverSessions, ...clientSessions};
              return http.Response(
                jsonEncode({
                  'merged_sessions': merged,
                  'updated_on_server': [],
                  'hook_executed': false,
                }),
                200,
              );
            }
            return http.Response('{}', 404);
          }),
        ),
      );

      isOnline = true;
      await controller.syncWithServer();
      expect(controller.workoutLog.sessions.containsKey('w1_upper1'), isTrue);

      isOnline = false;
      await controller.deleteSession(1, 'upper1');
      expect(controller.workoutLog.sessions.containsKey('w1_upper1'), isFalse);
      expect(controller.pendingDeleteKeys, contains('w1_upper1'));
      expect(deleteCalls, 0);

      isOnline = true;
      await controller.syncWithServer();
      expect(deleteCalls, 1);
      expect(controller.pendingDeleteKeys, isEmpty);
      expect(controller.workoutLog.sessions.containsKey('w1_upper1'), isFalse);
    },
  );
}
