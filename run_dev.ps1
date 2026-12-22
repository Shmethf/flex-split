param(
    [ValidateSet("all", "backend", "app", "test", "build", "apk", "clean")]
    [string]$Mode = "all",
    [switch]$Release
)

$ErrorActionPreference = "Stop"

# Refresh PATH so newly installed toolchains (such as Flutter) resolve in existing shells.
$machinePath = [Environment]::GetEnvironmentVariable("Path", "Machine")
$userPath = [Environment]::GetEnvironmentVariable("Path", "User")
$env:Path = "$machinePath;$userPath"

$repoRoot = Split-Path -Parent $MyInvocation.MyCommand.Path
$backendDir = Join-Path $repoRoot "backend"
$appDir = Join-Path $repoRoot "app"
$envFile = Join-Path $repoRoot ".env"

function Get-EnvSetting {
    param([string]$Key, [string]$DefaultValue)
    if (Test-Path $envFile) {
        $line = Get-Content $envFile | Where-Object { $_ -match "^$Key=" } | Select-Object -First 1
        if ($line) {
            $value = $line.Substring($Key.Length + 1).Trim()
            if ($value) { return $value }
        }
    }
    return $DefaultValue
}

function Invoke-Checked {
    param([string]$Description, [scriptblock]$Action)
    Write-Host "==> $Description" -ForegroundColor Cyan
    & $Action
    if ($LASTEXITCODE -ne 0) {
        throw "$Description failed with exit code $LASTEXITCODE"
    }
}

$port = Get-EnvSetting -Key "SERVER_PORT" -DefaultValue "8765"
$prefix = (Get-EnvSetting -Key "API_PREFIX" -DefaultValue "/api").TrimEnd("/")
if (-not $prefix.StartsWith("/")) { $prefix = "/$prefix" }
$healthUrl = "http://127.0.0.1:$port$prefix/health"

switch ($Mode) {
    "backend" {
        Push-Location $backendDir
        try {
            if ($Release) {
                Invoke-Checked "Running Rust backend (release)" { cargo run --release }
            } else {
                Invoke-Checked "Running Rust backend (debug)" { cargo run }
            }
        } finally {
            Pop-Location
        }
    }

    "app" {
        Push-Location $appDir
        try {
            Invoke-Checked "Fetching Flutter packages" { flutter pub get }
            if ($Release) {
                Invoke-Checked "Running Flutter Windows app (release)" { flutter run -d windows --release }
            } else {
                Invoke-Checked "Running Flutter Windows app (debug)" { flutter run -d windows }
            }
        } finally {
            Pop-Location
        }
    }

    "all" {
        $cargoProfile = if ($Release) { "release" } else { "debug" }
        Push-Location $backendDir
        try {
            if ($Release) {
                Invoke-Checked "Building Rust backend (release)" { cargo build --release }
            } else {
                Invoke-Checked "Building Rust backend (debug)" { cargo build }
            }
        } finally {
            Pop-Location
        }

        $backendExe = Join-Path $backendDir "target\$cargoProfile\flex-split-backend.exe"
        Write-Host "==> Starting Rust backend ($healthUrl)" -ForegroundColor Cyan
        $backendProc = Start-Process -FilePath $backendExe -WorkingDirectory $repoRoot -PassThru -NoNewWindow

        try {
            $ready = $false
            for ($i = 0; $i -lt 60; $i++) {
                if ($backendProc.HasExited) {
                    throw "Backend process exited unexpectedly with code $($backendProc.ExitCode)"
                }
                try {
                    Invoke-RestMethod -Uri $healthUrl -Method Get -TimeoutSec 1 | Out-Null
                    $ready = $true
                    break
                } catch {
                    Start-Sleep -Milliseconds 500
                }
            }
            if (-not $ready) {
                throw "Backend did not respond on $healthUrl within 30 seconds"
            }
            Write-Host "==> Backend is healthy" -ForegroundColor Green

            Push-Location $appDir
            try {
                Invoke-Checked "Fetching Flutter packages" { flutter pub get }
                if ($Release) {
                    Invoke-Checked "Running Flutter Windows app (release)" { flutter run -d windows --release }
                } else {
                    Invoke-Checked "Running Flutter Windows app (debug)" { flutter run -d windows }
                }
            } finally {
                Pop-Location
            }
        } finally {
            if ($backendProc -and -not $backendProc.HasExited) {
                Write-Host "==> Stopping Rust backend" -ForegroundColor Yellow
                Stop-Process -Id $backendProc.Id -Force
            }
        }
    }

    "test" {
        Push-Location $backendDir
        try {
            Invoke-Checked "Rust fmt check" { cargo fmt --check }
            Invoke-Checked "Rust clippy" { cargo clippy --all-targets -- -D warnings }
            Invoke-Checked "Rust tests" { cargo test }
        } finally {
            Pop-Location
        }

        Push-Location $appDir
        try {
            Invoke-Checked "Dart format check" { dart format --output=none --set-exit-if-changed . }
            Invoke-Checked "Flutter analyze" { flutter analyze }
            Invoke-Checked "Flutter tests" { flutter test }
        } finally {
            Pop-Location
        }
        Write-Host "==> All backend and app checks passed" -ForegroundColor Green
    }

    "build" {
        Push-Location $backendDir
        try {
            Invoke-Checked "Building Rust backend (release)" { cargo build --release }
        } finally {
            Pop-Location
        }

        Push-Location $appDir
        try {
            Invoke-Checked "Fetching Flutter packages" { flutter pub get }
            Invoke-Checked "Building Flutter Windows app (release)" { flutter build windows --release }
        } finally {
            Pop-Location
        }
        Write-Host "==> Release builds complete" -ForegroundColor Green
    }

    "apk" {
        Push-Location $appDir
        try {
            Invoke-Checked "Fetching Flutter packages" { flutter pub get }
            Invoke-Checked "Building Android release APK" { flutter build apk --release }
        } finally {
            Pop-Location
        }
        Write-Host "==> APK ready at app\build\app\outputs\flutter-apk\app-release.apk" -ForegroundColor Green
    }

    "clean" {
        Push-Location $backendDir
        try {
            Invoke-Checked "Cleaning Rust backend target" { cargo clean }
        } finally {
            Pop-Location
        }

        Push-Location $appDir
        try {
            Invoke-Checked "Cleaning Flutter build caches" { flutter clean }
        } finally {
            Pop-Location
        }
        Write-Host "==> Clean complete" -ForegroundColor Green
    }
}
