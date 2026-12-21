# Changelog

All notable changes to FlexSplit follow [Semantic Versioning](https://semver.org/) and [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [Unreleased]

### Added
- `axum` HTTP REST API (`/health`, `/program`, `/sessions`, `/sessions/{week}/{day_key}`, `/sync`).
- CORS middleware driven by `CORS_ALLOWED_ORIGINS`.
- Optional constant-time `Authorization: Bearer <API_AUTH_TOKEN>` middleware on data routes.
- Root `VERSION` file and `CHANGELOG.md` for SemVer release tracking.
- Optional `MARKDOWN_EXPORT_DIR` atomic session markdown exporter with path-traversal protection and `POST_SYNC_HOOK` command runner.
- Flutter client scaffold (`app/`) for Windows and Android with profile-agnostic Dart models, offline `SharedPreferences` cache, HTTP sync client, Settings dialog, and Material 3 dark theme.
- Unified multi-profile schedule grid (`ScheduleGridScreen`) with dynamic color-coded profile legend, completion progress bar, responsive week cards, pending-sync indicators, and day preview sheet.
- Interactive session logger (`SessionLoggerScreen`) with day-level profile toggle, per-exercise profile override, exercise swap dialog, previous-week reference hints, collapsible setup cues, structured set parsing, and offline-first save.
- Progression charts screen (`ProgressChartsScreen` using `fl_chart`) with exercise selector, Top Load / Total Reps toggle, multi-profile session summary, and session history list.
- Android manifest updated with `INTERNET` permission, `FlexSplit` label, and `usesCleartextTraffic="true"` for LAN/VPN syncing.

## [0.1.0] - 2026-12-21

### Added
- Initial public repository structure with `.env.example`, `.gitignore`, `README.md`, and generic multi-profile JSON templates.
- Rust backend crate (`flex-split-backend`) with `.env` configuration loader, profile-agnostic `serde` models, `SessionStore` trait, atomic `JsonSessionStore` with UTF-8 BOM tolerance, and LWW UTC `merge_sessions`.
