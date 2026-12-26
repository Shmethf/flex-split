use std::fs::{self, File};
use std::io::Write;
use std::path::{Path, PathBuf};
use std::process::Command;

use crate::config::AppConfig;
use crate::error::StoreError;
use crate::models::SessionRecord;

#[derive(Debug, Clone)]
pub struct SyncHooks {
    markdown_export_dir: Option<PathBuf>,
    post_sync_hook: Option<String>,
    workdir: PathBuf,
}

impl SyncHooks {
    pub fn from_config(config: &AppConfig) -> Self {
        Self {
            markdown_export_dir: config.markdown_export_dir.clone(),
            post_sync_hook: config.post_sync_hook.clone(),
            workdir: config.base_dir.clone(),
        }
    }

    pub fn is_enabled(&self) -> bool {
        self.markdown_export_dir.is_some() || self.post_sync_hook.is_some()
    }

    pub async fn run_after_mutation(&self, sessions: &[SessionRecord]) -> Result<bool, StoreError> {
        if sessions.is_empty() || !self.is_enabled() {
            return Ok(false);
        }

        let export_dir = self.markdown_export_dir.clone();
        let hook_cmd = self.post_sync_hook.clone();
        let workdir = self.workdir.clone();
        let sessions_owned = sessions.to_vec();

        tokio::task::spawn_blocking(move || {
            if let Some(dir) = export_dir.as_deref() {
                for session in &sessions_owned {
                    export_session_markdown(dir, session)?;
                }
            }
            if let Some(cmd) = hook_cmd.as_deref() {
                run_post_sync_hook(cmd, &workdir)?;
            }
            Ok::<bool, StoreError>(true)
        })
        .await
        .map_err(|err| StoreError::Config(format!("sync hook task failed: {err}")))?
    }

    pub async fn run_after_delete(&self, session: &SessionRecord) -> Result<bool, StoreError> {
        if !self.is_enabled() {
            return Ok(false);
        }

        let export_dir = self.markdown_export_dir.clone();
        let hook_cmd = self.post_sync_hook.clone();
        let workdir = self.workdir.clone();
        let session_owned = session.clone();

        tokio::task::spawn_blocking(move || {
            if let Some(dir) = export_dir.as_deref() {
                delete_session_markdown(dir, &session_owned)?;
            }
            if let Some(cmd) = hook_cmd.as_deref() {
                run_post_sync_hook(cmd, &workdir)?;
            }
            Ok::<bool, StoreError>(true)
        })
        .await
        .map_err(|err| StoreError::Config(format!("sync hook task failed: {err}")))?
    }
}

pub fn sanitize_segment(raw: &str) -> Result<String, StoreError> {
    let trimmed = raw.trim();
    if trimmed.is_empty() {
        return Err(StoreError::InvalidInput(
            "path segment cannot be empty".to_string(),
        ));
    }
    if !trimmed
        .bytes()
        .all(|b| b.is_ascii_alphanumeric() || b == b'-' || b == b'_')
    {
        return Err(StoreError::InvalidInput(format!(
            "invalid path segment '{trimmed}': only ASCII alphanumeric, '-', and '_' are allowed"
        )));
    }
    Ok(trimmed.to_string())
}

pub fn render_session_markdown(session: &SessionRecord) -> String {
    let mut out = String::new();
    out.push_str(&format!(
        "# {} Session Log: {} (Week {}, {})\n\n",
        session.profile, session.date, session.week, session.day_key
    ));
    let time_display = session.start_time.as_deref().unwrap_or("not logged");
    out.push_str(&format!(
        "- **Date & Start Time:** {} ({})\n",
        session.date, time_display
    ));
    out.push_str(&format!("- **Profile:** {}\n", session.profile));
    out.push_str(&format!("- **Updated At (UTC):** {}\n", session.updated_at));
    out.push_str(&format!(
        "- **Total Exercises:** {}\n\n",
        session.exercises.len()
    ));

    out.push_str("## Workout Log\n\n");
    out.push_str("| Exercise | Target | Mode | Load | Reps Done | RPE |\n");
    out.push_str("| :--- | :--- | :--- | :--- | :--- | :--- |\n");

    for ex in &session.exercises {
        let name = escape_md_cell(&ex.exercise_name);
        let target = escape_md_cell(ex.target.as_deref().unwrap_or("-"));
        let mode = escape_md_cell(ex.mode.as_deref().unwrap_or("-"));
        let load = escape_md_cell(&ex.load_text);
        let reps = escape_md_cell(&ex.reps_text);
        let rpe = escape_md_cell(ex.rpe.as_deref().unwrap_or("-"));
        out.push_str(&format!(
            "| {name} | {target} | {mode} | {load} | {reps} | {rpe} |\n"
        ));
    }

    if let Some(notes) = session.session_notes.as_deref() {
        let trimmed = notes.trim();
        if !trimmed.is_empty() {
            out.push_str("\n## Session Notes\n\n");
            out.push_str(trimmed);
            out.push('\n');
        }
    }

    out
}

pub fn export_session_markdown(
    export_dir: &Path,
    session: &SessionRecord,
) -> Result<PathBuf, StoreError> {
    let profile = sanitize_segment(&session.profile)?;
    let date = sanitize_segment(&session.date)?;
    let day_key = sanitize_segment(&session.day_key)?;

    let logs_dir = export_dir.join(profile).join("logs");
    fs::create_dir_all(&logs_dir)?;

    let target_path = logs_dir.join(format!("{date}_{day_key}.md"));
    let tmp_path = logs_dir.join(format!("{date}_{day_key}.md.tmp"));
    let markdown = render_session_markdown(session);

    {
        let mut tmp_file = File::create(&tmp_path)?;
        tmp_file.write_all(markdown.as_bytes())?;
        tmp_file.sync_all()?;
    }

    fs::rename(&tmp_path, &target_path)?;
    Ok(target_path)
}

