use std::process::ExitCode;

use flex_split_backend::config::AppConfig;
use flex_split_backend::store::{JsonSessionStore, SessionStore};

fn run() -> Result<(), Box<dyn std::error::Error>> {
    let config = AppConfig::from_env()?;
    let store = JsonSessionStore::new(&config.data_dir);
    let program = store.load_program()?;
    let workout_log = store.load_workout_log()?;

    println!(
        "flex-split-backend ready | bind={}:{} | prefix={} | auth_enabled={} | weeks={} | sessions={}",
        config.server_host,
        config.server_port,
        config.api_prefix,
        config.api_auth_token.is_some(),
        program.weeks.len(),
        workout_log.sessions.len()
    );
    Ok(())
}

fn main() -> ExitCode {
    match run() {
        Ok(()) => ExitCode::SUCCESS,
        Err(err) => {
            eprintln!("error: {err}");
            ExitCode::FAILURE
        }
    }
}
