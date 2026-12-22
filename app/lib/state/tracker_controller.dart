import 'package:flutter/foundation.dart';

import '../models/workout_models.dart';
import '../services/api_client.dart';
import '../services/local_store.dart';

class ConnectionTestResult {
  const ConnectionTestResult({
    required this.reachable,
    required this.authenticated,
    required this.message,
  });

  final bool reachable;
  final bool authenticated;
  final String message;
}

class TrackerController extends ChangeNotifier {
  TrackerController({
    LocalWorkoutStore? localStore,
    FlexSplitApiClient Function(ServerSettings settings)? clientFactory,
  }) : _localStore = localStore ?? LocalWorkoutStore(),
       _clientFactory =
           clientFactory ??
           ((settings) => FlexSplitApiClient(
             baseUrl: settings.apiBaseUrl,
             authToken: settings.authToken,
           ));

  final LocalWorkoutStore _localStore;
  final FlexSplitApiClient Function(ServerSettings settings) _clientFactory;

  ServerSettings _settings = ServerSettings.defaults;
  ProgramData? _program;
  WorkoutLog _workoutLog = WorkoutLog.empty();
  Set<String> _pendingSyncKeys = {};
  Set<String> _pendingDeleteKeys = {};
  bool _isSyncing = false;
  bool _isOnline = false;
  String? _statusMessage;
  DateTime? _lastSyncedAt;

  ServerSettings get settings => _settings;
  ProgramData? get program => _program;
  WorkoutLog get workoutLog => _workoutLog;
  Set<String> get pendingSyncKeys => Set.unmodifiable(_pendingSyncKeys);
  Set<String> get pendingDeleteKeys => Set.unmodifiable(_pendingDeleteKeys);
  bool get isSyncing => _isSyncing;
  bool get isOnline => _isOnline;
  String? get statusMessage => _statusMessage;
  DateTime? get lastSyncedAt => _lastSyncedAt;

  Future<void> initialize() async {
    _settings = await _localStore.loadSettings();
    _program = await _localStore.loadProgram();
    _workoutLog = await _localStore.loadWorkoutLog();
    _pendingSyncKeys = await _localStore.loadPendingSyncKeys();
    _pendingDeleteKeys = await _localStore.loadPendingDeleteKeys();
    notifyListeners();
    await syncWithServer();
  }

  Future<ConnectionTestResult> testConnection(ServerSettings candidate) async {
    final client = _clientFactory(candidate);
    HealthStatus health;
    try {
      health = await client.checkHealth();
    } catch (err) {
      return ConnectionTestResult(
        reachable: false,
        authenticated: false,
        message: 'Connection failed: $err',
      );
    }

    try {
      await client.fetchSessions();
      return ConnectionTestResult(
        reachable: true,
        authenticated: true,
        message:
            'Connected & authenticated: ${health.service} v${health.version}',
      );
    } on ApiException catch (err) {
      if (err.statusCode == 401) {
        return ConnectionTestResult(
          reachable: true,
          authenticated: false,
          message:
              'Server reachable (v${health.version}), but Bearer token is missing or invalid (401)',
        );
      }
      return ConnectionTestResult(
        reachable: false,
        authenticated: false,
        message: 'Connection failed: ${err.message}',
      );
    } catch (err) {
      return ConnectionTestResult(
        reachable: false,
        authenticated: false,
        message: 'Connection failed: $err',
      );
    }
  }

  Future<void> updateSettings(ServerSettings next) async {
    _settings = next;
    await _localStore.saveSettings(next);
    notifyListeners();
    await syncWithServer();
  }

  Future<void> saveProgram(ProgramData program) async {
    _program = program;
    await _localStore.saveProgram(program);
    _statusMessage = 'Program saved locally';
    notifyListeners();

    final client = _clientFactory(_settings);
    try {
      final saved = await client.saveProgram(program);
      _program = saved;
      _isOnline = true;
      _statusMessage = 'Program saved & synced';
      await _localStore.saveProgram(saved);
    } on ApiException catch (err) {
      _isOnline = err.statusCode != 0;
      _statusMessage = err.statusCode == 401
          ? 'Auth rejected (program saved locally)'
          : 'Program saved locally (${err.message})';
    } catch (_) {
      _isOnline = false;
      _statusMessage = 'Program saved locally (offline)';
    } finally {
      notifyListeners();
    }
  }

