param(
    [switch]$SelfTest
)

$ErrorActionPreference = "Stop"

if (-not $SelfTest -and [System.Threading.Thread]::CurrentThread.ApartmentState -ne [System.Threading.ApartmentState]::STA) {
    $psExe = Join-Path $PSHOME "powershell.exe"
    $argsList = @("-NoProfile", "-ExecutionPolicy", "Bypass", "-STA", "-File", $PSCommandPath)
    Start-Process -FilePath $psExe -ArgumentList $argsList -WindowStyle Hidden
    exit 0
}

# Refresh PATH so newly installed toolchains (such as Flutter) resolve.
$machinePath = [Environment]::GetEnvironmentVariable("Path", "Machine")
$userPath = [Environment]::GetEnvironmentVariable("Path", "User")
$env:Path = "$machinePath;$userPath"

Add-Type -AssemblyName PresentationFramework
Add-Type -AssemblyName PresentationCore
Add-Type -AssemblyName WindowsBase

if (-not ([System.Management.Automation.PSTypeName]'FlexSplit.ProcessRunner').Type) {
    $runnerSource = @"
using System;
using System.Collections.Concurrent;
using System.Diagnostics;
using System.Text;

namespace FlexSplit
{
    public class ProcessRunner
    {
        private Process _process;
        private readonly ConcurrentQueue<string> _queue = new ConcurrentQueue<string>();

        public int Pid
        {
            get
            {
                try { return _process != null ? _process.Id : 0; }
                catch { return 0; }
            }
        }

        public bool HasProcess
        {
            get { return _process != null; }
        }

        public bool HasExited
        {
            get
            {
                if (_process == null) return true;
                try { return _process.HasExited; }
                catch { return true; }
            }
        }

        public bool IsRunning
        {
            get { return _process != null && !HasExited; }
        }

        public int ExitCode
        {
            get
            {
                if (_process == null) return -1;
                try { return _process.HasExited ? _process.ExitCode : -1; }
                catch { return -1; }
            }
        }

        public void Start(string fileName, string arguments, string workingDirectory)
        {
            if (IsRunning)
            {
                throw new InvalidOperationException("Process is already running.");
            }

            string stale;
            while (_queue.TryDequeue(out stale)) { }

            var psi = new ProcessStartInfo
            {
                FileName = fileName,
                Arguments = arguments,
                WorkingDirectory = workingDirectory,
                UseShellExecute = false,
                CreateNoWindow = true,
                RedirectStandardOutput = true,
                RedirectStandardError = true,
                StandardOutputEncoding = Encoding.UTF8,
                StandardErrorEncoding = Encoding.UTF8
            };

            var proc = new Process
            {
                StartInfo = psi,
                EnableRaisingEvents = true
            };

            proc.OutputDataReceived += (s, e) =>
            {
                if (e.Data != null)
                {
                    _queue.Enqueue(e.Data);
                }
            };

            proc.ErrorDataReceived += (s, e) =>
            {
                if (e.Data != null)
                {
                    _queue.Enqueue("[stderr] " + e.Data);
                }
            };

            if (!proc.Start())
            {
                throw new InvalidOperationException("Failed to start process: " + fileName);
            }

            _process = proc;
            proc.BeginOutputReadLine();
            proc.BeginErrorReadLine();
        }

        public bool TryDequeue(out string line)
        {
            return _queue.TryDequeue(out line);
        }

        public void StopTree()
        {
            var proc = _process;
            if (proc == null) return;

            try
            {
                if (!proc.HasExited)
                {
                    int pid = proc.Id;
                    var killInfo = new ProcessStartInfo
                    {
                        FileName = "taskkill.exe",
                        Arguments = "/PID " + pid + " /T /F",
                        UseShellExecute = false,
                        CreateNoWindow = true,
                        RedirectStandardOutput = true,
                        RedirectStandardError = true
                    };
                    using (var killer = Process.Start(killInfo))
                    {
                        if (killer != null)
                        {
                            killer.WaitForExit(3000);
                        }
                    }
                }
            }
            catch
            {
                try
                {
                    if (!proc.HasExited) proc.Kill();
                }
                catch { }
            }
        }

        public void Clear()
        {
            _process = null;
        }
    }
}
"@
    Add-Type -TypeDefinition $runnerSource -Language CSharp
}

