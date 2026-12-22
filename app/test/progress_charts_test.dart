import 'dart:convert';

import 'package:flex_split/models/workout_models.dart';
import 'package:flex_split/screens/progress_charts_screen.dart';
import 'package:flex_split/services/api_client.dart';
import 'package:flex_split/state/tracker_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

WorkoutLog _sampleLog() {
  return WorkoutLog(
    schemaVersion: 1,
    sessions: {
      'w2_upper1': SessionRecord(
        week: 2,
        dayKey: 'upper1',
        profile: 'gym',
        date: '2026-01-12',
        updatedAt: DateTime.parse('2026-01-12T10:00:00Z'),
        exercises: const [
          ExerciseLog(
            exerciseName: 'Cable Row',
            profileOverride: 'calisthenics',
            target: '2 x 10-12',
            loadText: '50 kg',
            repsText: '12, 10',
            sets: [
              SetEntry(setNumber: 1, loadKg: 50.0, reps: 12, isDropSet: false),
              SetEntry(setNumber: 2, loadKg: 50.0, reps: 10, isDropSet: false),
            ],
            rpe: '9',
          ),
        ],
      ),
      'w1_upper1': SessionRecord(
        week: 1,
        dayKey: 'upper1',
        profile: 'gym',
        date: '2026-01-05',
        updatedAt: DateTime.parse('2026-01-05T10:00:00Z'),
        exercises: const [
          ExerciseLog(
            exerciseName: 'Cable Row',
            target: '2 x 10-12',
            loadText: '45 kg',
            repsText: '10, 10',
            sets: [
              SetEntry(setNumber: 1, loadKg: 45.0, reps: 10, isDropSet: false),
              SetEntry(setNumber: 2, loadKg: 45.0, reps: 10, isDropSet: false),
            ],
            rpe: '8',
          ),
        ],
      ),
    },
  );
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('extractExerciseSeries sorts by week and respects profileOverride', () {
    final series = extractExerciseSeries(_sampleLog());
    final rowPoints = series['Cable Row']!;

    expect(rowPoints.length, 2);
    expect(rowPoints[0].week, 1);
    expect(rowPoints[0].topLoadKg, 45.0);
    expect(rowPoints[0].estimated1RmKg, closeTo(60.0, 0.01));
    expect(rowPoints[0].totalVolumeKg, closeTo(900.0, 0.01));
    expect(rowPoints[0].totalReps, 20);
    expect(rowPoints[0].profile, 'gym');
    expect(rowPoints[0].isPr, isFalse);

    expect(rowPoints[1].week, 2);
    expect(rowPoints[1].topLoadKg, 50.0);
    expect(rowPoints[1].estimated1RmKg, closeTo(70.0, 0.01));
    expect(rowPoints[1].totalVolumeKg, closeTo(1100.0, 0.01));
    expect(rowPoints[1].totalReps, 22);
    expect(rowPoints[1].profile, 'calisthenics');
    expect(rowPoints[1].isPr, isTrue);
  });

  test('estimateRepMaxFrom1Rm computes inverse Epley estimates', () {
    expect(estimateRepMaxFrom1Rm(70.0, 1), closeTo(70.0, 0.01));
    expect(estimateRepMaxFrom1Rm(70.0, 3), closeTo(63.64, 0.02));
    expect(estimateRepMaxFrom1Rm(70.0, 5), closeTo(60.0, 0.01));
    expect(estimateRepMaxFrom1Rm(null, 3), isNull);
    expect(estimateRepMaxFrom1Rm(0, 3), isNull);
    expect(estimateRepMaxFrom1Rm(70.0, 0), isNull);
  });

  test('computeTrainingOverview calculates completion, streak, and split', () {
    const program = ProgramData(
      schemaVersion: 1,
      programName: 'Hybrid 4x',
      availableProfiles: [ProfileSpec(key: 'gym', label: 'Commercial Gym')],
      weeks: [
        WeekSpec(
          week: 1,
          days: [
            DaySpec(dayKey: 'upper1', label: 'Upper 1', profiles: {}),
            DaySpec(dayKey: 'lower1', label: 'Lower 1', profiles: {}),
          ],
        ),
        WeekSpec(
          week: 2,
          days: [
            DaySpec(dayKey: 'upper1', label: 'Upper 1', profiles: {}),
            DaySpec(dayKey: 'lower1', label: 'Lower 1', profiles: {}),
          ],
        ),
      ],
    );

    final stats = computeTrainingOverview(_sampleLog(), program);
    expect(stats.sessionsLogged, 2);
    expect(stats.totalPlannedSessions, 4);
    expect(stats.completionPercent, 50);
    expect(stats.activeWeeksStreak, 2);
    expect(stats.profileCounts['gym'], 2);
    expect(stats.profilePercentages['gym'], 100);

    final gappedLog = WorkoutLog(
      schemaVersion: 1,
      sessions: {
        'w1_upper1': _sampleLog().sessions['w1_upper1']!,
        'w3_upper1': _sampleLog().sessions['w2_upper1']!.copyWith(week: 3),
      },
    );
    expect(computeTrainingOverview(gappedLog, program).activeWeeksStreak, 1);
  });

  test('detectNewPrExercises catches weighted and bodyweight PRs only', () {
    final existing = _sampleLog();
    final weightedPr = SessionRecord(
      week: 3,
      dayKey: 'upper1',
      profile: 'gym',
      date: '2026-01-19',
      updatedAt: DateTime.parse('2026-01-19T10:00:00Z'),
      exercises: const [
        ExerciseLog(
          exerciseName: 'Cable Row',
          loadText: '55 kg',
          repsText: '10',
          sets: [
            SetEntry(setNumber: 1, loadKg: 55.0, reps: 10, isDropSet: false),
          ],
        ),
        ExerciseLog(
          exerciseName: 'Brand New Lift',
          loadText: '40 kg',
          repsText: '10',
          sets: [
            SetEntry(setNumber: 1, loadKg: 40.0, reps: 10, isDropSet: false),
          ],
        ),
      ],
    );
    expect(detectNewPrExercises(existing, weightedPr), ['Cable Row']);

    final selfEdit = existing.sessions['w1_upper1']!;
    expect(detectNewPrExercises(existing, selfEdit), isEmpty);

    final bwLog = WorkoutLog(
      schemaVersion: 1,
      sessions: {
        'w1_upper1': SessionRecord(
          week: 1,
          dayKey: 'upper1',
          profile: 'calisthenics',
          date: '2026-01-05',
          updatedAt: DateTime.parse('2026-01-05T10:00:00Z'),
          exercises: const [
            ExerciseLog(
              exerciseName: 'Bodyweight Dip',
              loadText: 'BW',
              repsText: '10, 9',
              sets: [
                SetEntry(
                  setNumber: 1,
                  loadKg: null,
                  reps: 10,
                  isDropSet: false,
                ),
                SetEntry(setNumber: 2, loadKg: null, reps: 9, isDropSet: false),
              ],
            ),
          ],
        ),
      },
    );
    final bwPr = SessionRecord(
      week: 2,
      dayKey: 'upper1',
      profile: 'calisthenics',
      date: '2026-01-12',
      updatedAt: DateTime.parse('2026-01-12T10:00:00Z'),
      exercises: const [
        ExerciseLog(
          exerciseName: 'Bodyweight Dip',
          loadText: 'BW',
          repsText: '12, 10',
          sets: [
            SetEntry(setNumber: 1, loadKg: null, reps: 12, isDropSet: false),
            SetEntry(setNumber: 2, loadKg: null, reps: 10, isDropSet: false),
          ],
        ),
      ],
    );
    expect(detectNewPrExercises(bwLog, bwPr), ['Bodyweight Dip']);
  });

  testWidgets('shows empty state when no sessions are logged', (tester) async {
    final controller = TrackerController();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: ProgressChartsScreen(controller: controller)),
      ),
    );
    expect(find.text('No workouts logged yet'), findsOneWidget);
  });

  testWidgets('renders chart, switches metric, and lists history', (
    tester,
  ) async {
    final log = _sampleLog();
    final program = const ProgramData(
      schemaVersion: 1,
      programName: 'Hybrid 4x',
      availableProfiles: [
        ProfileSpec(key: 'gym', label: 'Commercial Gym'),
        ProfileSpec(key: 'calisthenics', label: 'Calisthenics'),
      ],
      weeks: [],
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
                'server_time': '2026-01-12T10:00:00Z',
              }),
              200,
            );
          }
          if (request.url.path.endsWith('/program')) {
            return http.Response(jsonEncode(program.toJson()), 200);
          }
          return http.Response(
            jsonEncode({
              'merged_sessions': log.toJson()['sessions'],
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
        home: Scaffold(body: ProgressChartsScreen(controller: controller)),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Training Overview'), findsOneWidget);
    expect(
      find.text('2 sessions logged  |  1 exercises tracked'),
      findsOneWidget,
    );
    expect(find.text('2w streak'), findsOneWidget);
    expect(find.text('Est. 1RM (kg)'), findsNothing);
    expect(find.text('Best Load'), findsOneWidget);
    expect(find.text('50 kg'), findsOneWidget);
    expect(find.text('Est. 1RM'), findsOneWidget);
    expect(find.text('70 kg'), findsOneWidget);
    expect(find.text('Est. 3RM'), findsOneWidget);
    expect(find.text('63.6 kg'), findsOneWidget);
    expect(find.text('Est. 5RM'), findsOneWidget);
    expect(find.text('60 kg'), findsOneWidget);
    expect(find.text('Best Volume'), findsOneWidget);
    expect(find.text('1100 kg'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('History: Cable Row'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('History: Cable Row'), findsOneWidget);
    expect(find.text('PR'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Volume (kg)'),
      -200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Volume (kg)'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Total Reps'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('12, 10 @ 50 kg (RPE 9)'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('12, 10 @ 50 kg (RPE 9)'), findsOneWidget);
  });

  testWidgets('auto-switches to Total Reps for bodyweight-only exercise', (
    tester,
  ) async {
    final bwLog = WorkoutLog(
      schemaVersion: 1,
      sessions: {
        'w1_upper1': SessionRecord(
          week: 1,
          dayKey: 'upper1',
          profile: 'calisthenics',
          date: '2026-01-05',
          updatedAt: DateTime.parse('2026-01-05T10:00:00Z'),
          exercises: const [
            ExerciseLog(
              exerciseName: 'Bodyweight Dip',
              target: '2 x 8-12',
              loadText: 'BW',
              repsText: '10, 9',
              sets: [
                SetEntry(
                  setNumber: 1,
                  loadKg: null,
                  reps: 10,
                  isDropSet: false,
                ),
                SetEntry(setNumber: 2, loadKg: null, reps: 9, isDropSet: false),
              ],
            ),
          ],
        ),
      },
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
                'version': '1.0.0',
                'server_time': '2026-01-05T10:00:00Z',
              }),
              200,
            );
          }
          if (request.url.path.endsWith('/program')) {
            return http.Response(
              jsonEncode(
                const ProgramData(
                  schemaVersion: 1,
                  programName: 'Cali',
                  availableProfiles: [
                    ProfileSpec(key: 'calisthenics', label: 'Calisthenics'),
                  ],
                  weeks: [],
                ).toJson(),
              ),
              200,
            );
          }
          return http.Response(
            jsonEncode({
              'merged_sessions': bwLog.toJson()['sessions'],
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
        home: Scaffold(body: ProgressChartsScreen(controller: controller)),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Est. 1RM'), findsNothing);
    expect(find.text('Best Reps'), findsOneWidget);
    expect(
      find.text(
        'No numeric load logged yet. Switch to Total Reps for bodyweight movements.',
      ),
      findsNothing,
    );
    await tester.scrollUntilVisible(
      find.text('10, 9 @ BW'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('10, 9 @ BW'), findsOneWidget);
  });
}
