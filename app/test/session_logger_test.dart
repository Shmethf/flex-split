import 'dart:convert';

import 'package:flex_split/models/workout_models.dart';
import 'package:flex_split/screens/session_logger_screen.dart';
import 'package:flex_split/services/api_client.dart';
import 'package:flex_split/state/tracker_controller.dart';
import 'package:flutter/services.dart';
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
    expect(find.text('Prev (W1): 10, 9 @ 20 kg (tap to fill)'), findsOneWidget);

    await tester.tap(find.text('Prev (W1): 10, 9 @ 20 kg (tap to fill)'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<TextField>(find.byKey(const Key('set_0_load')))
          .controller
          ?.text,
      '20 kg',
    );
    expect(
      tester
          .widget<TextField>(find.byKey(const Key('set_1_load')))
          .controller
          ?.text,
      '',
    );
    expect(
      tester
          .widget<TextField>(find.byKey(const Key('set_1_load')))
          .decoration
          ?.hintText,
      '20 kg',
    );

    await tester.tap(find.text('90s'));
    await tester.pump();
    expect(find.text('01:30'), findsOneWidget);
    await tester.tap(find.text('Stop'));
    await tester.pump();
    expect(find.text('Rest Timer'), findsOneWidget);

    await tester.tap(find.text('Calisthenics'));
    await tester.pumpAndSettle();
    expect(find.text('Ring Push-Up'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('set_0_load')), 'BW');
    await tester.enterText(find.byKey(const Key('set_0_reps')), '12');
    await tester.enterText(find.byKey(const Key('set_1_reps')), '11');

    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    final saved = controller.workoutLog.sessions['w2_upper1'];
    expect(saved, isNotNull);
    expect(saved!.profile, 'calisthenics');
    expect(saved.exercises.first.loadText, 'BW');
    expect(saved.exercises.first.repsText, '12, 11');
  });

  test('formatRestDuration formats minutes and seconds', () {
    expect(formatRestDuration(90), '01:30');
    expect(formatRestDuration(125), '02:05');
    expect(formatRestDuration(0), '00:00');
  });

  testWidgets('blocks save on invalid date and closes Add dialog on Escape', (
    tester,
  ) async {
    final program = _sampleProgram();
    final controller = TrackerController();

    await tester.pumpWidget(
      MaterialApp(
        home: SessionLoggerScreen(
          controller: controller,
          program: program,
          week: 1,
          day: program.weeks[0].days[0],
        ),
      ),
    );

    final dateField = find.widgetWithText(TextField, 'Date');
    await tester.enterText(dateField, '');
    await tester.tap(find.text('Save'));
    await tester.pump();
    expect(find.text('Please enter a valid date (YYYY-MM-DD)'), findsOneWidget);
    expect(controller.workoutLog.sessions['w1_upper1'], isNull);

    await tester.scrollUntilVisible(
      find.text('Add Exercise'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Add Exercise'));
    await tester.pumpAndSettle();
    expect(find.text('Exercise name'), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('Exercise name'), findsNothing);

    await tester.scrollUntilVisible(
      find.text('Swap'),
      -200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Swap'));
    await tester.pumpAndSettle();
    expect(find.text('Swap Exercise'), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('Swap Exercise'), findsNothing);
  });

  test(
    'adjustLoadText increments, decrements, clamps, and preserves units',
    () {
      expect(adjustLoadText('20 kg', 2.5), '22.5 kg');
      expect(adjustLoadText('10 kg/cable', -2.5), '7.5 kg/cable');
      expect(adjustLoadText('1 kg', -2.5), '0 kg');
      expect(adjustLoadText('BW', 2.5), 'BW');
      expect(adjustLoadText('', 2.5), '');
    },
  );

  testWidgets('prompts before discarding unsaved changes on back', (
    tester,
  ) async {
    final program = _sampleProgram();
    final controller = TrackerController();

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => SessionLoggerScreen(
                        controller: controller,
                        program: program,
                        week: 1,
                        day: program.weeks[0].days[0],
                      ),
                    ),
                  );
                },
                child: const Text('Open Logger'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open Logger'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('set_0_load')), '20 kg');
    await tester.ensureVisible(find.text('+2.5 kg'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('+2.5 kg'));
    await tester.pump();
    expect(
      tester
          .widget<TextField>(find.byKey(const Key('set_0_load')))
          .controller
          ?.text,
      '22.5 kg',
    );

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Discard unsaved changes?'), findsOneWidget);

    await tester.tap(find.text('Keep Editing'));
    await tester.pumpAndSettle();
    expect(find.text('Incline DB Press'), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Discard'));
    await tester.pumpAndSettle();
    expect(find.text('Open Logger'), findsOneWidget);
  });

  testWidgets('clears existing session after confirmation', (tester) async {
    final program = _sampleProgram();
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
            return http.Response(jsonEncode(program.toJson()), 200);
          }
          if (request.method == 'DELETE') {
            return http.Response(
              jsonEncode({'deleted': true, 'session_key': 'w1_upper1'}),
              200,
            );
          }
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          final clientSessions = Map<String, dynamic>.from(
            body['client_sessions'] as Map<String, dynamic>,
          );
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

    await controller.saveSession(
      SessionRecord(
        week: 1,
        dayKey: 'upper1',
        profile: 'gym',
        date: '2026-01-05',
        updatedAt: DateTime.parse('2026-01-05T10:00:00Z'),
        exercises: const [
          ExerciseLog(
            exerciseName: 'Incline DB Press',
            loadText: '20 kg',
            repsText: '10, 10',
            sets: [],
          ),
        ],
      ),
    );
    expect(controller.workoutLog.sessions.containsKey('w1_upper1'), isTrue);

    await tester.pumpWidget(
      MaterialApp(
        home: SessionLoggerScreen(
          controller: controller,
          program: program,
          week: 1,
          day: program.weeks[0].days[0],
        ),
      ),
    );

    await tester.tap(find.byTooltip('Clear session'));
    await tester.pumpAndSettle();
    expect(find.text('Clear this logged session?'), findsOneWidget);

    await tester.tap(find.text('Clear'));
    await tester.pumpAndSettle();
    expect(controller.workoutLog.sessions.containsKey('w1_upper1'), isFalse);
  });

  testWidgets('closes SessionLoggerScreen on Escape and honors unsaved guard', (
    tester,
  ) async {
    final program = _sampleProgram();
    final controller = TrackerController();

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => SessionLoggerScreen(
                        controller: controller,
                        program: program,
                        week: 1,
                        day: program.weeks[0].days[0],
                      ),
                    ),
                  );
                },
                child: const Text('Open Logger'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open Logger'));
    await tester.pumpAndSettle();
    expect(find.text('Incline DB Press'), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('Open Logger'), findsOneWidget);

    await tester.tap(find.text('Open Logger'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('set_0_load')), '20 kg');
    await tester.pump();

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('Discard unsaved changes?'), findsOneWidget);

    await tester.tap(find.text('Discard'));
    await tester.pumpAndSettle();
    expect(find.text('Open Logger'), findsOneWidget);
  });

  testWidgets('shows New PR callout in snackbar when beating previous best', (
    tester,
  ) async {
    final program = _sampleProgram();
    final controller = TrackerController(
      clientFactory: (settings) => FlexSplitApiClient(
        baseUrl: settings.apiBaseUrl,
        httpClient: MockClient((request) async {
          if (request.url.path.endsWith('/health')) {
            return http.Response(
              jsonEncode({
                'status': 'ok',
                'service': 'flex-split-backend',
                'version': '1.1.0',
                'server_time': '2026-01-12T10:00:00Z',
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

    await controller.saveSession(
      SessionRecord(
        week: 1,
        dayKey: 'upper1',
        profile: 'gym',
        date: '2026-01-05',
        updatedAt: DateTime.parse('2026-01-05T10:00:00Z'),
        exercises: const [
          ExerciseLog(
            exerciseName: 'Incline DB Press',
            loadText: '20 kg',
            repsText: '10, 10',
            sets: [
              SetEntry(setNumber: 1, loadKg: 20.0, reps: 10, isDropSet: false),
              SetEntry(setNumber: 2, loadKg: 20.0, reps: 10, isDropSet: false),
            ],
          ),
        ],
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => SessionLoggerScreen(
                        controller: controller,
                        program: program,
                        week: 2,
                        day: program.weeks[1].days[0],
                      ),
                    ),
                  );
                },
                child: const Text('Open Logger'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open Logger'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('set_0_load')), '25 kg');
    await tester.enterText(find.byKey(const Key('set_0_reps')), '10');
    await tester.enterText(find.byKey(const Key('set_1_reps')), '10');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(find.textContaining('New PR: Incline DB Press'), findsOneWidget);
  });

  test('parseSetEntries handles multi-load comma-separated sets', () {
    final multi = parseSetEntries('5, 7.5', '15, 17');
    expect(multi.length, 2);
    expect(multi[0].loadKg, 5.0);
    expect(multi[0].reps, 15);
    expect(multi[1].loadKg, 7.5);
    expect(multi[1].reps, 17);
  });

  testWidgets(
    'logs separate multi-load set rows, inherits load, and shows expected reps hint',
    (tester) async {
      final program = _sampleProgram();
      final controller = TrackerController();

      await tester.pumpWidget(
        MaterialApp(
          home: SessionLoggerScreen(
            controller: controller,
            program: program,
            week: 1,
            day: program.weeks[0].days[0],
          ),
        ),
      );

      // Empty load fields with no history show blank hints.
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('set_0_load')))
            .decoration
            ?.hintText,
        isNull,
      );
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('set_1_load')))
            .decoration
            ?.hintText,
        isNull,
      );

      // Empty reps fields show expected reps hint from program spec.
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('set_0_reps')))
            .decoration
            ?.hintText,
        '8-12',
      );
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('set_1_reps')))
            .decoration
            ?.hintText,
        '8-12',
      );

      // Typing set 1 load updates set 2 inherited load hint.
      await tester.enterText(find.byKey(const Key('set_0_load')), '5');
      await tester.pump();
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('set_1_load')))
            .decoration
            ?.hintText,
        '5',
      );

      // Add a 3rd set then remove it.
      await tester.ensureVisible(find.text('Add Set'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add Set'));
      await tester.pump();
      expect(find.byKey(const Key('set_2_load')), findsOneWidget);
      await tester.ensureVisible(find.byKey(const Key('set_2_remove')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('set_2_remove')));
      await tester.pump();
      expect(find.byKey(const Key('set_2_load')), findsNothing);

      // Log 5 x 15 and 7.5 x 17 on separate rows.
      await tester.enterText(find.byKey(const Key('set_0_reps')), '15');
      await tester.enterText(find.byKey(const Key('set_1_load')), '7.5');
      await tester.enterText(find.byKey(const Key('set_1_reps')), '17');

      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      final saved = controller.workoutLog.sessions['w1_upper1'];
      expect(saved, isNotNull);
      final ex = saved!.exercises.first;
      expect(ex.loadText, '5, 7.5');
      expect(ex.repsText, '15, 17');
      expect(ex.sets.length, 2);
      expect(ex.sets[0].loadKg, 5.0);
      expect(ex.sets[0].reps, 15);
      expect(ex.sets[1].loadKg, 7.5);
      expect(ex.sets[1].reps, 17);

      // Reopening the session populates each set on its own row.
      await tester.pumpWidget(
        MaterialApp(
          key: UniqueKey(),
          home: SessionLoggerScreen(
            controller: controller,
            program: program,
            week: 1,
            day: program.weeks[0].days[0],
          ),
        ),
      );
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('set_0_load')))
            .controller
            ?.text,
        '5',
      );
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('set_0_reps')))
            .controller
            ?.text,
        '15',
      );
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('set_1_load')))
            .controller
            ?.text,
        '7.5',
      );
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('set_1_reps')))
            .controller
            ?.text,
        '17',
      );
    },
  );

  testWidgets(
    'shows previous session recorded loads as per-set hints and falls back across days',
    (tester) async {
      final program = _sampleProgram();
      final controller = TrackerController();

      // Save week 1 with multi-load sets 5 and 7.5.
      await controller.saveSession(
        SessionRecord(
          week: 1,
          dayKey: 'upper1',
          profile: 'gym',
          date: '2026-01-05',
          updatedAt: DateTime.parse('2026-01-05T10:00:00Z'),
          exercises: const [
            ExerciseLog(
              exerciseName: 'Incline DB Press',
              loadText: '5, 7.5',
              repsText: '15, 17',
              sets: [
                SetEntry(setNumber: 1, loadKg: 5.0, reps: 15, isDropSet: false),
                SetEntry(setNumber: 2, loadKg: 7.5, reps: 17, isDropSet: false),
              ],
            ),
          ],
        ),
      );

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

      expect(
        tester
            .widget<TextField>(find.byKey(const Key('set_0_load')))
            .decoration
            ?.hintText,
        '5',
      );
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('set_1_load')))
            .decoration
            ?.hintText,
        '7.5',
      );

      // Typing into set 1 overrides set 2 hint with current session load.
      await tester.enterText(find.byKey(const Key('set_0_load')), '6');
      await tester.pump();
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('set_1_load')))
            .decoration
            ?.hintText,
        '6',
      );

      // Fallback across days when same dayKey has no prior log.
      final crossDayController = TrackerController();
      await crossDayController.saveSession(
        SessionRecord(
          week: 1,
          dayKey: 'other_day',
          profile: 'gym',
          date: '2026-01-03',
          updatedAt: DateTime.parse('2026-01-03T10:00:00Z'),
          exercises: const [
            ExerciseLog(
              exerciseName: 'Incline DB Press',
              loadText: '12.5 kg',
              repsText: '10, 9',
              sets: [],
            ),
          ],
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          key: UniqueKey(),
          home: SessionLoggerScreen(
            controller: crossDayController,
            program: program,
            week: 1,
            day: program.weeks[0].days[0],
          ),
        ),
      );

      expect(
        tester
            .widget<TextField>(find.byKey(const Key('set_0_load')))
            .decoration
            ?.hintText,
        '12.5 kg',
      );
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('set_1_load')))
            .decoration
            ?.hintText,
        '12.5 kg',
      );
    },
  );

  testWidgets(
    'Save keeps session logger open while Save & Close persists and pops',
    (tester) async {
      final program = _sampleProgram();
      final controller = TrackerController();

      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => SessionLoggerScreen(
                          controller: controller,
                          program: program,
                          week: 1,
                          day: program.weeks[0].days[0],
                        ),
                      ),
                    );
                  },
                  child: const Text('Open Logger'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Logger'));
      await tester.pumpAndSettle();

      // Save first set without closing.
      await tester.enterText(find.byKey(const Key('set_0_load')), '10');
      await tester.enterText(find.byKey(const Key('set_0_reps')), '12');
      await tester.tap(find.byKey(const Key('appbar_save')));
      await tester.pumpAndSettle();

      // Logger stays open and session is persisted.
      expect(find.text('Incline DB Press'), findsOneWidget);
      expect(find.text('Open Logger'), findsNothing);
      final afterFirstSave = controller.workoutLog.sessions['w1_upper1'];
      expect(afterFirstSave, isNotNull);
      expect(afterFirstSave!.exercises.first.loadText, '10');
      expect(afterFirstSave.exercises.first.repsText, '12');

      // Log second set and tap Save & Close.
      await tester.enterText(find.byKey(const Key('set_1_load')), '12.5');
      await tester.enterText(find.byKey(const Key('set_1_reps')), '10');
      await tester.tap(find.byKey(const Key('appbar_save_close')));
      await tester.pumpAndSettle();

      // Logger pops back and updated session is saved.
      expect(find.text('Open Logger'), findsOneWidget);
      final afterSecondSave = controller.workoutLog.sessions['w1_upper1'];
      expect(afterSecondSave, isNotNull);
      expect(afterSecondSave!.exercises.first.loadText, '10, 12.5');
      expect(afterSecondSave.exercises.first.repsText, '12, 10');
    },
  );
}
