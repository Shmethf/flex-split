import 'package:flex_split/main.dart';
import 'package:flex_split/state/tracker_controller.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('FlexSplitApp renders shell navigation and title', (
    tester,
  ) async {
    final controller = TrackerController();
    await tester.pumpWidget(FlexSplitApp(controller: controller));

    expect(find.text('FlexSplit'), findsOneWidget);
    expect(find.text('Schedule'), findsOneWidget);
    expect(find.text('Progress'), findsOneWidget);
    expect(find.text('No program loaded yet'), findsOneWidget);
  });

  testWidgets('closes SettingsDialog on Escape without focusing a field', (
    tester,
  ) async {
    final controller = TrackerController();
    await tester.pumpWidget(FlexSplitApp(controller: controller));

    await tester.tap(find.byTooltip('Server settings'));
    await tester.pumpAndSettle();
    expect(find.text('Server Settings'), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('Server Settings'), findsNothing);
  });
}