$script:repoRoot = Split-Path -Parent $MyInvocation.MyCommand.Path
$script:backendDir = Join-Path $script:repoRoot "backend"
$script:appDir = Join-Path $script:repoRoot "app"
$script:runDevScript = Join-Path $script:repoRoot "run_dev.ps1"
$script:envFile = Join-Path $script:repoRoot ".env"
$script:psExe = Join-Path $PSHOME "powershell.exe"

function Get-EnvSetting {
    param([string]$Key, [string]$DefaultValue)
    if (Test-Path $script:envFile) {
        $line = Get-Content $script:envFile | Where-Object { $_ -match "^$Key=" } | Select-Object -First 1
        if ($line) {
            $value = $line.Substring($Key.Length + 1).Trim()
            if ($value) { return $value }
        }
    }
    return $DefaultValue
}

$script:serverPort = [int](Get-EnvSetting -Key "SERVER_PORT" -DefaultValue "8765")
$script:apiPrefix = (Get-EnvSetting -Key "API_PREFIX" -DefaultValue "/api").TrimEnd("/")
if (-not $script:apiPrefix.StartsWith("/")) { $script:apiPrefix = "/$script:apiPrefix" }
$script:healthUrl = "http://127.0.0.1:$($script:serverPort)$($script:apiPrefix)/health"

function Test-PortOpen {
    param([string]$HostName, [int]$Port, [int]$TimeoutMs = 60)
    $client = New-Object System.Net.Sockets.TcpClient
    try {
        $iar = $client.BeginConnect($HostName, $Port, $null, $null)
        if (-not $iar.AsyncWaitHandle.WaitOne($TimeoutMs, $false)) {
            return $false
        }
        $client.EndConnect($iar)
        return $true
    } catch {
        return $false
    } finally {
        $client.Close()
    }
}

