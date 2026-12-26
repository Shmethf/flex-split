use std::collections::BTreeMap;
use std::fs::{self, File};
use std::io::Write;
use std::path::{Path, PathBuf};
use std::sync::RwLock;

use crate::error::StoreError;
use crate::models::{ProgramData, SessionRecord, WorkoutLog};

const PROGRAM_FILE: &str = "program.json";
const PROGRAM_TMP_FILE: &str = "program.json.tmp";
const WORKOUT_LOG_FILE: &str = "workout_log.json";
const WORKOUT_LOG_TMP_FILE: &str = "workout_log.json.tmp";

#[derive(Debug, Clone, PartialEq)]
pub struct SyncOutcome {
    pub merged_sessions: BTreeMap<String, SessionRecord>,
    pub updated_on_server: Vec<String>,
}

pub trait SessionStore: Send + Sync {
    fn load_program(&self) -> Result<ProgramData, StoreError>;
    fn save_program(&self, program: ProgramData) -> Result<ProgramData, StoreError>;
    fn load_workout_log(&self) -> Result<WorkoutLog, StoreError>;
    fn get_session(&self, week: u32, day_key: &str) -> Result<Option<SessionRecord>, StoreError>;
    fn upsert_session(&self, session: SessionRecord) -> Result<SessionRecord, StoreError>;
    fn delete_session(&self, week: u32, day_key: &str)
        -> Result<Option<SessionRecord>, StoreError>;
    fn merge_sessions(
        &self,
        incoming: BTreeMap<String, SessionRecord>,
    ) -> Result<SyncOutcome, StoreError>;
}

pub struct JsonSessionStore {
    data_dir: PathBuf,
    lock: RwLock<()>,
}

impl JsonSessionStore {
    pub fn new(data_dir: impl Into<PathBuf>) -> Self {
        Self {
            data_dir: data_dir.into(),
            lock: RwLock::new(()),
        }
    }

    pub fn data_dir(&self) -> &Path {
        &self.data_dir
    }

    fn program_path(&self) -> PathBuf {
        self.data_dir.join(PROGRAM_FILE)
    }

    fn program_tmp_path(&self) -> PathBuf {
        self.data_dir.join(PROGRAM_TMP_FILE)
    }

    fn workout_log_path(&self) -> PathBuf {
        self.data_dir.join(WORKOUT_LOG_FILE)
    }

    fn workout_log_tmp_path(&self) -> PathBuf {
        self.data_dir.join(WORKOUT_LOG_TMP_FILE)
    }

    fn read_workout_log_unlocked(&self) -> Result<WorkoutLog, StoreError> {
        let path = self.workout_log_path();
        if !path.exists() {
            return Ok(WorkoutLog::default());
        }
        let raw = fs::read_to_string(&path)?;
        let content = raw.strip_prefix('\u{feff}').unwrap_or(&raw);
        let log = serde_json::from_str::<WorkoutLog>(content)?;
        Ok(log)
    }

    fn write_workout_log_atomic_unlocked(&self, log: &WorkoutLog) -> Result<(), StoreError> {
        fs::create_dir_all(&self.data_dir)?;
        let json = serde_json::to_vec_pretty(log)?;
        let tmp_path = self.workout_log_tmp_path();
        let target_path = self.workout_log_path();

        {
            let mut tmp_file = File::create(&tmp_path)?;
            tmp_file.write_all(&json)?;
            tmp_file.sync_all()?;
        }

        fs::rename(&tmp_path, &target_path)?;
        Ok(())
    }
}

impl SessionStore for JsonSessionStore {
    fn load_program(&self) -> Result<ProgramData, StoreError> {
        let _guard = self
            .lock
            .read()
            .map_err(|_| StoreError::Config("store lock poisoned".to_string()))?;
        let path = self.program_path();
        if !path.exists() {
            return Err(StoreError::NotFound(format!(
                "program file not found: {}",
                path.display()
            )));
        }
        let raw = fs::read_to_string(&path)?;
        let content = raw.strip_prefix('\u{feff}').unwrap_or(&raw);
        let program = serde_json::from_str::<ProgramData>(content)?;
        Ok(program)
    }