pub fn delete_session_markdown(
    export_dir: &Path,
    session: &SessionRecord,
) -> Result<bool, StoreError> {
    let profile = sanitize_segment(&session.profile)?;
    let date = sanitize_segment(&session.date)?;
    let day_key = sanitize_segment(&session.day_key)?;

    let target_path = export_dir
        .join(profile)
        .join("logs")
        .join(format!("{date}_{day_key}.md"));

    match fs::remove_file(&target_path) {
        Ok(()) => Ok(true),
        Err(err) if err.kind() == std::io::ErrorKind::NotFound => Ok(false),
        Err(err) => Err(err.into()),
    }
}

pub fn run_post_sync_hook(command: &str, workdir: &Path) -> Result<(), StoreError> {
    let status = if cfg!(windows) {
        Command::new("cmd")
            .args(["/C", command])
            .current_dir(workdir)
            .status()?
    } else {
        Command::new("sh")
            .args(["-c", command])
            .current_dir(workdir)
            .status()?
    };

    if !status.success() {
        return Err(StoreError::Config(format!(
            "post-sync hook exited with status: {status}"
        )));
    }
    Ok(())
}

fn escape_md_cell(value: &str) -> String {
    value.replace('|', "\\|").replace('\n', " ")
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::models::{ExerciseLog, SetEntry};
    use chrono::{DateTime, Utc};
    use tempfile::tempdir;

    fn sample_session(profile: &str, day_key: &str) -> SessionRecord {
        SessionRecord {
            week: 1,
            day_key: day_key.to_string(),
            profile: profile.to_string(),
            date: "2026-01-05".to_string(),
            start_time: Some("18:30".to_string()),
            updated_at: "2026-01-05T10:30:00Z"
                .parse::<DateTime<Utc>>()
                .expect("valid timestamp"),
            session_notes: Some("Clean reps today.".to_string()),
            exercises: vec![ExerciseLog {
                exercise_name: "Ring Push-Up".to_string(),
                profile_override: None,
                target: Some("2 x 8-12".to_string()),
                mode: Some("3-1-1 tempo".to_string()),
                load_text: "BW".to_string(),
                reps_text: "10, 11".to_string(),
                sets: vec![SetEntry {
                    set_number: 1,
                    load_kg: None,
                    reps: Some(10),
                    is_drop_set: false,
                }],
                rpe: Some("8-9".to_string()),
                notes: None,
            }],
        }
    }

    #[tokio::test]
    async fn returns_false_when_hooks_are_disabled() {
        let dir = tempdir().unwrap();
        let hooks = SyncHooks {
            markdown_export_dir: None,
            post_sync_hook: None,
            workdir: dir.path().to_path_buf(),
        };
        let executed = hooks
            .run_after_mutation(&[sample_session("calisthenics", "upper1")])
            .await
            .expect("disabled hooks should succeed");
        assert!(!executed);
    }

    #[test]
    fn writes_markdown_log_under_profile_logs_dir() {
        let dir = tempdir().unwrap();
        let session = sample_session("calisthenics", "upper1");
        let path =
            export_session_markdown(dir.path(), &session).expect("markdown export should succeed");

        assert_eq!(
            path,
            dir.path()
                .join("calisthenics")
                .join("logs")
                .join("2026-01-05_upper1.md")
        );
        let content = fs::read_to_string(&path).expect("exported file should be readable");
        assert!(content.contains("| Ring Push-Up | 2 x 8-12 | 3-1-1 tempo | BW | 10, 11 | 8-9 |"));
        assert!(content.contains("Clean reps today."));
    }

    #[test]
    fn rejects_path_traversal_segments() {
        let dir = tempdir().unwrap();
        assert!(
            export_session_markdown(dir.path(), &sample_session("../escape", "upper1")).is_err()
        );
        assert!(
            export_session_markdown(dir.path(), &sample_session("gym", "upper1/../../x")).is_err()
        );
    }

    #[test]
    fn delete_session_markdown_removes_existing_and_ignores_missing() {
        let dir = tempdir().unwrap();
        let session = sample_session("calisthenics", "upper1");

        let missing =
            delete_session_markdown(dir.path(), &session).expect("missing file should return Ok");
        assert!(!missing);

        let path =
            export_session_markdown(dir.path(), &session).expect("markdown export should succeed");
        assert!(path.exists());

        let removed =
            delete_session_markdown(dir.path(), &session).expect("existing file should be removed");
        assert!(removed);
        assert!(!path.exists());

        let removed_again = delete_session_markdown(dir.path(), &session)
            .expect("second delete should return Ok(false)");
        assert!(!removed_again);
    }

    #[test]
    fn delete_session_markdown_rejects_path_traversal_segments() {
        let dir = tempdir().unwrap();
        assert!(
            delete_session_markdown(dir.path(), &sample_session("../escape", "upper1")).is_err()
        );
        assert!(
            delete_session_markdown(dir.path(), &sample_session("gym", "upper1/../../x")).is_err()
        );
    }

    #[test]
    fn executes_post_sync_hook_and_reports_failure() {
        let dir = tempdir().unwrap();
        run_post_sync_hook("echo ok", dir.path()).expect("benign hook should succeed");

        let failing_cmd = if cfg!(windows) { "exit /b 1" } else { "exit 1" };
        assert!(run_post_sync_hook(failing_cmd, dir.path()).is_err());
    }
}
