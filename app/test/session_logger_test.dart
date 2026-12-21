import 'dart:convert';

import 'package:flex_split/models/workout_models.dart';
import 'package:flex_split/screens/session_logger_screen.dart';
import 'package:flex_split/services/api_client.dart';
import 'package:flex_split/state/tracker_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

ProgramData _sampleProgram() {
  return const ProgramData(
    schemaVersion: 1,
    programName: 'Hybrid 4x',
    availableProfiles: [
      ProfileSpec(key: 'gym', label: 'Commercial Gym'),
      ProfileSpec(key: 'calisthenics', label: 'Calisthenics'),
    ],
    weeks: [
      WeekSpec(
        week: 1,
        days: [
          DaySpec(
            dayKey: 'upper1',
            label: 'Upper Body 1',
            profiles: {
              'gym': [
                ExerciseSpec(
                  id: 'w1_u1_g_0',
                  name: 'Incline DB Press',
                  workingSets: 2,
                  targetReps: '8-12',
                  targetRpe: '8-9',
                  sub1: 'Machine Press',
                  notes: 'Control the eccentric.',
                ),
              ],
              'calisthenics': [
                ExerciseSpec(
                  id: 'w1_u1_c_0',
                  name: 'Ring Push-Up',
                  workingSets: 2,
                  targetReps: '8-12',
                  mode: '3-1-1 tempo',
                  targetRpe: '8-9',
                ),
              ],
            },
          ),
        ],
      ),
      WeekSpec(
        week: 2,
        days: [
          DaySpec(
            dayKey: 'upper1',
            label: 'Upper Body 1',
            profiles: {
              'gym': [
                ExerciseSpec(
                  id: 'w2_u1_g_0',
                  name: 'Incline DB Press',
                  workingSets: 2,
                  targetReps: '8-12',
                  targetRpe: '8-9',
                ),
              ],
              'calisthenics': [
                ExerciseSpec(
                  id: 'w2_u1_c_0',
                  name: 'Ring Push-Up',
                  workingSets: 2,
                  targetReps: '8-12',
                ),
              ],
            },
          ),
        ],
      ),
    ],
  );
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('parseSetEntries extracts numeric load, reps, and drop set flag', () {
    final normal = parseSetEntries('10 kg/cable', '10, 12');
    expect(normal.length, 2);
    expect(normal[0].loadKg, 10.0);
    expect(normal[0].reps, 10);
    expect(normal[1].reps, 12);

    final bwDrop = parseSetEntries('BW', '11 + unlogged drop');
    expect(bwDrop.length, 2);
    expect(bwDrop[0].loadKg, isNull);
    expect(bwDrop[0].reps, 11);
    expect(bwDrop[1].isDropSet, isTrue);
  });

  testWidgets('switches profile on pending day, shows prev week, and saves', (
    tester,
  ) async {
    final program = _sampleProgram();
    final week1Session = SessionRecord(
      week: 1,
      dayKey: 'upper1',
      profile: 'gym',
      date: '2026-01-05',
      updatedAt: DateTime.parse('2026-01-05T10:00:00Z'),
      exercises: const [
        ExerciseLog(
          exerciseName: 'Incline DB Press',
          target: '2 x 8-12',
          loadText: '20 kg',
          repsText: '10, 9',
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
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          final clientSessions = Map<String, dynamic>.from(
            body['client_sessions'] as Map<String, dynamic>,
          );
          clientSessions['w1_upper1'] ??= week1Session.toJson();
          return http.Response(
            jsonEncode({
              'merged_sessions': clientSessions,
              'updated_on_server': clientSessions.keys.toList(),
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
        home: SessionLoggerScreen(
          controller: controller,
          program: program,
          week: 2,
          day: program.weeks[1].days[0],
        ),
      ),
    );

    expect(find.text('Incline DB Press'), findsOneWidget);
    expect(find.text('Prev (W1): 10, 9 @ 20 kg'), findsOneWidget);

    await tester.tap(find.text('Calisthenics'));
    await tester.pumpAndSettle();
    expect(find.text('Ring Push-Up'), findsOneWidget);

    final loadField = find.widgetWithText(TextField, 'Load');
    final repsField = find.widgetWithText(TextField, 'Reps');
    await tester.enterText(loadField, 'BW');
    await tester.enterText(repsField, '12, 11');

    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    final saved = controller.workoutLog.sessions['w2_upper1'];
    expect(saved, isNotNull);
    expect(saved!.profile, 'calisthenics');
    expect(saved.exercises.first.repsText, '12, 11');
  });
}
