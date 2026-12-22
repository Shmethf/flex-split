class ProgramData {
  const ProgramData({
    required this.schemaVersion,
    required this.programName,
    required this.availableProfiles,
    required this.weeks,
  });

  final int schemaVersion;
  final String programName;
  final List<ProfileSpec> availableProfiles;
  final List<WeekSpec> weeks;

  factory ProgramData.fromJson(Map<String, dynamic> json) {
    return ProgramData(
      schemaVersion: (json['schema_version'] as num?)?.toInt() ?? 1,
      programName: json['program_name'] as String? ?? 'Training Program',
      availableProfiles: (json['available_profiles'] as List<dynamic>? ?? [])
          .map((e) => ProfileSpec.fromJson(e as Map<String, dynamic>))
          .toList(),
      weeks: (json['weeks'] as List<dynamic>? ?? [])
          .map((e) => WeekSpec.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'schema_version': schemaVersion,
      'program_name': programName,
      'available_profiles': availableProfiles.map((p) => p.toJson()).toList(),
      'weeks': weeks.map((w) => w.toJson()).toList(),
    };
  }
}

class ProfileSpec {
  const ProfileSpec({required this.key, required this.label});

  final String key;
  final String label;

  factory ProfileSpec.fromJson(Map<String, dynamic> json) {
    return ProfileSpec(
      key: json['key'] as String,
      label: json['label'] as String,
    );
  }

  Map<String, dynamic> toJson() => {'key': key, 'label': label};
}

class WeekSpec {
  const WeekSpec({required this.week, required this.days});

  final int week;
  final List<DaySpec> days;

  factory WeekSpec.fromJson(Map<String, dynamic> json) {
    return WeekSpec(
      week: (json['week'] as num).toInt(),
      days: (json['days'] as List<dynamic>? ?? [])
          .map((e) => DaySpec.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }

  Map<String, dynamic> toJson() => {
    'week': week,
    'days': days.map((d) => d.toJson()).toList(),
  };
}

class DaySpec {
  const DaySpec({
    required this.dayKey,
    required this.label,
    required this.profiles,
  });

  final String dayKey;
  final String label;
  final Map<String, List<ExerciseSpec>> profiles;

  factory DaySpec.fromJson(Map<String, dynamic> json) {
    final rawProfiles = json['profiles'] as Map<String, dynamic>? ?? {};
    final parsedProfiles = <String, List<ExerciseSpec>>{};
    rawProfiles.forEach((key, value) {
      parsedProfiles[key] = (value as List<dynamic>? ?? [])
          .map((e) => ExerciseSpec.fromJson(e as Map<String, dynamic>))
          .toList();
    });
    return DaySpec(
      dayKey: json['day_key'] as String,
      label: json['label'] as String,
      profiles: parsedProfiles,
    );
  }

  Map<String, dynamic> toJson() => {
    'day_key': dayKey,
    'label': label,
    'profiles': profiles.map(
      (key, value) => MapEntry(key, value.map((e) => e.toJson()).toList()),
    ),
  };
}

class ExerciseSpec {
  const ExerciseSpec({
    required this.id,
    required this.name,
    this.warmupSets,
    this.workingSets,
    this.targetReps,
    this.mode,
    this.targetRpe,
    this.rest,
    this.sub1,
    this.sub2,
    this.notes,
  });

  final String id;
  final String name;
  final String? warmupSets;
  final int? workingSets;
  final String? targetReps;
  final String? mode;
  final String? targetRpe;
  final String? rest;
  final String? sub1;
  final String? sub2;
  final String? notes;

  factory ExerciseSpec.fromJson(Map<String, dynamic> json) {
    return ExerciseSpec(
      id: json['id'] as String,
      name: json['name'] as String,
      warmupSets: json['warmup_sets'] as String?,
      workingSets: (json['working_sets'] as num?)?.toInt(),
      targetReps: json['target_reps'] as String?,
      mode: json['mode'] as String?,
      targetRpe: json['target_rpe'] as String?,
      rest: json['rest'] as String?,
      sub1: json['sub1'] as String?,
      sub2: json['sub2'] as String?,
      notes: json['notes'] as String?,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'warmup_sets': warmupSets,
    'working_sets': workingSets,
    'target_reps': targetReps,
    'mode': mode,
    'target_rpe': targetRpe,
    'rest': rest,
    'sub1': sub1,
    'sub2': sub2,
    'notes': notes,
  };
}

class WorkoutLog {
  const WorkoutLog({required this.schemaVersion, required this.sessions});

  final int schemaVersion;
  final Map<String, SessionRecord> sessions;

  factory WorkoutLog.empty() =>
      const WorkoutLog(schemaVersion: 1, sessions: {});

  factory WorkoutLog.fromJson(Map<String, dynamic> json) {
    final rawSessions = json['sessions'] as Map<String, dynamic>? ?? {};
    final parsed = <String, SessionRecord>{};
    rawSessions.forEach((key, value) {
      parsed[key] = SessionRecord.fromJson(value as Map<String, dynamic>);
    });
    return WorkoutLog(
      schemaVersion: (json['schema_version'] as num?)?.toInt() ?? 1,
      sessions: parsed,
    );
  }

  Map<String, dynamic> toJson() => {
    'schema_version': schemaVersion,
    'sessions': sessions.map((key, value) => MapEntry(key, value.toJson())),
  };

  WorkoutLog withSession(SessionRecord record) {
    final next = Map<String, SessionRecord>.from(sessions);
    next[record.sessionKey] = record;
    return WorkoutLog(schemaVersion: schemaVersion, sessions: next);
  }

  WorkoutLog withoutSession(String sessionKey) {
    final next = Map<String, SessionRecord>.from(sessions);
    next.remove(sessionKey);
    return WorkoutLog(schemaVersion: schemaVersion, sessions: next);
  }
}

class SessionRecord {
  const SessionRecord({
    required this.week,
    required this.dayKey,
    required this.profile,
    required this.date,
    this.startTime,
    required this.updatedAt,
    this.sessionNotes,
    required this.exercises,
  });

  final int week;
  final String dayKey;
  final String profile;
  final String date;
  final String? startTime;
  final DateTime updatedAt;
  final String? sessionNotes;
  final List<ExerciseLog> exercises;

  String get sessionKey => 'w${week}_$dayKey';

  SessionRecord copyWith({
    int? week,
    String? dayKey,
    String? profile,
    String? date,
    String? startTime,
    DateTime? updatedAt,
    String? sessionNotes,
    List<ExerciseLog>? exercises,
  }) {
    return SessionRecord(
      week: week ?? this.week,
      dayKey: dayKey ?? this.dayKey,
      profile: profile ?? this.profile,
      date: date ?? this.date,
      startTime: startTime ?? this.startTime,
      updatedAt: updatedAt ?? this.updatedAt,
      sessionNotes: sessionNotes ?? this.sessionNotes,
      exercises: exercises ?? this.exercises,
    );
  }

  factory SessionRecord.fromJson(Map<String, dynamic> json) {
    return SessionRecord(
      week: (json['week'] as num).toInt(),
      dayKey: json['day_key'] as String,
      profile: json['profile'] as String,
      date: json['date'] as String,
      startTime: json['start_time'] as String?,
      updatedAt: DateTime.parse(json['updated_at'] as String).toUtc(),
      sessionNotes: json['session_notes'] as String?,
      exercises: (json['exercises'] as List<dynamic>? ?? [])
          .map((e) => ExerciseLog.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }

  Map<String, dynamic> toJson() => {
    'week': week,
    'day_key': dayKey,
    'profile': profile,
    'date': date,
    'start_time': startTime,
    'updated_at': updatedAt.toUtc().toIso8601String(),
    'session_notes': sessionNotes,
    'exercises': exercises.map((e) => e.toJson()).toList(),
  };
}

class ExerciseLog {
  const ExerciseLog({
    required this.exerciseName,
    this.profileOverride,
    this.target,
    this.mode,
    required this.loadText,
    required this.repsText,
    required this.sets,
    this.rpe,
    this.notes,
  });

  final String exerciseName;
  final String? profileOverride;
  final String? target;
  final String? mode;
  final String loadText;
  final String repsText;
  final List<SetEntry> sets;
  final String? rpe;
  final String? notes;

  ExerciseLog copyWith({
    String? exerciseName,
    String? profileOverride,
    bool clearProfileOverride = false,
    String? target,
    String? mode,
    String? loadText,
    String? repsText,
    List<SetEntry>? sets,
    String? rpe,
    String? notes,
  }) {
    return ExerciseLog(
      exerciseName: exerciseName ?? this.exerciseName,
      profileOverride: clearProfileOverride
          ? null
          : (profileOverride ?? this.profileOverride),
      target: target ?? this.target,
      mode: mode ?? this.mode,
      loadText: loadText ?? this.loadText,
      repsText: repsText ?? this.repsText,
      sets: sets ?? this.sets,
      rpe: rpe ?? this.rpe,
      notes: notes ?? this.notes,
    );
  }

  factory ExerciseLog.fromJson(Map<String, dynamic> json) {
    return ExerciseLog(
      exerciseName: json['exercise_name'] as String,
      profileOverride: json['profile_override'] as String?,
      target: json['target'] as String?,
      mode: json['mode'] as String?,
      loadText: json['load_text'] as String? ?? '',
      repsText: json['reps_text'] as String? ?? '',
      sets: (json['sets'] as List<dynamic>? ?? [])
          .map((e) => SetEntry.fromJson(e as Map<String, dynamic>))
          .toList(),
      rpe: json['rpe'] as String?,
      notes: json['notes'] as String?,
    );
  }

  Map<String, dynamic> toJson() => {
    'exercise_name': exerciseName,
    'profile_override': profileOverride,
    'target': target,
    'mode': mode,
    'load_text': loadText,
    'reps_text': repsText,
    'sets': sets.map((s) => s.toJson()).toList(),
    'rpe': rpe,
    'notes': notes,
  };
}

class SetEntry {
  const SetEntry({
    required this.setNumber,
    this.loadKg,
    this.reps,
    required this.isDropSet,
  });

  final int setNumber;
  final double? loadKg;
  final int? reps;
  final bool isDropSet;

  factory SetEntry.fromJson(Map<String, dynamic> json) {
    return SetEntry(
      setNumber: (json['set_number'] as num).toInt(),
      loadKg: (json['load_kg'] as num?)?.toDouble(),
      reps: (json['reps'] as num?)?.toInt(),
      isDropSet: json['is_drop_set'] as bool? ?? false,
    );
  }

  Map<String, dynamic> toJson() => {
    'set_number': setNumber,
    'load_kg': loadKg,
    'reps': reps,
    'is_drop_set': isDropSet,
  };
}

class HealthStatus {
  const HealthStatus({
    required this.status,
    required this.service,
    required this.version,
    required this.serverTime,
  });

  final String status;
  final String service;
  final String version;
  final DateTime serverTime;

  factory HealthStatus.fromJson(Map<String, dynamic> json) {
    return HealthStatus(
      status: json['status'] as String,
      service: json['service'] as String,
      version: json['version'] as String,
      serverTime: DateTime.parse(json['server_time'] as String).toUtc(),
    );
  }
}

class SyncResponse {
  const SyncResponse({
    required this.mergedSessions,
    required this.updatedOnServer,
    required this.hookExecuted,
  });

  final Map<String, SessionRecord> mergedSessions;
  final List<String> updatedOnServer;
  final bool hookExecuted;

  factory SyncResponse.fromJson(Map<String, dynamic> json) {
    final rawSessions = json['merged_sessions'] as Map<String, dynamic>? ?? {};
    final parsed = <String, SessionRecord>{};
    rawSessions.forEach((key, value) {
      parsed[key] = SessionRecord.fromJson(value as Map<String, dynamic>);
    });
    return SyncResponse(
      mergedSessions: parsed,
      updatedOnServer: (json['updated_on_server'] as List<dynamic>? ?? [])
          .map((e) => e as String)
          .toList(),
      hookExecuted: json['hook_executed'] as bool? ?? false,
    );
  }
}

class ServerSettings {
  const ServerSettings({required this.apiBaseUrl, required this.authToken});

  final String apiBaseUrl;
  final String authToken;

  static const defaults = ServerSettings(
    apiBaseUrl: 'http://127.0.0.1:8765/api',
    authToken: '',
  );

  ServerSettings copyWith({String? apiBaseUrl, String? authToken}) {
    return ServerSettings(
      apiBaseUrl: apiBaseUrl ?? this.apiBaseUrl,
      authToken: authToken ?? this.authToken,
    );
  }
}
