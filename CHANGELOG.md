# Changelog

All notable changes to FlexSplit follow [Semantic Versioning](https://semver.org/) and [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [Unreleased]

## [1.3.0] - 2026-12-22

### Added
- **In-App Program Editor (`ProgramEditorScreen`):** Edit program name, add/remove training profiles, duplicate/delete weeks, add days, add/edit/reorder/delete exercises with cues and substitutions, and guard unsaved changes with `PopScope` and `Esc` dismissal.
- **Program Save API (`PUT {API_PREFIX}/program`):** Backend validation (`ProgramData::validate`) and atomic write (`program.json.tmp` to `program.json`) synced with the Flutter client.
- **Program JSON Import / Export:** In-editor dialog to inspect, copy, validate, and apply raw `program.json` payloads.
- **Windows Maximized Launch:** Updated the Windows runner to open maximized (`SW_SHOWMAXIMIZED`) with the window title `FlexSplit`.

## [1.2.0] - 2026-12-22

### Added
- **Exercise Stat Strip:** Added Best Load, Best Volume, Est. 1RM, Est. 3RM, and Est. 5RM tiles (Epley and inverse Epley estimates) above the chart for weighted lifts, with Best Reps and Sessions for bodyweight movements.
- **Volume Chart Mode & PR Detection:** Added **Volume (kg)** chart toggle alongside **Top Load (kg)** and **Total Reps**, gold `PR` badges in exercise history, and `New PR:` callouts in the save snackbar when beating a previous best.
- **Training Overview Metrics:** Added consecutive active-week streak pill, planned session completion bar, and percentage breakdowns on profile chips.

## [1.1.0] - 2026-12-22

### Added
- **Delete Session (`DELETE {API_PREFIX}/sessions/{week}/{day_key}`):** Rust backend endpoint, `SessionStore::delete_session`, and CORS `DELETE` support, paired with an offline-safe pending delete queue and confirmation-gated **Clear session** button in Flutter.
- **Unsaved-Changes Guard:** `PopScope` back guard with a **Discard unsaved changes?** dialog on `SessionLoggerScreen`.
- **Rest Timer Completion Alert:** Haptic feedback, green `Rest Done!` card highlight, `Dismiss` chip, and snackbar when the countdown reaches `00:00`.
- **Quick Load Steppers:** Compact `-2.5 kg` and `+2.5 kg` chips with unit preservation and zero clamping.
- **Repo Line-Ending Hygiene:** `.gitattributes` pinning LF line endings for Flutter generated Windows plugin files.

### Fixed
- **Escape Key Dismissal:** Added `Focus(autofocus: true)` inside `CallbackShortcuts` across `SettingsDialog`, Add Exercise, Swap Exercise, and `SessionLoggerScreen`, and synced dirty state via `_markDirty()` so `Esc` closes clean screens immediately and triggers the discard prompt when edits are unsaved.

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