    fn save_program(&self, program: ProgramData) -> Result<ProgramData, StoreError> {
        program.validate()?;
        let _guard = self
            .lock
            .write()
            .map_err(|_| StoreError::Config("store lock poisoned".to_string()))?;
        fs::create_dir_all(&self.data_dir)?;
        let json = serde_json::to_vec_pretty(&program)?;
        let tmp_path = self.program_tmp_path();
        let target_path = self.program_path();
        {
            let mut tmp_file = File::create(&tmp_path)?;
            tmp_file.write_all(&json)?;
            tmp_file.sync_all()?;
        }
        fs::rename(&tmp_path, &target_path)?;
        Ok(program)
    }

    fn load_workout_log(&self) -> Result<WorkoutLog, StoreError> {
        let _guard = self
            .lock
            .read()
            .map_err(|_| StoreError::Config("store lock poisoned".to_string()))?;
        self.read_workout_log_unlocked()
    }

    fn get_session(&self, week: u32, day_key: &str) -> Result<Option<SessionRecord>, StoreError> {
        let _guard = self
            .lock
            .read()
            .map_err(|_| StoreError::Config("store lock poisoned".to_string()))?;
        let log = self.read_workout_log_unlocked()?;
        let key = format!("w{week}_{}", day_key.trim());
        Ok(log.sessions.get(&key).cloned())
    }

    fn upsert_session(&self, session: SessionRecord) -> Result<SessionRecord, StoreError> {
        session.validate()?;
        let _guard = self
            .lock
            .write()
            .map_err(|_| StoreError::Config("store lock poisoned".to_string()))?;
        let mut log = self.read_workout_log_unlocked()?;
        let key = session.session_key();
        log.sessions.insert(key, session.clone());
        self.write_workout_log_atomic_unlocked(&log)?;
        Ok(session)
    }

    fn delete_session(
        &self,
        week: u32,
        day_key: &str,
    ) -> Result<Option<SessionRecord>, StoreError> {
        let _guard = self
            .lock
            .write()
            .map_err(|_| StoreError::Config("store lock poisoned".to_string()))?;
        let mut log = self.read_workout_log_unlocked()?;
        let key = format!("w{week}_{}", day_key.trim());
        if let Some(removed) = log.sessions.remove(&key) {
            self.write_workout_log_atomic_unlocked(&log)?;
            Ok(Some(removed))
        } else {
            Ok(None)
        }
    }

