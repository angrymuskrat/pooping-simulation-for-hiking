param(
    [switch]$SkipStrength,
    [switch]$Shots,
    [string]$Godot
)

Set-Location (git rev-parse --show-toplevel)

if (-not $Godot) {
    $found = Resolve-Path '.tools/engine/*console.exe' -ErrorAction SilentlyContinue
    if (-not $found) {
        Write-Error 'Godot console binary not found under .tools/engine. Pass -Godot <path to Godot_v4.5.1-stable_win64_console.exe>.'
        exit 2
    }
    $Godot = $found.Path
}
$python = '.venv\Scripts\python.exe'
if (-not (Test-Path $python)) {
    Write-Error 'Python not found at .venv\Scripts\python.exe.'
    exit 2
}

$profiles = @('--headless', '--path', 'sim', '--script', '../test_profiles.gd')
if ($Shots) { $profiles = @('--path', 'sim', '--script', '../test_profiles.gd', '--', '--preview') }

$steps = @(
    @{ Name = 'series'; Exe = $Godot; Args = @('--headless', '--path', 'sim', '--script', '../test_series.gd') },
    @{ Name = 'profiles'; Exe = $Godot; Args = $profiles }
)
if (-not $SkipStrength) {
    $steps += @{ Name = 'strength'; Exe = $Godot; Args = @('--headless', '--path', 'sim', '--script', '../test_strength.gd') }
    $steps += @{ Name = 'report'; Exe = $python; Args = @('strength_report.py') }
}
$steps += @{ Name = 'presentation'; Exe = $Godot; Args = @('--headless', '--path', 'sim', '--script', '../test_presentation.gd') }

$failed = $null
foreach ($step in $steps) {
    $watch = [Diagnostics.Stopwatch]::StartNew()
    $stepArgs = $step.Args
    $out = & $step.Exe @stepArgs
    $code = $LASTEXITCODE
    $last = ($out | Where-Object { $_ } | Select-Object -Last 1)
    '{0,-13} exit={1} {2,6:n0} s | {3}' -f $step.Name, $code, $watch.Elapsed.TotalSeconds, $last
    if ($code -ne 0) { $failed = $step.Name; break }
}

''
'Tracked files under build/ that differ from the last commit:'
$changed = git status --short -- build
if ($changed) { $changed; git diff --stat -- build } else { '  none' }

if ($failed) {
    ''
    "STOPPED at step '$failed'. Later steps did not run, so the tables are a mix of old and new."
    exit 1
}
if ($SkipStrength) {
    ''
    'Strength sweep skipped: build/strength.csv and build/strength.html were not regenerated.'
}
