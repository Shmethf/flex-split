use std::collections::BTreeMap;
use std::sync::Arc;

use axum::extract::{Path, Request, State};
use axum::http::header::{AUTHORIZATION, CONTENT_TYPE};
use axum::http::{HeaderValue, Method, StatusCode};
use axum::middleware::{self, Next};
use axum::response::{IntoResponse, Response};
use axum::routing::{get, post};
use axum::{Json, Router};
use chrono::{DateTime, Utc};
use serde::{Deserialize, Serialize};
use tower_http::cors::{Any, CorsLayer};

use crate::config::AppConfig;
use crate::error::StoreError;
use crate::hooks::SyncHooks;
use crate::models::{ProgramData, SessionRecord, WorkoutLog};
use crate::store::SessionStore;

#[derive(Clone)]
pub struct AppState {
    pub config: AppConfig,
    pub store: Arc<dyn SessionStore>,
}

#[derive(Debug, Serialize, Deserialize, PartialEq, Eq)]
pub struct HealthResponse {
    pub status: String,
    pub service: String,
    pub version: String,
    pub server_time: DateTime<Utc>,
}

#[derive(Debug, Serialize, Deserialize, PartialEq)]
pub struct SaveSessionResponse {
    pub session: SessionRecord,
    pub hook_executed: bool,
}

#[derive(Debug, Serialize, Deserialize, PartialEq, Eq)]
pub struct DeleteSessionResponse {
    pub deleted: bool,
    pub session_key: String,
}

#[derive(Debug, Serialize, Deserialize, PartialEq)]
pub struct SyncRequest {
    pub client_sessions: BTreeMap<String, SessionRecord>,
}

#[derive(Debug, Serialize, Deserialize, PartialEq)]
pub struct SyncResponse {
    pub merged_sessions: BTreeMap<String, SessionRecord>,
    pub updated_on_server: Vec<String>,
    pub hook_executed: bool,
}

#[derive(Debug, Serialize, Deserialize, PartialEq, Eq)]
struct ErrorBody {
    error: String,
}

#[derive(Debug)]
pub enum ApiError {
    BadRequest(String),
    Unauthorized(String),
    NotFound(String),
    Unprocessable(String),
    Internal(String),
}

impl From<StoreError> for ApiError {
    fn from(err: StoreError) -> Self {
        match err {
            StoreError::NotFound(msg) => Self::NotFound(msg),
            StoreError::InvalidInput(msg) => Self::Unprocessable(msg),
            StoreError::Io(e) => Self::Internal(e.to_string()),
            StoreError::Json(e) => Self::Internal(e.to_string()),
            StoreError::Config(msg) => Self::Internal(msg),
        }
    }
}

impl IntoResponse for ApiError {
    fn into_response(self) -> Response {
        let (status, message) = match self {
            Self::BadRequest(msg) => (StatusCode::BAD_REQUEST, msg),
            Self::Unauthorized(msg) => (StatusCode::UNAUTHORIZED, msg),
            Self::NotFound(msg) => (StatusCode::NOT_FOUND, msg),
            Self::Unprocessable(msg) => (StatusCode::UNPROCESSABLE_ENTITY, msg),
            Self::Internal(msg) => (StatusCode::INTERNAL_SERVER_ERROR, msg),
        };
        (status, Json(ErrorBody { error: message })).into_response()
    }
}

pub fn build_router(state: AppState) -> Router {
    let cors = build_cors_layer(&state.config.cors_allowed_origins);

    let protected = Router::new()
        .route("/program", get(get_program).put(put_program))
        .route("/sessions", get(get_sessions))
        .route(
            "/sessions/{week}/{day_key}",
            get(get_session).put(put_session).delete(delete_session),
        )
        .route("/sync", post(sync_sessions))
        .route_layer(middleware::from_fn_with_state(
            state.clone(),
            require_bearer_auth,
        ));

    let api_routes = Router::new().route("/health", get(health)).merge(protected);

    let prefix = state.config.api_prefix.as_str();
    let app = if prefix == "/" {
        api_routes
    } else {
        Router::new().nest(prefix, api_routes)
    };

    app.layer(cors).with_state(state)
}

fn build_cors_layer(origins: &[String]) -> CorsLayer {
    let base = CorsLayer::new()
        .allow_methods([
            Method::GET,
            Method::PUT,
            Method::POST,
            Method::DELETE,
            Method::OPTIONS,
        ])
        .allow_headers([AUTHORIZATION, CONTENT_TYPE]);

    if origins.iter().any(|o| o == "*") {
        return base.allow_origin(Any);
    }

    let parsed: Vec<HeaderValue> = origins
        .iter()
        .filter_map(|origin| HeaderValue::from_str(origin).ok())
        .collect();

    if parsed.is_empty() {
        base
    } else {
        base.allow_origin(parsed)
    }
}

