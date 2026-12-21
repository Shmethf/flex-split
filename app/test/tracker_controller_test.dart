import 'dart:convert';

import 'package:flex_split/models/workout_models.dart';
import 'package:flex_split/services/api_client.dart';
import 'package:flex_split/state/tracker_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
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
}
