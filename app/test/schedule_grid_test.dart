import 'dart:convert';

import 'package:flex_split/models/workout_models.dart';
import 'package:flex_split/screens/schedule_grid_screen.dart';
import 'package:flex_split/services/api_client.dart';
import 'package:flex_split/state/tracker_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('shows empty state when no program is loaded', (tester) async {
    final controller = TrackerController();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: ScheduleGridScreen(controller: controller)),
      ),
    );

    expect(find.text('No program loaded yet'), findsOneWidget);
    expect(find.text('Open Settings'), findsOneWidget);
  });

  testWidgets('renders multi-profile grid, completion count, and day preview', (
    tester,
  ) async {
    final program = ProgramData(
      schemaVersion: 1,
      programName: 'Hybrid 4x',
      availableProfiles: const [
        ProfileSpec(key: 'gym', label: 'Commercial Gym'),
        ProfileSpec(key: 'calisthenics', label: 'Calisthenics'),
      ],
      weeks: const [
        WeekSpec(
          week: 1,
          days: [
            DaySpec(
              dayKey: 'upper1',
              label: 'Upper Body 1',
              profiles: {
                'gym': [
                  ExerciseSpec(
                    id: 'u1_g_0',
                    name: 'Incline DB Press',
                    workingSets: 2,
                    targetReps: '8-12',
                  ),
                ],
                'calisthenics': [
                  ExerciseSpec(
                    id: 'u1_c_0',
                    name: 'Ring Push-Up',
                    workingSets: 2,
                    targetReps: '8-12',
                  ),
                ],
              },
            ),
            DaySpec(
              dayKey: 'lower1',
              label: 'Lower Body 1',
              profiles: {
                'gym': [
                  ExerciseSpec(
                    id: 'l1_g_0',
                    name: 'Leg Press',
                    workingSets: 2,
                    targetReps: '8-10',
                  ),
                ],
                'calisthenics': [],
              },
            ),
          ],
        ),
      ],
    );

    final loggedUpper = SessionRecord(
      week: 1,
      dayKey: 'upper1',
      profile: 'calisthenics',
      date: '2026-01-05',
      updatedAt: DateTime.parse('2026-01-05T10:00:00Z'),
      exercises: const [
        ExerciseLog(
          exerciseName: 'Ring Push-Up',
          target: '2 x 8-12',
          loadText: 'BW',
          repsText: '10, 11',
          sets: [],
        ),
      ],
    );

    final controller = TrackerController(
      clientFactory: (settings) => FlexSplitApiClient(
        baseUrl: settings.apiBaseUrl,
        httpClient: MockClient((request) async {
          if (request.url.path.endsWith('/health')) {
            return http.Response(
              jsonEncode({
                'status': 'ok',
                'service': 'flex-split-backend',
                'version': '0.1.0',
                'server_time': '2026-01-05T10:00:00Z',
              }),
              200,
            );
          }
          if (request.url.path.endsWith('/program')) {
            return http.Response(jsonEncode(program.toJson()), 200);
          }
          return http.Response(
            jsonEncode({
              'merged_sessions': {'w1_upper1': loggedUpper.toJson()},
              'updated_on_server': [],
              'hook_executed': false,
            }),
            200,
          );
        }),
      ),
    );

    await controller.syncWithServer();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: ScheduleGridScreen(controller: controller)),
      ),
    );

    expect(find.text('Hybrid 4x'), findsOneWidget);
    expect(find.text('1 / 2 sessions completed'), findsOneWidget);
    expect(find.text('Up Next'), findsOneWidget);
    expect(find.text('Week 1 - Lower Body 1'), findsOneWidget);
    expect(find.text('Log Now'), findsOneWidget);
    expect(find.text('Commercial Gym'), findsOneWidget);
    expect(find.text('Calisthenics'), findsWidgets);
    expect(find.text('Pending'), findsWidgets);

    await tester.tap(find.text('Upper Body 1'));
    await tester.pumpAndSettle();
    expect(find.text('Week 1 - Upper Body 1'), findsOneWidget);
    expect(find.text('Save'), findsOneWidget);
    expect(find.text('Ring Push-Up'), findsOneWidget);
  });
}
