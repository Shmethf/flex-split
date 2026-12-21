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
| `data/program.example.json` | Generic template for multi-profile training programs |
| `data/workout_log.example.json` | Generic template for logged workout sessions |

> Real `data/program.json`, `data/workout_log.json`, `.env`, and `.env.local` files are gitignored so personal logs, local network config, and private program sheets stay local-only.

## Quickstart

1. Copy the environment and data templates:
   ```powershell
   Copy-Item .env.example .env
   Copy-Item data/program.example.json data/program.json
   Copy-Item data/workout_log.example.json data/workout_log.json
   ```

2. Configure ports, route prefix (`API_PREFIX`), CORS, optional `API_AUTH_TOKEN`, `MARKDOWN_EXPORT_DIR`, and `POST_SYNC_HOOK` in `.env`.

3. Start the Rust sync server (once `backend/` is scaffolded):
   ```powershell
   cd backend
   cargo run --release
   ```

4. Run the Flutter client on Windows or build the Android APK (once `app/` is scaffolded):
   ```powershell
   cd app
   flutter run -d windows
   flutter build apk --release
   ```