[xml]$xaml = @"
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="FlexSplit Dev Launcher"
        Width="980"
        Height="700"
        MinWidth="820"
        MinHeight="560"
        WindowStartupLocation="CenterScreen"
        Background="#12161F"
        Foreground="#E6EDF3"
        FontFamily="Segoe UI">
    <Window.Resources>
        <Style TargetType="Button" x:Key="ActionButton">
            <Setter Property="Background" Value="#212B3D"/>
            <Setter Property="Foreground" Value="#E6EDF3"/>
            <Setter Property="BorderBrush" Value="#334155"/>
            <Setter Property="BorderThickness" Value="1"/>
            <Setter Property="Padding" Value="12,9"/>
            <Setter Property="Margin" Value="0,0,0,8"/>
            <Setter Property="FontSize" Value="13"/>
            <Setter Property="FontWeight" Value="SemiBold"/>
            <Setter Property="HorizontalContentAlignment" Value="Left"/>
            <Setter Property="Cursor" Value="Hand"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="Button">
                        <Border x:Name="bd"
                                Background="{TemplateBinding Background}"
                                BorderBrush="{TemplateBinding BorderBrush}"
                                BorderThickness="{TemplateBinding BorderThickness}"
                                CornerRadius="6"
                                Padding="{TemplateBinding Padding}">
                            <ContentPresenter HorizontalAlignment="{TemplateBinding HorizontalContentAlignment}"
                                              VerticalAlignment="Center"/>
                        </Border>
                        <ControlTemplate.Triggers>
                            <Trigger Property="IsMouseOver" Value="True">
                                <Setter TargetName="bd" Property="Background" Value="#2C3A52"/>
                                <Setter TargetName="bd" Property="BorderBrush" Value="#4B6285"/>
                            </Trigger>
                            <Trigger Property="IsPressed" Value="True">
                                <Setter TargetName="bd" Property="Background" Value="#1A2231"/>
                            </Trigger>
                            <Trigger Property="IsEnabled" Value="False">
                                <Setter TargetName="bd" Property="Opacity" Value="0.45"/>
                            </Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>

        <Style TargetType="Button" x:Key="PrimaryButton" BasedOn="{StaticResource ActionButton}">
            <Setter Property="Background" Value="#2563EB"/>
            <Setter Property="BorderBrush" Value="#3B82F6"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="Button">
                        <Border x:Name="bd"
                                Background="{TemplateBinding Background}"
                                BorderBrush="{TemplateBinding BorderBrush}"
                                BorderThickness="{TemplateBinding BorderThickness}"
                                CornerRadius="6"
                                Padding="{TemplateBinding Padding}">
                            <ContentPresenter HorizontalAlignment="{TemplateBinding HorizontalContentAlignment}"
                                              VerticalAlignment="Center"/>
                        </Border>
                        <ControlTemplate.Triggers>
                            <Trigger Property="IsMouseOver" Value="True">
                                <Setter TargetName="bd" Property="Background" Value="#3B82F6"/>
                            </Trigger>
                            <Trigger Property="IsPressed" Value="True">
                                <Setter TargetName="bd" Property="Background" Value="#1D4ED8"/>
                            </Trigger>
                            <Trigger Property="IsEnabled" Value="False">
                                <Setter TargetName="bd" Property="Opacity" Value="0.45"/>
                            </Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>

        <Style TargetType="Button" x:Key="SmallButton" BasedOn="{StaticResource ActionButton}">
            <Setter Property="Padding" Value="10,5"/>
            <Setter Property="Margin" Value="6,0,0,0"/>
            <Setter Property="FontSize" Value="12"/>
            <Setter Property="FontWeight" Value="Normal"/>
            <Setter Property="HorizontalContentAlignment" Value="Center"/>
        </Style>

        <Style TargetType="Button" x:Key="DangerSmallButton" BasedOn="{StaticResource SmallButton}">
            <Setter Property="Background" Value="#3B1F24"/>
            <Setter Property="BorderBrush" Value="#7F1D1D"/>
            <Setter Property="Foreground" Value="#FCA5A5"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="Button">
                        <Border x:Name="bd"
                                Background="{TemplateBinding Background}"
                                BorderBrush="{TemplateBinding BorderBrush}"
                                BorderThickness="{TemplateBinding BorderThickness}"
                                CornerRadius="6"
                                Padding="{TemplateBinding Padding}">
                            <ContentPresenter HorizontalAlignment="{TemplateBinding HorizontalContentAlignment}"
                                              VerticalAlignment="Center"/>
                        </Border>
                        <ControlTemplate.Triggers>
                            <Trigger Property="IsMouseOver" Value="True">
                                <Setter TargetName="bd" Property="Background" Value="#5A252C"/>
                                <Setter TargetName="bd" Property="BorderBrush" Value="#EF4444"/>
                            </Trigger>
                            <Trigger Property="IsEnabled" Value="False">
                                <Setter TargetName="bd" Property="Opacity" Value="0.4"/>
                            </Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>
    </Window.Resources>

    <Grid Margin="18">
        <Grid.RowDefinitions>
            <RowDefinition Height="Auto"/>
            <RowDefinition Height="Auto"/>
            <RowDefinition Height="Auto"/>
            <RowDefinition Height="Auto"/>
            <RowDefinition Height="*"/>
        </Grid.RowDefinitions>

        <!-- Header -->
        <Grid Grid.Row="0" Margin="0,0,0,12">
            <Grid.ColumnDefinitions>
                <ColumnDefinition Width="*"/>
                <ColumnDefinition Width="Auto"/>
            </Grid.ColumnDefinitions>

            <StackPanel Grid.Column="0">
                <TextBlock Text="FlexSplit Dev Launcher" FontSize="22" FontWeight="Bold" Foreground="#E6EDF3"/>
                <TextBlock Name="lblEndpoint" Text="Endpoint: http://127.0.0.1:8765/api/health" FontSize="12" Foreground="#9AA6B8" Margin="0,2,0,0"/>
            </StackPanel>

            <StackPanel Grid.Column="1" Orientation="Horizontal" VerticalAlignment="Center">
                <CheckBox Name="chkRelease" Content="Release Mode" Foreground="#E6EDF3" VerticalAlignment="Center" Margin="0,0,12,0" FontSize="13"/>
                <Button Name="btnOpenFolder" Content="Open Folder" Style="{StaticResource SmallButton}" Margin="0"/>
            </StackPanel>
        </Grid>

        <!-- Status Bar -->
        <Border Grid.Row="1" Background="#1B2230" BorderBrush="#2B3548" BorderThickness="1" CornerRadius="8" Padding="12,8" Margin="0,0,0,14">
            <Grid>
                <Grid.ColumnDefinitions>
                    <ColumnDefinition Width="Auto"/>
                    <ColumnDefinition Width="20"/>
                    <ColumnDefinition Width="*"/>
                </Grid.ColumnDefinitions>

                <StackPanel Grid.Column="0" Orientation="Horizontal" VerticalAlignment="Center">
                    <TextBlock Text="Backend Status:" Foreground="#9AA6B8" FontSize="12" Margin="0,0,8,0"/>
                    <Border Name="bdBackendStatus" Background="#2B3548" CornerRadius="10" Padding="9,2">
                        <TextBlock Name="lblBackendStatus" Text="Stopped" Foreground="#E6EDF3" FontSize="12" FontWeight="SemiBold"/>
                    </Border>
                </StackPanel>

                <StackPanel Grid.Column="2" Orientation="Horizontal" VerticalAlignment="Center">
                    <TextBlock Text="Active Task:" Foreground="#9AA6B8" FontSize="12" Margin="0,0,8,0"/>
                    <Border Name="bdTaskStatus" Background="#2B3548" CornerRadius="10" Padding="9,2">
                        <TextBlock Name="lblTaskStatus" Text="Idle" Foreground="#E6EDF3" FontSize="12" FontWeight="SemiBold"/>
                    </Border>
                </StackPanel>
            </Grid>
        </Border>

        <!-- Action Cards -->
        <Grid Grid.Row="2" Margin="0,0,0,14">
            <Grid.ColumnDefinitions>
                <ColumnDefinition Width="*"/>
                <ColumnDefinition Width="12"/>
                <ColumnDefinition Width="*"/>
                <ColumnDefinition Width="12"/>
                <ColumnDefinition Width="*"/>
            </Grid.ColumnDefinitions>

            <!-- Run Card -->
            <Border Grid.Column="0" Background="#1B2230" BorderBrush="#2B3548" BorderThickness="1" CornerRadius="8" Padding="14,12,14,6">
                <StackPanel>
                    <TextBlock Text="RUN" FontSize="11" FontWeight="Bold" Foreground="#9AA6B8" Margin="0,0,0,10"/>
                    <Button Name="btnRunAll" Content="Start All (Server + App)" Style="{StaticResource PrimaryButton}"/>
                    <Button Name="btnRunBackend" Content="Start Backend Server" Style="{StaticResource ActionButton}"/>
                    <Button Name="btnRunApp" Content="Start Flutter App" Style="{StaticResource ActionButton}"/>
                </StackPanel>
            </Border>

            <!-- Testing Card -->
            <Border Grid.Column="2" Background="#1B2230" BorderBrush="#2B3548" BorderThickness="1" CornerRadius="8" Padding="14,12,14,6">
                <StackPanel>
                    <TextBlock Text="TESTING AND CHECKS" FontSize="11" FontWeight="Bold" Foreground="#9AA6B8" Margin="0,0,0,10"/>
                    <Button Name="btnTestAll" Content="Run All Tests" Style="{StaticResource ActionButton}"/>
                    <Button Name="btnTestBackend" Content="Backend Tests Only" Style="{StaticResource ActionButton}"/>
                    <Button Name="btnTestApp" Content="Flutter Tests Only" Style="{StaticResource ActionButton}"/>
                </StackPanel>
            </Border>

            <!-- Build Card -->
            <Border Grid.Column="4" Background="#1B2230" BorderBrush="#2B3548" BorderThickness="1" CornerRadius="8" Padding="14,12,14,6">
                <StackPanel>
                    <TextBlock Text="BUILD AND MAINTENANCE" FontSize="11" FontWeight="Bold" Foreground="#9AA6B8" Margin="0,0,0,10"/>
                    <Button Name="btnBuildDesktop" Content="Build Desktop (Release)" Style="{StaticResource ActionButton}"/>
                    <Button Name="btnBuildApk" Content="Build Android APK" Style="{StaticResource ActionButton}"/>
                    <Button Name="btnClean" Content="Clean Caches" Style="{StaticResource ActionButton}"/>
                </StackPanel>
            </Border>
        </Grid>

        <!-- Log Toolbar -->
        <Grid Grid.Row="3" Margin="0,0,0,8">
            <Grid.ColumnDefinitions>
                <ColumnDefinition Width="*"/>
                <ColumnDefinition Width="Auto"/>
            </Grid.ColumnDefinitions>

            <TextBlock Grid.Column="0" Text="OUTPUT LOG" FontSize="11" FontWeight="Bold" Foreground="#9AA6B8" VerticalAlignment="Bottom" Margin="2,0,0,4"/>

            <StackPanel Grid.Column="1" Orientation="Horizontal">
                <Button Name="btnStopBackend" Content="Stop Backend" Style="{StaticResource DangerSmallButton}" IsEnabled="False"/>
                <Button Name="btnStopTask" Content="Stop Task" Style="{StaticResource DangerSmallButton}" IsEnabled="False"/>
                <Button Name="btnClearLog" Content="Clear Log" Style="{StaticResource SmallButton}"/>
                <Button Name="btnCopyLog" Content="Copy Log" Style="{StaticResource SmallButton}"/>
            </StackPanel>
        </Grid>

        <!-- Log Console -->
        <Border Grid.Row="4" Background="#0D1117" BorderBrush="#2B3548" BorderThickness="1" CornerRadius="8" Padding="4">
            <TextBox Name="txtLog"
                     Background="Transparent"
                     Foreground="#D1D5DB"
                     BorderThickness="0"
                     FontFamily="Consolas"
                     FontSize="12"
                     IsReadOnly="True"
                     TextWrapping="NoWrap"
                     AcceptsReturn="True"
                     VerticalScrollBarVisibility="Auto"
                     HorizontalScrollBarVisibility="Auto"
                     Padding="6"/>
        </Border>
    </Grid>