fn constant_time_eq(a: &[u8], b: &[u8]) -> bool {
    if a.len() != b.len() {
        return false;
    }
    let mut diff = 0u8;
    for (&x, &y) in a.iter().zip(b.iter()) {
        diff |= x ^ y;
    }
    diff == 0
}

async fn require_bearer_auth(
    State(state): State<AppState>,
    req: Request,
    next: Next,
) -> Result<Response, ApiError> {
    let Some(expected) = state.config.api_auth_token.as_deref() else {
        return Ok(next.run(req).await);
    };

    let header_val = req
        .headers()
        .get(AUTHORIZATION)
        .and_then(|v| v.to_str().ok());

    let provided = header_val.and_then(|h| {
        let mut parts = h.splitn(2, ' ');
        let scheme = parts.next()?;
        let token = parts.next()?.trim();
        if scheme.eq_ignore_ascii_case("Bearer") && !token.is_empty() {
            Some(token)
        } else {
            None
        }
    });

    match provided {
        Some(token) if constant_time_eq(token.as_bytes(), expected.as_bytes()) => {
            Ok(next.run(req).await)
        }
        _ => Err(ApiError::Unauthorized(
            "missing or invalid bearer token".to_string(),
        )),
    }
}

async fn health() -> Json<HealthResponse> {
    Json(HealthResponse {
        status: "ok".to_string(),
        service: "flex-split-backend".to_string(),
        version: env!("CARGO_PKG_VERSION").to_string(),
        server_time: Utc::now(),
    })
}

async fn get_program(State(state): State<AppState>) -> Result<Json<ProgramData>, ApiError> {
    let program = state.store.load_program()?;
    Ok(Json(program))
}

async fn put_program(
    State(state): State<AppState>,
    Json(program): Json<ProgramData>,
) -> Result<Json<ProgramData>, ApiError> {
    let saved = state.store.save_program(program)?;
    Ok(Json(saved))
}

async fn get_sessions(State(state): State<AppState>) -> Result<Json<WorkoutLog>, ApiError> {
    let log = state.store.load_workout_log()?;
    Ok(Json(log))
}

async fn get_session(
    State(state): State<AppState>,
    Path((week, day_key)): Path<(u32, String)>,
) -> Result<Json<SessionRecord>, ApiError> {
    match state.store.get_session(week, &day_key)? {
        Some(record) => Ok(Json(record)),
        None => Err(ApiError::NotFound("session not found".to_string())),
    }
}

async fn put_session(
    State(state): State<AppState>,
    Path((week, day_key)): Path<(u32, String)>,
    Json(session): Json<SessionRecord>,
) -> Result<Json<SaveSessionResponse>, ApiError> {
    if session.week != week || session.day_key.trim() != day_key.trim() {
        return Err(ApiError::BadRequest(format!(
            "path ({week}, '{day_key}') does not match payload ({}, '{}')",
            session.week, session.day_key
        )));
    }
    let saved = state.store.upsert_session(session)?;
    let hook_executed = SyncHooks::from_config(&state.config)
        .run_after_mutation(std::slice::from_ref(&saved))
        .await?;
    Ok(Json(SaveSessionResponse {
        session: saved,
        hook_executed,
    }))
}

async fn delete_session(
    State(state): State<AppState>,
    Path((week, day_key)): Path<(u32, String)>,
) -> Result<Json<DeleteSessionResponse>, ApiError> {
    let trimmed_day = day_key.trim();
    if let Some(removed) = state.store.delete_session(week, trimmed_day)? {
        SyncHooks::from_config(&state.config)
            .run_after_delete(&removed)
            .await?;
        Ok(Json(DeleteSessionResponse {
            deleted: true,
            session_key: format!("w{week}_{trimmed_day}"),
        }))
    } else {
        Err(ApiError::NotFound("session not found".to_string()))
    }
}

