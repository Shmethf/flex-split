import 'package:flex_split/main.dart';
import 'package:flex_split/state/tracker_controller.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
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
}