</Window>
"@

$reader = New-Object System.Xml.XmlNodeReader $xaml
$window = [Windows.Markup.XamlReader]::Load($reader)

$controlNames = @(
    "lblEndpoint",
    "chkRelease",
    "btnOpenFolder",
    "bdBackendStatus",
    "lblBackendStatus",
    "bdTaskStatus",
    "lblTaskStatus",
    "btnRunAll",
    "btnRunBackend",
    "btnRunApp",
    "btnTestAll",
    "btnTestBackend",
    "btnTestApp",
    "btnBuildDesktop",
    "btnBuildApk",
    "btnClean",
    "btnStopBackend",
    "btnStopTask",
    "btnClearLog",
    "btnCopyLog",
    "txtLog"
)

$controls = @{}
foreach ($name in $controlNames) {
    $ctrl = $window.FindName($name)
    if ($null -eq $ctrl) {
        throw "Required XAML control not found: $name"
    }
    $controls[$name] = $ctrl
}

$controls["lblEndpoint"].Text = "Endpoint: $($script:healthUrl)"

if ($SelfTest) {
    $testRunner = New-Object FlexSplit.ProcessRunner
    $testRunner.Start("cmd.exe", "/c echo FLEXSPLIT_SELFTEST_OK", $script:repoRoot)
    $deadline = [DateTime]::UtcNow.AddSeconds(5)
    while ($testRunner.IsRunning -and [DateTime]::UtcNow -lt $deadline) {
        Start-Sleep -Milliseconds 50
    }
    if ($testRunner.IsRunning) {
        $testRunner.StopTree()
        throw "SelfTest process did not exit in time."
    }
    $found = $false
    $line = $null
    while ($testRunner.TryDequeue([ref]$line)) {
        if ($line -match "FLEXSPLIT_SELFTEST_OK") {
            $found = $true
        }
    }
    if (-not $found -or $testRunner.ExitCode -ne 0) {
        throw "SelfTest runner check failed (found=$found, exitCode=$($testRunner.ExitCode))."
    }
    Write-Output "SELFTEST_PASSED"
    exit 0
}

