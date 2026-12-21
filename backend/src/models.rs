use std::collections::BTreeMap;

use chrono::{DateTime, Utc};
use serde::{Deserialize, Serialize};

use crate::error::StoreError;

pub const CURRENT_SCHEMA_VERSION: u32 = 1;

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq)]
pub struct ProgramData {
    pub schema_version: u32,
    pub program_name: String,
    pub available_profiles: Vec<ProfileSpec>,
    pub weeks: Vec<WeekSpec>,
}

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, Eq)]
pub struct ProfileSpec {
    pub key: String,
    pub label: String,
}

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq)]
pub struct WeekSpec {
    pub week: u32,
    pub days: Vec<DaySpec>,
}

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq)]
pub struct DaySpec {
    pub day_key: String,
    pub label: String,
    pub profiles: BTreeMap<String, Vec<ExerciseSpec>>,
}

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq)]
pub struct ExerciseSpec {
    pub id: String,
    pub name: String,
    pub warmup_sets: Option<String>,
    pub working_sets: Option<u32>,
    pub target_reps: Option<String>,
    pub mode: Option<String>,
    pub target_rpe: Option<String>,
    pub rest: Option<String>,
    pub sub1: Option<String>,
    pub sub2: Option<String>,
    pub notes: Option<String>,
}

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq)]
pub struct WorkoutLog {
    pub schema_version: u32,
    pub sessions: BTreeMap<String, SessionRecord>,
}

impl Default for WorkoutLog {
    fn default() -> Self {
        Self {
            schema_version: CURRENT_SCHEMA_VERSION,
            sessions: BTreeMap::new(),
        }
    }
}

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq)]
pub struct SessionRecord {
    pub week: u32,
    pub day_key: String,
    pub profile: String,
    pub date: String,
    pub start_time: Option<String>,
    pub updated_at: DateTime<Utc>,
    pub session_notes: Option<String>,
    pub exercises: Vec<ExerciseLog>,
}

impl SessionRecord {
    pub fn session_key(&self) -> String {
        format!("w{}_{}", self.week, self.day_key.trim())
    }

    pub fn validate(&self) -> Result<(), StoreError> {
        if self.week == 0 {
            return Err(StoreError::InvalidInput(
                "session week must be greater than zero".to_string(),
            ));
        }
        if self.day_key.trim().is_empty() {
            return Err(StoreError::InvalidInput(
                "session day_key cannot be empty".to_string(),
            ));
        }
        if self.profile.trim().is_empty() {
            return Err(StoreError::InvalidInput(
                "session profile cannot be empty".to_string(),
            ));
        }
        if self.date.trim().is_empty() {
            return Err(StoreError::InvalidInput(
                "session date cannot be empty".to_string(),
            ));
        }
        Ok(())
    }
}

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq)]
pub struct ExerciseLog {
    pub exercise_name: String,
    pub profile_override: Option<String>,
    pub target: Option<String>,
    pub mode: Option<String>,
    pub load_text: String,
    pub reps_text: String,
    pub sets: Vec<SetEntry>,
    pub rpe: Option<String>,
    pub notes: Option<String>,
}

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq)]
pub struct SetEntry {
    pub set_number: u32,
    pub load_kg: Option<f64>,
    pub reps: Option<u32>,
    pub is_drop_set: bool,
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::fs;
    use std::path::PathBuf;

    fn example_path(filename: &str) -> PathBuf {
        PathBuf::from(env!("CARGO_MANIFEST_DIR"))
            .join("..")
            .join("data")
            .join(filename)
    }

    #[test]
    fn deserializes_program_example_json() {
        let raw = fs::read_to_string(example_path("program.example.json"))
            .expect("program.example.json should be readable");
        let parsed: ProgramData =
            serde_json::from_str(&raw).expect("program.example.json should match schema");

        assert_eq!(parsed.schema_version, 1);
        assert_eq!(parsed.available_profiles.len(), 2);
        assert_eq!(parsed.weeks.len(), 1);
        let day = &parsed.weeks[0].days[0];
        assert!(day.profiles.contains_key("gym"));
        assert!(day.profiles.contains_key("calisthenics"));
    }

    #[test]
    fn deserializes_workout_log_example_json() {
        let raw = fs::read_to_string(example_path("workout_log.example.json"))
            .expect("workout_log.example.json should be readable");
        let parsed: WorkoutLog =
            serde_json::from_str(&raw).expect("workout_log.example.json should match schema");

        assert_eq!(parsed.schema_version, 1);
        let session = parsed
            .sessions
            .get("w1_upper1")
            .expect("example log should contain w1_upper1");
        session.validate().expect("example session should be valid");
        assert_eq!(session.session_key(), "w1_upper1");
        assert_eq!(session.profile, "calisthenics");
        assert_eq!(
            session.exercises[1].profile_override.as_deref(),
            Some("gym")
        );
    }

    #[test]
    fn rejects_invalid_session_fields() {
        let invalid = SessionRecord {
            week: 0,
            day_key: "upper1".to_string(),
            profile: "gym".to_string(),
            date: "2026-01-05".to_string(),
            start_time: None,
            updated_at: Utc::now(),
            session_notes: None,
            exercises: Vec::new(),
        };
        assert!(matches!(
            invalid.validate(),
            Err(StoreError::InvalidInput(_))
        ));
    }
}
