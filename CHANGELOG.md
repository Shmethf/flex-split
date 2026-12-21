# Changelog

All notable changes to FlexSplit follow [Semantic Versioning](https://semver.org/) and [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [Unreleased]

## [1.0.0] - 2026-12-21

### Added
- **Rust Sync Backend (`backend/`):**
  - `.env`-driven `AppConfig` loader (host, port, `API_PREFIX`, CORS, optional `API_AUTH_TOKEN`, `DATA_DIR`, optional sync hooks).
  - Profile-agnostic `serde` models, `SessionStore` trait, atomic `JsonSessionStore` with UTF-8 BOM tolerance, and LWW UTC `merge_sessions`.
  - `axum` HTTP REST API (`/health`, `/program`, `/sessions`, `/sessions/{week}/{day_key}`, `/sync`) with CORS and constant-time `Bearer` token middleware.
  - Optional `MARKDOWN_EXPORT_DIR` atomic session markdown exporter with path-traversal protection and `POST_SYNC_HOOK` command runner.
- **Flutter Client (`app/`, Windows + Android):**
  - Offline-first `SharedPreferences` cache, Bearer-authenticated HTTP client with 6-second timeout, and color-coded **Test Connection** auth check in Settings.
  - Unified multi-profile schedule grid (`ScheduleGridScreen`) with **Up Next** quick-start card, pull-to-refresh sync, dynamic color-coded legend, completion bar, responsive week cards, and pending-sync dot.
  - Interactive session logger (`SessionLoggerScreen`) with built-in rest timer (`90s`/`2m`/`3m`), native date/time pickers, `YYYY-MM-DD` date validation, desktop `Esc` dialog dismissal, day-level profile toggle, per-exercise profile override, swap dialog, add/remove exercise, tap-to-fill previous-week hints, collapsible cues, and set parsing.
  - Progression charts screen (`ProgressChartsScreen` via `fl_chart`) with smart weighted-exercise default, automatic bodyweight Total Reps fallback, overflow-safe history rows, exercise dropdown, and profile summary chips.
  - Android `AndroidManifest.xml` configured with `INTERNET`, `FlexSplit` label, and `usesCleartextTraffic="true"` for LAN/VPN syncing.
- **Developer Experience & Docs:**
  - `run_dev.ps1` PowerShell script for launching backend + app together, running the full test gate, and building release Windows/Android artifacts.
  - Cross-platform Quickstart in `README.md` (Windows PowerShell and Linux/macOS bash/zsh).

## [0.1.0] - 2026-12-21

### Added
- Initial public repository structure with `.env.example`, `.gitignore`, `README.md`, and generic multi-profile JSON templates.
- Initial `flex-split-backend` core config, models, and atomic JSON session store.
