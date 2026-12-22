import 'dart:convert';

import 'package:flex_split/models/workout_models.dart';
import 'package:flex_split/screens/program_editor_screen.dart';
import 'package:flex_split/services/api_client.dart';
import 'package:flex_split/state/tracker_controller.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('edits program, adds profile, duplicates week, and saves', (
    tester,
  ) async {
    var putCalls = 0;
    const starter = ProgramData(
      schemaVersion: 1,
      programName: 'Starter',
      availableProfiles: [ProfileSpec(key: 'gym', label: 'Gym')],
      weeks: [
        WeekSpec(
          week: 1,
          days: [
            DaySpec(dayKey: 'upper1', label: 'Upper 1', profiles: {'gym': []}),
          ],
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
                'version': '1.1.0',
                'server_time': '2026-01-05T10:00:00Z',
              }),
              200,
            );
          }
          if (request.method == 'GET' &&
              request.url.path.endsWith('/program')) {
            return http.Response(jsonEncode(starter.toJson()), 200);
          }
          if (request.method == 'PUT' &&
              request.url.path.endsWith('/program')) {
            putCalls++;
            return http.Response(request.body, 200);
          }
          return http.Response(
            jsonEncode({
              'merged_sessions': {},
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
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) =>
                          ProgramEditorScreen(controller: controller),
                    ),
                  );
                },
                child: const Text('Open Editor'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open Editor'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextField, 'Program Name'),
      'Hybrid 4x',
    );
    await tester.tap(find.text('Add Profile'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'Profile label (e.g. Calisthenics)'),
      'Calisthenics',
    );
    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Duplicate Week'));
    await tester.pumpAndSettle();
    expect(find.text('W2'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Add Exercise'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.text('Add Exercise'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add Exercise'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'Exercise Name'),
      'Ring Dip',
    );
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Save'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Ring Dip'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();

    expect(putCalls, 1);
    expect(controller.program?.programName, 'Hybrid 4x');
    expect(controller.program?.availableProfiles.length, 2);
    expect(controller.program?.weeks.length, 2);
    expect(
      controller.program?.weeks[1].days[0].profiles['calisthenics']?.first.name,
      'Ring Dip',
    );
  });

  testWidgets('JSON import dialog loads valid JSON and closes on Escape', (
    tester,
  ) async {
    final controller = TrackerController();
    await tester.pumpWidget(
      MaterialApp(home: ProgramEditorScreen(controller: controller)),
    );

    await tester.tap(find.byTooltip('Import / Export JSON'));
    await tester.pumpAndSettle();
    expect(find.text('Import / Export Program JSON'), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('Import / Export Program JSON'), findsNothing);

    await tester.tap(find.byTooltip('Import / Export JSON'));
    await tester.pumpAndSettle();
    final jsonField = find.descendant(
      of: find.byType(AlertDialog),
      matching: find.byType(TextField),
    );
    await tester.enterText(
      jsonField,
      jsonEncode({
        'schema_version': 1,
        'program_name': 'Imported Block',
        'available_profiles': [
          {'key': 'home', 'label': 'Home'},
        ],
        'weeks': [
          {
            'week': 1,
            'days': [
              {'day_key': 'full', 'label': 'Full Body', 'profiles': {}},
            ],
          },
        ],
      }),
    );
    await tester.tap(find.text('Apply JSON'));
    await tester.pumpAndSettle();

    expect(
      tester
          .widget<TextField>(find.widgetWithText(TextField, 'Program Name'))
          .controller
          ?.text,
      'Imported Block',
    );
    expect(find.text('Full Body'), findsOneWidget);
  });
}