$script:backendRunner = New-Object FlexSplit.ProcessRunner
$script:taskRunner = New-Object FlexSplit.ProcessRunner
$script:taskName = ""
$script:maxLogChars = 200000
$script:brushConverter = New-Object System.Windows.Media.BrushConverter

function Set-PillColor {
    param($Border, [string]$HexColor)
    $Border.Background = $script:brushConverter.ConvertFromString($HexColor)
}

function Append-Log {
    param([string]$Message)
    $tb = $controls["txtLog"]
    $line = $Message + "`r`n"
    $tb.AppendText($line)
    if ($tb.Text.Length -gt $script:maxLogChars) {
        $trimCount = $tb.Text.Length - [int]($script:maxLogChars * 0.8)
        $tb.Text = $tb.Text.Substring($trimCount)
    }
    $tb.ScrollToEnd()
}

function Update-UiState {
    $backendActive = $script:backendRunner.IsRunning
    $taskActive = $script:taskRunner.IsRunning
    $allRunning = $taskActive -and ($script:taskName -eq "Start All")

    $controls["btnRunBackend"].IsEnabled = (-not $backendActive) -and (-not $allRunning)
    $controls["btnStopBackend"].IsEnabled = $backendActive

    $taskButtons = @(
        "btnRunAll",
        "btnRunApp",
        "btnTestAll",
        "btnTestBackend",
        "btnTestApp",
        "btnBuildDesktop",
        "btnBuildApk",
        "btnClean"
    )
    foreach ($btnName in $taskButtons) {
        $controls[$btnName].IsEnabled = -not $taskActive
    }
    if ($backendActive) {
        $controls["btnRunAll"].IsEnabled = $false
    }
    $controls["btnStopTask"].IsEnabled = $taskActive

    if ($taskActive) {
        $controls["lblTaskStatus"].Text = "Running: $($script:taskName)"
        Set-PillColor -Border $controls["bdTaskStatus"] -HexColor "#1E3A8A"
    } else {
        $controls["lblTaskStatus"].Text = "Idle"
        Set-PillColor -Border $controls["bdTaskStatus"] -HexColor "#2B3548"
    }
}