  Future<void> saveSession(SessionRecord session) async {
    final stamped = session.copyWith(updatedAt: DateTime.now().toUtc());
    _workoutLog = _workoutLog.withSession(stamped);
    _pendingSyncKeys = {..._pendingSyncKeys, stamped.sessionKey};
    final hadDelete = _pendingDeleteKeys.contains(stamped.sessionKey);
    if (hadDelete) {
      _pendingDeleteKeys = {..._pendingDeleteKeys}..remove(stamped.sessionKey);
      await _localStore.savePendingDeleteKeys(_pendingDeleteKeys);
    }
    await _localStore.saveWorkoutLog(_workoutLog);
    await _localStore.savePendingSyncKeys(_pendingSyncKeys);
    _statusMessage = 'Saved offline (${_pendingSyncKeys.length} pending sync)';
    notifyListeners();
    await syncWithServer();
  }

  Future<void> deleteSession(int week, String dayKey) async {
    final trimmedDay = dayKey.trim();
    final key = 'w${week}_$trimmedDay';
    _workoutLog = _workoutLog.withoutSession(key);
    _pendingSyncKeys = {..._pendingSyncKeys}..remove(key);
    _pendingDeleteKeys = {..._pendingDeleteKeys, key};
    await _localStore.saveWorkoutLog(_workoutLog);
    await _localStore.savePendingSyncKeys(_pendingSyncKeys);
    await _localStore.savePendingDeleteKeys(_pendingDeleteKeys);
    _statusMessage =
        'Deleted locally (${_pendingDeleteKeys.length} pending delete)';
    notifyListeners();
    await syncWithServer();
  }

  Future<void> syncWithServer() async {
    if (_isSyncing) {
      return;
    }
    _isSyncing = true;
    notifyListeners();

    final client = _clientFactory(_settings);
    try {
      await client.checkHealth();
      final fetchedProgram = await client.fetchProgram();

      final pendingDeletes = List<String>.from(_pendingDeleteKeys);
      final keyPattern = RegExp(r'^w(\d+)_(.+)$');
      for (final key in pendingDeletes) {
        final match = keyPattern.firstMatch(key);
        if (match != null) {
          final week = int.parse(match.group(1)!);
          final dayKey = match.group(2)!;
          try {
            await client.deleteSession(week, dayKey);
          } on ApiException catch (err) {
            if (err.statusCode != 404) {
              rethrow;
            }
          }
        }
        _pendingDeleteKeys = {..._pendingDeleteKeys}..remove(key);
        await _localStore.savePendingDeleteKeys(_pendingDeleteKeys);
      }

      final syncResponse = await client.syncSessions(_workoutLog.sessions);

      _program = fetchedProgram;
      _workoutLog = WorkoutLog(
        schemaVersion: _workoutLog.schemaVersion,
        sessions: syncResponse.mergedSessions,
      );
      _pendingSyncKeys = {};
      _isOnline = true;
      _lastSyncedAt = DateTime.now().toUtc();
      _statusMessage = 'Synced with server';

      await _localStore.saveProgram(fetchedProgram);
      await _localStore.saveWorkoutLog(_workoutLog);
      await _localStore.savePendingSyncKeys(_pendingSyncKeys);
    } on ApiException catch (err) {
      _isOnline = err.statusCode != 0;
      _statusMessage = err.statusCode == 401
          ? 'Auth rejected (check API token in Settings)'
          : err.message;
    } catch (_) {
      _isOnline = false;
      final totalPending = _pendingSyncKeys.length + _pendingDeleteKeys.length;
      _statusMessage = totalPending == 0
          ? 'Offline mode (using cached data)'
          : 'Offline ($totalPending pending sync)';
    } finally {
      _isSyncing = false;
      notifyListeners();
    }
  }
}
