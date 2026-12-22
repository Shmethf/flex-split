import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/workout_models.dart';

class LocalWorkoutStore {
  static const _keyBaseUrl = 'flex_split_api_base_url';
  static const _keyAuthToken = 'flex_split_auth_token';
  static const _keyProgram = 'flex_split_program_json';
  static const _keyWorkoutLog = 'flex_split_workout_log_json';
  static const _keyPendingKeys = 'flex_split_pending_sync_keys';
  static const _keyPendingDeleteKeys = 'flex_split_pending_delete_keys';

  Future<SharedPreferences> _prefs() => SharedPreferences.getInstance();

  Future<ServerSettings> loadSettings() async {
    final prefs = await _prefs();
    return ServerSettings(
      apiBaseUrl:
          prefs.getString(_keyBaseUrl) ?? ServerSettings.defaults.apiBaseUrl,
      authToken:
          prefs.getString(_keyAuthToken) ?? ServerSettings.defaults.authToken,
    );
  }

  Future<void> saveSettings(ServerSettings settings) async {
    final prefs = await _prefs();
    await prefs.setString(_keyBaseUrl, settings.apiBaseUrl.trim());
    await prefs.setString(_keyAuthToken, settings.authToken.trim());
  }

  Future<ProgramData?> loadProgram() async {
    final prefs = await _prefs();
    final raw = prefs.getString(_keyProgram);
    if (raw == null || raw.isEmpty) {
      return null;
    }
    return ProgramData.fromJson(jsonDecode(raw) as Map<String, dynamic>);
  }

  Future<void> saveProgram(ProgramData program) async {
    final prefs = await _prefs();
    await prefs.setString(_keyProgram, jsonEncode(program.toJson()));
  }

  Future<WorkoutLog> loadWorkoutLog() async {
    final prefs = await _prefs();
    final raw = prefs.getString(_keyWorkoutLog);
    if (raw == null || raw.isEmpty) {
      return WorkoutLog.empty();
    }
    return WorkoutLog.fromJson(jsonDecode(raw) as Map<String, dynamic>);
  }

  Future<void> saveWorkoutLog(WorkoutLog log) async {
    final prefs = await _prefs();
    await prefs.setString(_keyWorkoutLog, jsonEncode(log.toJson()));
  }

  Future<Set<String>> loadPendingSyncKeys() async {
    final prefs = await _prefs();
    return (prefs.getStringList(_keyPendingKeys) ?? const []).toSet();
  }

  Future<void> savePendingSyncKeys(Set<String> keys) async {
    final prefs = await _prefs();
    await prefs.setStringList(_keyPendingKeys, keys.toList()..sort());
  }

  Future<Set<String>> loadPendingDeleteKeys() async {
    final prefs = await _prefs();
    return (prefs.getStringList(_keyPendingDeleteKeys) ?? const []).toSet();
  }

  Future<void> savePendingDeleteKeys(Set<String> keys) async {
    final prefs = await _prefs();
    await prefs.setStringList(_keyPendingDeleteKeys, keys.toList()..sort());
  }
}