function Update-BackendStatus {
    $isUp = $script:backendRunner.IsRunning -or (Test-PortOpen -HostName "127.0.0.1" -Port $script:serverPort -TimeoutMs 60)
    if ($isUp) {
        if ($script:backendRunner.IsRunning) {
            $controls["lblBackendStatus"].Text = "Running (managed)"
        } else {
            $controls["lblBackendStatus"].Text = "Running (external)"
        }
        Set-PillColor -Border $controls["bdBackendStatus"] -HexColor "#14532D"
    } else {
        $controls["lblBackendStatus"].Text = "Stopped"
        Set-PillColor -Border $controls["bdBackendStatus"] -HexColor "#2B3548"
    }
}

function Start-BackendTask {
    if ($script:backendRunner.IsRunning) {
        Append-Log "[launcher] Backend is already running."
        return
    }
    $releaseArg = if ($controls["chkRelease"].IsChecked) { " -Release" } else { "" }
    $psArgs = "-NoProfile -ExecutionPolicy Bypass -File `"$($script:runDevScript)`" -Mode backend$releaseArg"
    $stamp = (Get-Date).ToString("HH:mm:ss")
    Append-Log "[$stamp] [backend] Starting backend server$releaseArg..."
    try {
        $script:backendRunner.Start($script:psExe, $psArgs, $script:repoRoot)
        Update-UiState
        Update-BackendStatus
    } catch {
        Append-Log "[backend] Failed to start: $($_.Exception.Message)"
    }
}

function Start-DevTask {
    param(
        [string]$DisplayName,
        [string]$PsCommand,
        [string]$WorkingDirectory = $script:repoRoot
    )
    if ($script:taskRunner.IsRunning) {
        Append-Log "[launcher] A task is already running: $($script:taskName)"
        return
    }
    $script:taskName = $DisplayName
    $encoded = [Convert]::ToBase64String([System.Text.Encoding]::Unicode.GetBytes($PsCommand))
    $psArgs = "-NoProfile -ExecutionPolicy Bypass -EncodedCommand $encoded"
    $stamp = (Get-Date).ToString("HH:mm:ss")
    Append-Log "[$stamp] [$DisplayName] Started..."
    try {
        $script:taskRunner.Start($script:psExe, $psArgs, $WorkingDirectory)
        Update-UiState
    } catch {
        $script:taskName = ""
        Append-Log "[$DisplayName] Failed to start: $($_.Exception.Message)"
        Update-UiState
    }
}

function Get-RunDevCommand {
    param([string]$Mode, [switch]$IncludeRelease)
    $cmd = "& '$($script:runDevScript.Replace("'", "''"))' -Mode $Mode"
    if ($IncludeRelease -and $controls["chkRelease"].IsChecked) {
        $cmd += " -Release"
    }
    return "`$ErrorActionPreference = 'Stop'; $cmd"
}

