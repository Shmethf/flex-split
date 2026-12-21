use std::env;
use std::path::{Path, PathBuf};

use crate::error::StoreError;

const DEFAULT_HOST: &str = "0.0.0.0";
const DEFAULT_PORT: u16 = 8765;
const DEFAULT_API_PREFIX: &str = "/api";
const DEFAULT_DATA_DIR: &str = "./data";

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct AppConfig {
    pub server_host: String,
    pub server_port: u16,
    pub api_prefix: String,
    pub cors_allowed_origins: Vec<String>,
    pub api_auth_token: Option<String>,
    pub base_dir: PathBuf,
    pub data_dir: PathBuf,
    pub markdown_export_dir: Option<PathBuf>,
    pub post_sync_hook: Option<String>,
}

impl AppConfig {
    pub fn from_env() -> Result<Self, StoreError> {
        let base_dir = load_dotenv_and_base_dir();
        let mut config = Self::from_lookup(|key| env::var(key).ok())?;
        config.base_dir = base_dir.clone();
        if config.data_dir.is_relative() {
            config.data_dir = base_dir.join(config.data_dir);
        }
        if let Some(ref export_dir) = config.markdown_export_dir {
            if export_dir.is_relative() {
                config.markdown_export_dir = Some(base_dir.join(export_dir));
            }
        }
        Ok(config)
    }

    pub fn from_lookup<F>(lookup: F) -> Result<Self, StoreError>
    where
        F: Fn(&str) -> Option<String>,
    {
        let server_host =
            lookup_non_empty(&lookup, "SERVER_HOST").unwrap_or_else(|| DEFAULT_HOST.to_string());

        let server_port = match lookup_non_empty(&lookup, "SERVER_PORT") {
            Some(raw) => raw
                .parse::<u16>()
                .map_err(|err| StoreError::Config(format!("invalid SERVER_PORT '{raw}': {err}")))?,
            None => DEFAULT_PORT,
        };

        let raw_prefix = lookup_non_empty(&lookup, "API_PREFIX")
            .unwrap_or_else(|| DEFAULT_API_PREFIX.to_string());
        let api_prefix = normalize_api_prefix(&raw_prefix);

        let cors_allowed_origins = lookup_non_empty(&lookup, "CORS_ALLOWED_ORIGINS")
            .map(|raw| {
                raw.split(',')
                    .map(str::trim)
                    .filter(|s| !s.is_empty())
                    .map(str::to_string)
                    .collect::<Vec<_>>()
            })
            .unwrap_or_default();

        let api_auth_token = lookup_non_empty(&lookup, "API_AUTH_TOKEN");

        let data_dir = lookup_non_empty(&lookup, "DATA_DIR")
            .map(PathBuf::from)
            .unwrap_or_else(|| PathBuf::from(DEFAULT_DATA_DIR));

        let markdown_export_dir =
            lookup_non_empty(&lookup, "MARKDOWN_EXPORT_DIR").map(PathBuf::from);
        let post_sync_hook = lookup_non_empty(&lookup, "POST_SYNC_HOOK");

        Ok(Self {
            server_host,
            server_port,
            api_prefix,
            cors_allowed_origins,
            api_auth_token,
            base_dir: PathBuf::from("."),
            data_dir,
            markdown_export_dir,
            post_sync_hook,
        })
    }
}

fn lookup_non_empty<F>(lookup: &F, key: &str) -> Option<String>
where
    F: Fn(&str) -> Option<String>,
{
    lookup(key)
        .map(|v| v.trim().to_string())
        .filter(|v| !v.is_empty())
}

fn normalize_api_prefix(raw: &str) -> String {
    let trimmed = raw.trim();
    if trimmed.is_empty() || trimmed == "/" {
        return "/".to_string();
    }
    let with_leading = if trimmed.starts_with('/') {
        trimmed.to_string()
    } else {
        format!("/{trimmed}")
    };
    let normalized = with_leading.trim_end_matches('/');
    if normalized.is_empty() {
        "/".to_string()
    } else {
        normalized.to_string()
    }
}

fn load_dotenv_and_base_dir() -> PathBuf {
    let cwd = env::current_dir().unwrap_or_else(|_| PathBuf::from("."));
    let direct_env = cwd.join(".env");
    if direct_env.is_file() {
        let _ = dotenvy::from_path(&direct_env);
        return cwd;
    }
    let parent_env = cwd.join("..").join(".env");
    if parent_env.is_file() {
        let _ = dotenvy::from_path(&parent_env);
        return parent_env.parent().map(Path::to_path_buf).unwrap_or(cwd);
    }
    let _ = dotenvy::dotenv();
    cwd
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::collections::HashMap;

    fn map_lookup(pairs: &[(&str, &str)]) -> impl Fn(&str) -> Option<String> {
        let map: HashMap<String, String> = pairs
            .iter()
            .map(|(k, v)| ((*k).to_string(), (*v).to_string()))
            .collect();
        move |key: &str| map.get(key).cloned()
    }

    #[test]
    fn uses_defaults_when_env_is_empty() {
        let config = AppConfig::from_lookup(map_lookup(&[])).expect("default config should parse");
        assert_eq!(config.server_host, "0.0.0.0");
        assert_eq!(config.server_port, 8765);
        assert_eq!(config.api_prefix, "/api");
        assert!(config.cors_allowed_origins.is_empty());
        assert_eq!(config.api_auth_token, None);
        assert_eq!(config.data_dir, PathBuf::from("./data"));
        assert_eq!(config.markdown_export_dir, None);
        assert_eq!(config.post_sync_hook, None);
    }

    #[test]
    fn normalizes_api_prefix_and_optional_values() {
        let config = AppConfig::from_lookup(map_lookup(&[
            ("SERVER_PORT", "9001"),
            ("API_PREFIX", "v1/flex/"),
            (
                "CORS_ALLOWED_ORIGINS",
                " http://a.local , , http://b.local ",
            ),
            ("API_AUTH_TOKEN", "   "),
            ("MARKDOWN_EXPORT_DIR", ""),
            ("POST_SYNC_HOOK", "echo synced"),
        ]))
        .expect("valid config should parse");

        assert_eq!(config.server_port, 9001);
        assert_eq!(config.api_prefix, "/v1/flex");
        assert_eq!(
            config.cors_allowed_origins,
            vec!["http://a.local".to_string(), "http://b.local".to_string()]
        );
        assert_eq!(config.api_auth_token, None);
        assert_eq!(config.markdown_export_dir, None);
        assert_eq!(config.post_sync_hook.as_deref(), Some("echo synced"));
    }

    #[test]
    fn keeps_non_empty_auth_token() {
        let config = AppConfig::from_lookup(map_lookup(&[("API_AUTH_TOKEN", "secret-token")]))
            .expect("config with token should parse");
        assert_eq!(config.api_auth_token.as_deref(), Some("secret-token"));
    }

    #[test]
    fn rejects_invalid_server_port() {
        let err = AppConfig::from_lookup(map_lookup(&[("SERVER_PORT", "not-a-port")]))
            .expect_err("invalid port should fail");
        assert!(matches!(err, StoreError::Config(_)));
    }
}
