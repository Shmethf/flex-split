import 'package:flex_split/models/workout_models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('ProgramData round-trips JSON with dynamic profiles', () {
    final json = <String, dynamic>{
      'schema_version': 1,
      'program_name': 'Hybrid Split',
      'available_profiles': [
        {'key': 'gym', 'label': 'Commercial Gym'},
        {'key': 'calisthenics', 'label': 'Calisthenics'},
      ],
      'weeks': [
        {
          'week': 1,
          'days': [
            {
              'day_key': 'upper1',
              'label': 'Upper Body 1',
              'profiles': {
                'gym': [
                  {
                    'id': 'w1_upper1_gym_0',
                    'name': 'Incline Dumbbell Press',
                    'warmup_sets': '1-2',
                    'working_sets': 2,
                    'target_reps': '8-12',
                    'mode': null,
                    'target_rpe': '8-9',
                    'rest': '~2 MINS',
                    'sub1': 'Machine Press',
                    'sub2': 'Push-Up',
                    'notes': 'Control the eccentric.',
                  },
                ],
                'calisthenics': [
                  {
                    'id': 'w1_upper1_calisthenics_0',
                    'name': 'Ring Push-Up',
                    'warmup_sets': '1',
                    'working_sets': 2,
                    'target_reps': '8-12',
                    'mode': '3-1-1 tempo',
                    'target_rpe': '8-9',
                    'rest': '~2 MINS',
                    'sub1': 'Dip',
                    'sub2': 'Push-Up',
                    'notes': null,
                  },
                ],
              },
            },
          ],
        },
      ],
    };

    final program = ProgramData.fromJson(json);
    expect(program.availableProfiles.length, 2);
    expect(
      program.weeks.first.days.first.profiles.keys,
      containsAll(['gym', 'calisthenics']),
    );
    expect(ProgramData.fromJson(program.toJson()).programName, 'Hybrid Split');
  });

  test('SessionRecord round-trips profileOverride and sessionKey', () {
    final record = SessionRecord(
      week: 2,
      dayKey: 'lower1',
      profile: 'calisthenics',
      date: '2026-01-12',
      startTime: '19:00',
      updatedAt: DateTime.parse('2026-01-12T11:00:00Z'),
      sessionNotes: 'Solid session',
      exercises: const [
        ExerciseLog(
          exerciseName: 'Leg Press',
          profileOverride: 'gym',
          target: '2 x 8-10',
          mode: null,
          loadText: '120 kg',
          repsText: '10, 9',
          sets: [
            SetEntry(setNumber: 1, loadKg: 120.0, reps: 10, isDropSet: false),
            SetEntry(setNumber: 2, loadKg: 120.0, reps: 9, isDropSet: false),
          ],
          rpe: '8-9',
          notes: null,
        ),
      ],
    );

    expect(record.sessionKey, 'w2_lower1');
    final decoded = SessionRecord.fromJson(record.toJson());
    expect(decoded.profile, 'calisthenics');
    expect(decoded.exercises.first.profileOverride, 'gym');
    expect(decoded.exercises.first.sets.first.loadKg, 120.0);
  });
}