$controls["btnOpenFolder"].Add_Click({
    Start-Process -FilePath "explorer.exe" -ArgumentList $script:repoRoot
})

$controls["btnRunAll"].Add_Click({
    Start-DevTask -DisplayName "Start All" -PsCommand (Get-RunDevCommand -Mode "all" -IncludeRelease)
})

$controls["btnRunBackend"].Add_Click({
    Start-BackendTask
})

$controls["btnRunApp"].Add_Click({
    Start-DevTask -DisplayName "Flutter App" -PsCommand (Get-RunDevCommand -Mode "app" -IncludeRelease)
})

$controls["btnTestAll"].Add_Click({
    Start-DevTask -DisplayName "All Tests" -PsCommand (Get-RunDevCommand -Mode "test")
})

$controls["btnTestBackend"].Add_Click({
    $bDir = $script:backendDir.Replace("'", "''")
    $cmd = @"
`$ErrorActionPreference = 'Stop'
Set-Location '$bDir'
Write-Host '==> Rust fmt check'
cargo fmt --check
if (`$LASTEXITCODE -ne 0) { exit `$LASTEXITCODE }
Write-Host '==> Rust clippy'
cargo clippy --all-targets -- -D warnings
if (`$LASTEXITCODE -ne 0) { exit `$LASTEXITCODE }
Write-Host '==> Rust tests'
cargo test
if (`$LASTEXITCODE -ne 0) { exit `$LASTEXITCODE }
Write-Host '==> Backend checks passed'
"@
    Start-DevTask -DisplayName "Backend Tests" -PsCommand $cmd -WorkingDirectory $script:backendDir
})

$controls["btnTestApp"].Add_Click({
    $aDir = $script:appDir.Replace("'", "''")
    $cmd = @"
`$ErrorActionPreference = 'Stop'
Set-Location '$aDir'
Write-Host '==> Dart format check'
dart format --output=none --set-exit-if-changed .
if (`$LASTEXITCODE -ne 0) { exit `$LASTEXITCODE }
Write-Host '==> Flutter analyze'
flutter analyze
if (`$LASTEXITCODE -ne 0) { exit `$LASTEXITCODE }
Write-Host '==> Flutter tests'
flutter test
if (`$LASTEXITCODE -ne 0) { exit `$LASTEXITCODE }
Write-Host '==> Flutter checks passed'
"@
    Start-DevTask -DisplayName "Flutter Tests" -PsCommand $cmd -WorkingDirectory $script:appDir
})

