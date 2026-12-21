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
  bool _isSyncing = false;
  bool _isOnline = false;
  String? _statusMessage;
  DateTime? _lastSyncedAt;

  ServerSettings get settings => _settings;
  ProgramData? get program => _program;
  WorkoutLog get workoutLog => _workoutLog;
  Set<String> get pendingSyncKeys => Set.unmodifiable(_pendingSyncKeys);
  bool get isSyncing => _isSyncing;
  bool get isOnline => _isOnline;
  String? get statusMessage => _statusMessage;
  DateTime? get lastSyncedAt => _lastSyncedAt;

  Future<void> initialize() async {
    _settings = await _localStore.loadSettings();
    _program = await _localStore.loadProgram();
    _workoutLog = await _localStore.loadWorkoutLog();
    _pendingSyncKeys = await _localStore.loadPendingSyncKeys();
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

  Future<void> saveSession(SessionRecord session) async {
    final stamped = session.copyWith(updatedAt: DateTime.now().toUtc());
    _workoutLog = _workoutLog.withSession(stamped);
    _pendingSyncKeys = {..._pendingSyncKeys, stamped.sessionKey};
    await _localStore.saveWorkoutLog(_workoutLog);
    await _localStore.savePendingSyncKeys(_pendingSyncKeys);
    _statusMessage = 'Saved offline (${_pendingSyncKeys.length} pending sync)';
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
      _statusMessage = _pendingSyncKeys.isEmpty
          ? 'Offline mode (using cached data)'
          : 'Offline (${_pendingSyncKeys.length} pending sync)';
    } finally {
      _isSyncing = false;
      notifyListeners();
    }
  }
}
