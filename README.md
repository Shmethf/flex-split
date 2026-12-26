# FlexSplit

A cross-platform workout tracker built with **Flutter** (Windows and Android) and **Rust** (`axum`) for athletes who switch seamlessly between different training setups (Commercial Gym, Calisthenics, Home Gym, Travel, etc.) on one unified schedule with zero blank spreadsheet gaps.

## Why FlexSplit?

This project was born from spreadsheet misery. Trying to track a split while bouncing between gym sessions and calisthenics already left my workout sheets looking like Swiss cheese, with no easy way to tell if I was progressing or accidentally skipping leg day. Then I bought a Vitruvian trainer, and juggling a third setup turned the whole thing into a full-blown tab-switching circus. FlexSplit fixes that with one profile-agnostic grid so you can swap training setups freely without losing your mind (or your PRs).

## Key Ideas

- **Profile-Agnostic Splits:** Define any set of training profiles per program (for example `gym`, `calisthenics`, `home`, or `travel`). Toggle a full day between profiles or override individual exercises on the fly.
- **Offline-First Mobile:** Log workouts offline on Android with local caching, then sync with your desktop server over localhost, home Wi-Fi, or a personal VPN such as Tailscale.
- **Bring Your Own Data:** Store programs and logs locally in human-readable JSON behind a pluggable backend storage trait, with optional markdown export and post-sync hooks configured through `.env`.

## Repository Layout

| Path | Purpose |
| :--- | :--- |
| `.env.example` | Template for server host, port, API prefix, CORS, auth token, and optional sync hooks |
| `run_dev.ps1` | Single PowerShell script to run, test, and build backend + app |
| `dev_launcher.ps1` | Native Windows WPF GUI launcher wrapping `run_dev.ps1` actions |
| `FlexSplit Dev.bat` | Double-clickable shortcut that opens `dev_launcher.ps1` |
| `data/program.example.json` | Generic template for multi-profile training programs |
| `data/workout_log.example.json` | Generic template for logged workout sessions |

> Real `data/program.json`, `data/workout_log.json`, `.env`, and `.env.local` files are gitignored so personal logs, local network config, and private program sheets stay local-only.

## Quickstart

### 1. Copy the environment and data templates

**Windows (PowerShell):**
```powershell
Copy-Item .env.example .env
Copy-Item data/program.example.json data/program.json
Copy-Item data/workout_log.example.json data/workout_log.json
```

**Linux / macOS (bash/zsh):**
```bash
cp .env.example .env
cp data/program.example.json data/program.json
cp data/workout_log.example.json data/workout_log.json
```

### 2. Configure `.env`

Edit ports (`SERVER_PORT`), route prefix (`API_PREFIX`), CORS origins, optional `API_AUTH_TOKEN`, `MARKDOWN_EXPORT_DIR`, and `POST_SYNC_HOOK` inside `.env`.

### 3. Run the backend and app

**Windows (GUI Launcher):**
Double-click `FlexSplit Dev.bat` (or run `.\dev_launcher.ps1`) to open the desktop launcher with buttons to start the server, start the app, run tests, build binaries, and view live logs.

**Windows (PowerShell):**
```powershell
.\run_dev.ps1                 # Start backend + Flutter Windows app together
.\run_dev.ps1 -Mode backend   # Rust API server only
.\run_dev.ps1 -Mode app       # Flutter Windows client only
.\run_dev.ps1 -Mode test      # Full Rust + Flutter lint, format, and test gate
.\run_dev.ps1 -Mode build     # Release builds for backend + Windows desktop
.\run_dev.ps1 -Mode apk       # Android release APK
.\run_dev.ps1 -Mode clean     # Remove Rust target and Flutter build caches
```

**Linux / macOS (bash/zsh):**
```bash
# Terminal 1: Rust backend
cd backend && cargo run

# Terminal 2: Flutter desktop client (or build Android APK)
cd app && flutter pub get
flutter run -d linux          # or: flutter run -d macos
flutter build apk --release   # Android release APK
```

To run checks manually on Linux / macOS:
```bash
(cd backend && cargo fmt --check && cargo clippy --all-targets -- -D warnings && cargo test)
(cd app && dart format --output=none --set-exit-if-changed . && flutter analyze && flutter test)
```