$controls["btnBuildDesktop"].Add_Click({
    Start-DevTask -DisplayName "Build Desktop" -PsCommand (Get-RunDevCommand -Mode "build")
})

$controls["btnBuildApk"].Add_Click({
    Start-DevTask -DisplayName "Build APK" -PsCommand (Get-RunDevCommand -Mode "apk")
})

$controls["btnClean"].Add_Click({
    Start-DevTask -DisplayName "Clean Caches" -PsCommand (Get-RunDevCommand -Mode "clean")
})

$controls["btnStopBackend"].Add_Click({
    if ($script:backendRunner.IsRunning) {
        Append-Log "[backend] Stopping backend process tree..."
        $script:backendRunner.StopTree()
    }
})

$controls["btnStopTask"].Add_Click({
    if ($script:taskRunner.IsRunning) {
        Append-Log "[$($script:taskName)] Stopping task process tree..."
        $script:taskRunner.StopTree()
    }
})

$controls["btnClearLog"].Add_Click({
    $controls["txtLog"].Clear()
})

$controls["btnCopyLog"].Add_Click({
    if ($controls["txtLog"].Text.Length -gt 0) {
        [System.Windows.Clipboard]::SetText($controls["txtLog"].Text)
        Append-Log "[launcher] Log copied to clipboard."
    }
})

$logTimer = New-Object System.Windows.Threading.DispatcherTimer
$logTimer.Interval = [TimeSpan]::FromMilliseconds(100)
$logTimer.Add_Tick({
    $line = $null
    while ($script:backendRunner.TryDequeue([ref]$line)) {
        Append-Log "[backend] $line"
    }
    if ($script:backendRunner.HasProcess -and $script:backendRunner.HasExited) {
        $code = $script:backendRunner.ExitCode
        $script:backendRunner.Clear()
        $stamp = (Get-Date).ToString("HH:mm:ss")
        Append-Log "[$stamp] [backend] Exited with code $code."
        Update-UiState
        Update-BackendStatus
    }

    while ($script:taskRunner.TryDequeue([ref]$line)) {
        Append-Log "[$($script:taskName)] $line"
    }
    if ($script:taskRunner.HasProcess -and $script:taskRunner.HasExited) {
        $code = $script:taskRunner.ExitCode
        $finishedName = $script:taskName
        $script:taskRunner.Clear()
        $script:taskName = ""
        $stamp = (Get-Date).ToString("HH:mm:ss")
        Append-Log "[$stamp] [$finishedName] Exited with code $code."
        Update-UiState
        Update-BackendStatus
    }
})

$statusTimer = New-Object System.Windows.Threading.DispatcherTimer
$statusTimer.Interval = [TimeSpan]::FromMilliseconds(2000)
$statusTimer.Add_Tick({
    Update-BackendStatus
})

$window.Add_Closing({
    $logTimer.Stop()
    $statusTimer.Stop()
    if ($script:backendRunner.IsRunning) {
        $script:backendRunner.StopTree()
    }
    if ($script:taskRunner.IsRunning) {
        $script:taskRunner.StopTree()
    }
})

Append-Log "[launcher] Ready. Repository: $($script:repoRoot)"
Append-Log "[launcher] Select an action above to run, test, or build FlexSplit."
Update-UiState
Update-BackendStatus
$logTimer.Start()
$statusTimer.Start()

[void]$window.ShowDialog()