async fn sync_sessions(
    State(state): State<AppState>,
    Json(payload): Json<SyncRequest>,
) -> Result<Json<SyncResponse>, ApiError> {
    let outcome = state.store.merge_sessions(payload.client_sessions)?;
    let updated_records: Vec<SessionRecord> = outcome
        .updated_on_server
        .iter()
        .filter_map(|key| outcome.merged_sessions.get(key).cloned())
        .collect();
    let hook_executed = SyncHooks::from_config(&state.config)
        .run_after_mutation(&updated_records)
        .await?;
    Ok(Json(SyncResponse {
        merged_sessions: outcome.merged_sessions,
        updated_on_server: outcome.updated_on_server,
        hook_executed,
    }))
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::path::PathBuf;

    use axum::body::Body;
    use axum::http::Request as HttpRequest;
    use http_body_util::BodyExt;
    use tempfile::tempdir;
    use tower::ServiceExt;

    use crate::store::JsonSessionStore;

    fn test_state(data_dir: PathBuf, api_prefix: &str, auth_token: Option<&str>) -> AppState {
        let config = AppConfig {
            server_host: "127.0.0.1".to_string(),
            server_port: 8765,
            api_prefix: api_prefix.to_string(),
            cors_allowed_origins: vec!["http://localhost:8765".to_string()],
            api_auth_token: auth_token.map(str::to_string),
            base_dir: data_dir.clone(),
            data_dir: data_dir.clone(),
            markdown_export_dir: None,
            post_sync_hook: None,
        };
        AppState {
            config,
            store: Arc::new(JsonSessionStore::new(data_dir)),
        }
    }

    fn sample_session(week: u32, day_key: &str, profile: &str, ts: &str) -> SessionRecord {
        SessionRecord {
            week,
            day_key: day_key.to_string(),
            profile: profile.to_string(),
            date: "2026-01-05".to_string(),
            start_time: Some("18:00".to_string()),
            updated_at: ts.parse::<DateTime<Utc>>().expect("valid timestamp"),
            session_notes: None,
            exercises: Vec::new(),
        }
    }

    async fn read_json<T: for<'de> Deserialize<'de>>(resp: Response) -> T {
        let bytes = resp.into_body().collect().await.unwrap().to_bytes();
        serde_json::from_slice(&bytes).expect("response body should be valid JSON")
    }

    #[tokio::test]
    async fn health_returns_ok_and_version_without_auth() {
        let dir = tempdir().unwrap();
        let app = build_router(test_state(dir.path().to_path_buf(), "/api", Some("secret")));

        let resp = app
            .oneshot(
                HttpRequest::builder()
                    .uri("/api/health")
                    .body(Body::empty())
                    .unwrap(),
            )
            .await
            .unwrap();

        assert_eq!(resp.status(), StatusCode::OK);
        let body: HealthResponse = read_json(resp).await;
        assert_eq!(body.status, "ok");
        assert_eq!(body.service, "flex-split-backend");
        assert_eq!(body.version, env!("CARGO_PKG_VERSION"));
    }

    #[tokio::test]
    async fn auth_middleware_guards_data_routes() {
        let dir = tempdir().unwrap();
        let state = test_state(dir.path().to_path_buf(), "/api", Some("top-secret"));

        let no_header = build_router(state.clone())
            .oneshot(
                HttpRequest::builder()
                    .uri("/api/sessions")
                    .body(Body::empty())
                    .unwrap(),
            )
            .await
            .unwrap();
        assert_eq!(no_header.status(), StatusCode::UNAUTHORIZED);

        let wrong_token = build_router(state.clone())
            .oneshot(
                HttpRequest::builder()
                    .uri("/api/sessions")
                    .header(AUTHORIZATION, "Bearer wrong-token")
                    .body(Body::empty())
                    .unwrap(),
            )
            .await
            .unwrap();
        assert_eq!(wrong_token.status(), StatusCode::UNAUTHORIZED);

        let valid_token = build_router(state)
            .oneshot(
                HttpRequest::builder()
                    .uri("/api/sessions")
                    .header(AUTHORIZATION, "Bearer top-secret")
                    .body(Body::empty())
                    .unwrap(),
            )
            .await
            .unwrap();
        assert_eq!(valid_token.status(), StatusCode::OK);
    }

    #[tokio::test]
    async fn put_and_get_session_and_reject_path_mismatch() {
        let dir = tempdir().unwrap();
        let state = test_state(dir.path().to_path_buf(), "/api", None);
        let session = sample_session(1, "upper1", "calisthenics", "2026-01-05T10:00:00Z");

        let mismatch_resp = build_router(state.clone())
            .oneshot(
                HttpRequest::builder()
                    .method(Method::PUT)
                    .uri("/api/sessions/2/upper1")
                    .header(CONTENT_TYPE, "application/json")
                    .body(Body::from(serde_json::to_vec(&session).unwrap()))
                    .unwrap(),
            )
            .await
            .unwrap();
        assert_eq!(mismatch_resp.status(), StatusCode::BAD_REQUEST);

        let put_resp = build_router(state.clone())
            .oneshot(
                HttpRequest::builder()
                    .method(Method::PUT)
                    .uri("/api/sessions/1/upper1")
                    .header(CONTENT_TYPE, "application/json")
                    .body(Body::from(serde_json::to_vec(&session).unwrap()))
                    .unwrap(),
            )
            .await
            .unwrap();
        assert_eq!(put_resp.status(), StatusCode::OK);
        let saved: SaveSessionResponse = read_json(put_resp).await;
        assert_eq!(saved.session, session);
        assert!(!saved.hook_executed);

        let get_resp = build_router(state)
            .oneshot(
                HttpRequest::builder()
                    .uri("/api/sessions/1/upper1")
                    .body(Body::empty())
                    .unwrap(),
            )
            .await
            .unwrap();
        assert_eq!(get_resp.status(), StatusCode::OK);
        let fetched: SessionRecord = read_json(get_resp).await;
        assert_eq!(fetched, session);
    }

    #[tokio::test]
    async fn sync_merges_newer_client_and_keeps_newer_server() {
        let dir = tempdir().unwrap();
        let state = test_state(dir.path().to_path_buf(), "/api", None);
        state
            .store
            .upsert_session(sample_session(1, "upper1", "gym", "2026-01-05T12:00:00Z"))
            .unwrap();
        state
            .store
            .upsert_session(sample_session(1, "lower1", "gym", "2026-01-05T10:00:00Z"))
            .unwrap();

        let mut client_sessions = BTreeMap::new();
        client_sessions.insert(
            "w1_upper1".to_string(),
            sample_session(1, "upper1", "calisthenics", "2026-01-05T11:00:00Z"),
        );
        client_sessions.insert(
            "w1_lower1".to_string(),
            sample_session(1, "lower1", "calisthenics", "2026-01-05T13:00:00Z"),
        );

        let resp = build_router(state)
            .oneshot(
                HttpRequest::builder()
                    .method(Method::POST)
                    .uri("/api/sync")
                    .header(CONTENT_TYPE, "application/json")
                    .body(Body::from(
                        serde_json::to_vec(&SyncRequest { client_sessions }).unwrap(),
                    ))
                    .unwrap(),
            )
            .await
            .unwrap();

        assert_eq!(resp.status(), StatusCode::OK);
        let body: SyncResponse = read_json(resp).await;
        assert_eq!(body.updated_on_server, vec!["w1_lower1"]);
        assert_eq!(body.merged_sessions["w1_upper1"].profile, "gym");
        assert_eq!(body.merged_sessions["w1_lower1"].profile, "calisthenics");
    }

    #[tokio::test]
    async fn supports_custom_api_prefix() {
        let dir = tempdir().unwrap();
        let app = build_router(test_state(dir.path().to_path_buf(), "/v2/flex", None));

        let resp = app
            .oneshot(
                HttpRequest::builder()
                    .uri("/v2/flex/health")
                    .body(Body::empty())
                    .unwrap(),
            )
            .await
            .unwrap();
        assert_eq!(resp.status(), StatusCode::OK);
    }

    #[tokio::test]
    async fn put_session_runs_markdown_export_hook_when_configured() {
        let dir = tempdir().unwrap();
        let export_dir = dir.path().join("exports");
        let mut state = test_state(dir.path().to_path_buf(), "/api", None);
        state.config.markdown_export_dir = Some(export_dir.clone());

        let session = sample_session(1, "upper1", "calisthenics", "2026-01-05T10:00:00Z");
        let resp = build_router(state)
            .oneshot(
                HttpRequest::builder()
                    .method(Method::PUT)
                    .uri("/api/sessions/1/upper1")
                    .header(CONTENT_TYPE, "application/json")
                    .body(Body::from(serde_json::to_vec(&session).unwrap()))
                    .unwrap(),
            )
            .await
            .unwrap();

        assert_eq!(resp.status(), StatusCode::OK);
        let saved: SaveSessionResponse = read_json(resp).await;
        assert!(saved.hook_executed);
        assert!(export_dir
            .join("calisthenics")
            .join("logs")
            .join("2026-01-05_upper1.md")
            .exists());
    }

    #[tokio::test]
    async fn delete_session_removes_record_and_returns_404_when_missing() {
        let dir = tempdir().unwrap();
        let state = test_state(dir.path().to_path_buf(), "/api", None);
        let session = sample_session(1, "upper1", "gym", "2026-01-05T10:00:00Z");
        state.store.upsert_session(session).unwrap();

        let del_resp = build_router(state.clone())
            .oneshot(
                HttpRequest::builder()
                    .method(Method::DELETE)
                    .uri("/api/sessions/1/upper1")
                    .body(Body::empty())
                    .unwrap(),
            )
            .await
            .unwrap();
        assert_eq!(del_resp.status(), StatusCode::OK);
        let body: DeleteSessionResponse = read_json(del_resp).await;
        assert!(body.deleted);
        assert_eq!(body.session_key, "w1_upper1");

        let get_resp = build_router(state.clone())
            .oneshot(
                HttpRequest::builder()
                    .uri("/api/sessions/1/upper1")
                    .body(Body::empty())
                    .unwrap(),
            )
            .await
            .unwrap();
        assert_eq!(get_resp.status(), StatusCode::NOT_FOUND);

        let del_again = build_router(state)
            .oneshot(
                HttpRequest::builder()
                    .method(Method::DELETE)
                    .uri("/api/sessions/1/upper1")
                    .body(Body::empty())
                    .unwrap(),
            )
            .await
            .unwrap();
        assert_eq!(del_again.status(), StatusCode::NOT_FOUND);
    }

    #[tokio::test]
    async fn delete_session_removes_exported_markdown_file() {
        let dir = tempdir().unwrap();
        let export_dir = dir.path().join("exports");
        let mut state = test_state(dir.path().to_path_buf(), "/api", None);
        state.config.markdown_export_dir = Some(export_dir.clone());
        let session = sample_session(1, "upper2", "vitruvian", "2026-01-05T10:00:00Z");

        let put_resp = build_router(state.clone())
            .oneshot(
                HttpRequest::builder()
                    .method(Method::PUT)
                    .uri("/api/sessions/1/upper2")
                    .header(CONTENT_TYPE, "application/json")
                    .body(Body::from(serde_json::to_vec(&session).unwrap()))
                    .unwrap(),
            )
            .await
            .unwrap();
        assert_eq!(put_resp.status(), StatusCode::OK);

        let exported_path = export_dir
            .join("vitruvian")
            .join("logs")
            .join("2026-01-05_upper2.md");
        assert!(exported_path.exists());

        let del_resp = build_router(state)
            .oneshot(
                HttpRequest::builder()
                    .method(Method::DELETE)
                    .uri("/api/sessions/1/upper2")
                    .body(Body::empty())
                    .unwrap(),
            )
            .await
            .unwrap();
        assert_eq!(del_resp.status(), StatusCode::OK);
        assert!(!exported_path.exists());
    }

    #[tokio::test]
    async fn put_program_validates_and_persists() {
        use crate::models::{DaySpec, ProfileSpec, WeekSpec};

        let dir = tempdir().unwrap();
        let state = test_state(dir.path().to_path_buf(), "/api", None);

        let invalid = ProgramData {
            schema_version: 1,
            program_name: "".to_string(),
            available_profiles: Vec::new(),
            weeks: Vec::new(),
        };
        let bad_resp = build_router(state.clone())
            .oneshot(
                HttpRequest::builder()
                    .method(Method::PUT)
                    .uri("/api/program")
                    .header(CONTENT_TYPE, "application/json")
                    .body(Body::from(serde_json::to_vec(&invalid).unwrap()))
                    .unwrap(),
            )
            .await
            .unwrap();
        assert_eq!(bad_resp.status(), StatusCode::UNPROCESSABLE_ENTITY);

        let valid = ProgramData {
            schema_version: 1,
            program_name: "Strength Split".to_string(),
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
        let put_resp = build_router(state.clone())
            .oneshot(
                HttpRequest::builder()
                    .method(Method::PUT)
                    .uri("/api/program")
                    .header(CONTENT_TYPE, "application/json")
                    .body(Body::from(serde_json::to_vec(&valid).unwrap()))
                    .unwrap(),
            )
            .await
            .unwrap();
        assert_eq!(put_resp.status(), StatusCode::OK);

        let get_resp = build_router(state)
            .oneshot(
                HttpRequest::builder()
                    .uri("/api/program")
                    .body(Body::empty())
                    .unwrap(),
            )
            .await
            .unwrap();
        assert_eq!(get_resp.status(), StatusCode::OK);
        let fetched: ProgramData = read_json(get_resp).await;
        assert_eq!(fetched, valid);
    }
}