    fn merge_sessions(
        &self,
        incoming: BTreeMap<String, SessionRecord>,
    ) -> Result<SyncOutcome, StoreError> {
        for (key, record) in &incoming {
            record.validate()?;
            let expected_key = record.session_key();
            if key != &expected_key {
                return Err(StoreError::InvalidInput(format!(
                    "session key '{key}' does not match record key '{expected_key}'"
                )));
            }
        }

        let _guard = self
            .lock
            .write()
            .map_err(|_| StoreError::Config("store lock poisoned".to_string()))?;
        let mut log = self.read_workout_log_unlocked()?;
        let mut updated_on_server = Vec::new();

        for (key, client_record) in incoming {
            let should_replace = match log.sessions.get(&key) {
                Some(server_record) => client_record.updated_at > server_record.updated_at,
                None => true,
            };
            if should_replace {
                log.sessions.insert(key.clone(), client_record);
                updated_on_server.push(key);
            }
        }

        if !updated_on_server.is_empty() {
            self.write_workout_log_atomic_unlocked(&log)?;
        }

        Ok(SyncOutcome {
            merged_sessions: log.sessions,
            updated_on_server,
        })
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use chrono::{DateTime, Utc};
    use tempfile::tempdir;

    fn sample_session(week: u32, day_key: &str, profile: &str, ts: &str) -> SessionRecord {
        let updated_at = ts
            .parse::<DateTime<Utc>>()
            .expect("valid RFC3339 timestamp");
        SessionRecord {
            week,
            day_key: day_key.to_string(),
            profile: profile.to_string(),
            date: "2026-01-05".to_string(),
            start_time: Some("18:00".to_string()),
            updated_at,
            session_notes: None,
            exercises: Vec::new(),
        }
    }

    #[test]
    fn returns_empty_log_when_file_is_missing() {
        let dir = tempdir().expect("tempdir should be created");
        let store = JsonSessionStore::new(dir.path());
        let log = store
            .load_workout_log()
            .expect("missing log should default to empty");
        assert_eq!(log.schema_version, 1);
        assert!(log.sessions.is_empty());
    }

    #[test]
    fn upsert_persists_and_overwrites_atomically() {
        let dir = tempdir().expect("tempdir should be created");
        let store = JsonSessionStore::new(dir.path());

        let first = sample_session(1, "upper1", "gym", "2026-01-05T10:00:00Z");
        store
            .upsert_session(first)
            .expect("first upsert should succeed");

        let second = sample_session(1, "upper1", "calisthenics", "2026-01-05T11:00:00Z");
        store
            .upsert_session(second.clone())
            .expect("overwrite upsert should succeed");

        let loaded = store
            .get_session(1, "upper1")
            .expect("get_session should succeed")
            .expect("session should exist");
        assert_eq!(loaded, second);
        assert!(!dir.path().join(WORKOUT_LOG_TMP_FILE).exists());
    }

    #[test]
    fn delete_session_removes_existing_and_returns_none_when_missing() {
        let dir = tempdir().expect("tempdir should be created");
        let store = JsonSessionStore::new(dir.path());

        let missing = store
            .delete_session(1, "upper1")
            .expect("delete on missing should succeed");
        assert!(missing.is_none());

        let session = sample_session(1, "upper1", "gym", "2026-01-05T10:00:00Z");
        store
            .upsert_session(session.clone())
            .expect("upsert should succeed");

        let removed = store
            .delete_session(1, "upper1")
            .expect("delete on existing should succeed");
        assert_eq!(removed, Some(session));
        assert!(store.get_session(1, "upper1").unwrap().is_none());

        let removed_again = store
            .delete_session(1, "upper1")
            .expect("second delete should succeed");
        assert!(removed_again.is_none());
    }

    #[test]
    fn merge_sessions_applies_lww_utc_conflict_resolution() {
        let dir = tempdir().expect("tempdir should be created");
        let store = JsonSessionStore::new(dir.path());

        let server_newer = sample_session(1, "upper1", "gym", "2026-01-05T12:00:00Z");
        let server_tie = sample_session(1, "lower1", "gym", "2026-01-05T12:00:00Z");
        let server_older = sample_session(1, "upper2", "gym", "2026-01-05T12:00:00Z");
        store.upsert_session(server_newer.clone()).unwrap();
        store.upsert_session(server_tie.clone()).unwrap();
        store.upsert_session(server_older).unwrap();

        let mut incoming = BTreeMap::new();
        incoming.insert(
            "w1_upper1".to_string(),
            sample_session(1, "upper1", "calisthenics", "2026-01-05T11:00:00Z"),
        );
        incoming.insert(
            "w1_lower1".to_string(),
            sample_session(1, "lower1", "calisthenics", "2026-01-05T12:00:00Z"),
        );
        incoming.insert(
            "w1_upper2".to_string(),
            sample_session(1, "upper2", "calisthenics", "2026-01-05T13:00:00Z"),
        );
        incoming.insert(
            "w1_lower2".to_string(),
            sample_session(1, "lower2", "calisthenics", "2026-01-05T13:00:00Z"),
        );

        let outcome = store
            .merge_sessions(incoming)
            .expect("merge should succeed");
        assert_eq!(outcome.updated_on_server, vec!["w1_lower2", "w1_upper2"]);
        assert_eq!(outcome.merged_sessions["w1_upper1"].profile, "gym");
        assert_eq!(outcome.merged_sessions["w1_lower1"].profile, "gym");
        assert_eq!(outcome.merged_sessions["w1_upper2"].profile, "calisthenics");
        assert_eq!(outcome.merged_sessions["w1_lower2"].profile, "calisthenics");
    }

    #[test]
    fn save_program_persists_atomically_and_reloads() {
        use crate::models::{DaySpec, ProfileSpec, WeekSpec};

        let dir = tempdir().expect("tempdir should be created");
        let store = JsonSessionStore::new(dir.path());
        let program = ProgramData {
            schema_version: 1,
            program_name: "Hybrid Block".to_string(),
            available_profiles: vec![ProfileSpec {
                key: "gym".to_string(),
                label: "Gym".to_string(),
            }],
            weeks: vec![WeekSpec {
                week: 1,
                days: vec![DaySpec {
                    day_key: "upper1".to_string(),
                    label: "Upper 1".to_string(),
                    profiles: BTreeMap::new(),
                }],
            }],
        };

        store
            .save_program(program.clone())
            .expect("save_program should succeed");
        assert!(!dir.path().join(PROGRAM_TMP_FILE).exists());
        let loaded = store.load_program().expect("load_program should succeed");
        assert_eq!(loaded, program);
    }
}
