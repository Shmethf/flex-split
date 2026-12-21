import 'package:flex_split/models/workout_models.dart';
import 'package:flex_split/services/local_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test(
    'persists settings, cached log, and pending sync keys offline',
    () async {
      final store = LocalWorkoutStore();

      const settings = ServerSettings(
        apiBaseUrl: 'http://10.0.0.2:8765/api',
        authToken: 'abc',
      );
      await store.saveSettings(settings);
      final loadedSettings = await store.loadSettings();
      expect(loadedSettings.apiBaseUrl, 'http://10.0.0.2:8765/api');
      expect(loadedSettings.authToken, 'abc');

      final session = SessionRecord(
        week: 1,
        dayKey: 'upper1',
        profile: 'calisthenics',
        date: '2026-01-05',
        updatedAt: DateTime.parse('2026-01-05T10:00:00Z'),
        exercises: const [],
      );
      await store.saveWorkoutLog(WorkoutLog.empty().withSession(session));
      final loadedLog = await store.loadWorkoutLog();
      expect(loadedLog.sessions['w1_upper1']?.profile, 'calisthenics');

      await store.savePendingSyncKeys({'w1_upper1', 'w1_lower1'});
      final pending = await store.loadPendingSyncKeys();
      expect(pending, {'w1_upper1', 'w1_lower1'});
    },
  );
}
