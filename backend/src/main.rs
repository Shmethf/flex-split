use std::net::SocketAddr;
use std::process::ExitCode;
use std::sync::Arc;

use tokio::net::TcpListener;

use flex_split_backend::api::{build_router, AppState};
use flex_split_backend::config::AppConfig;
use flex_split_backend::store::JsonSessionStore;

async fn shutdown_signal() {
    let _ = tokio::signal::ctrl_c().await;
}

async fn run() -> Result<(), Box<dyn std::error::Error>> {
    let config = AppConfig::from_env()?;
    let addr: SocketAddr = format!("{}:{}", config.server_host, config.server_port).parse()?;
    let store = Arc::new(JsonSessionStore::new(&config.data_dir));
    let auth_enabled = config.api_auth_token.is_some();
    let api_prefix = config.api_prefix.clone();

    let state = AppState { config, store };
    let app = build_router(state);
    let listener = TcpListener::bind(addr).await?;

    println!(
        "flex-split-backend v{} listening on http://{} | prefix={} | auth_enabled={}",
        env!("CARGO_PKG_VERSION"),
        addr,
        api_prefix,
        auth_enabled
    );

    axum::serve(listener, app)
        .with_graceful_shutdown(shutdown_signal())
        .await?;
    Ok(())
}

#[tokio::main]
async fn main() -> ExitCode {
    match run().await {
        Ok(()) => ExitCode::SUCCESS,
        Err(err) => {
            eprintln!("error: {err}");
            ExitCode::FAILURE
        }
    }
}
