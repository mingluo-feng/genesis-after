param(
    [string]$Godot = $env:GODOT_BIN,
    [switch]$UI,
    [switch]$History
)

$ErrorActionPreference = 'Stop'
if (-not $Godot) { $Godot = 'godot.exe' }
$root = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..\..\..')).Path
$lab = 'res://labs/civilization/evolution/'
$run = Join-Path $root ('.tmp/evolution-' + [guid]::NewGuid())
New-Item -ItemType Directory -Path $run | Out-Null
$oldData = $env:APPDATA
$oldEncoding = [Console]::OutputEncoding
function Invoke-EvolutionCheck([string]$ScriptPath, [string]$Marker, [bool]$Window = $false) {
    $name = ($ScriptPath -replace '^res://','' -replace '\.gd$','' -replace '/','-')
    $log = Join-Path $run ($name + '.log')
    $flags = @('--headless')
    if ($Window) { $flags = @('--resolution','1280x800','--rendering-method','gl_compatibility','--max-fps','60') }
    Write-Output ("Running " + $ScriptPath)
    # The Godot executable also prints non-fatal platform diagnostics to stderr.
    $ErrorActionPreference = 'Continue'
    $lines = & $Godot @flags --path $root --script $ScriptPath --quit-after 1500 2>&1
    $code = $LASTEXITCODE
    $ErrorActionPreference = 'Stop'
    $strs = $lines | ForEach-Object { $_.ToString() }
    $strs | Set-Content -Encoding UTF8 -LiteralPath $log
    # Godot 4.8 dummy renderer reports this map shader diagnostic without a graphics device.
    $checked = $strs | Where-Object { $_ -notmatch 'Failed to read the root certificate store' }
    if (-not $Window -and $ScriptPath -match '(live|foundation)_ui\.gd$') {
        $checked = $checked | Where-Object { $_ -notlike 'ERROR: Condition "!actions.custom_samplers.has(function->arguments*' }
    }
    $checked | Where-Object { $_ -match 'PASS|100 YEARS|automatic|^ERROR:|SCRIPT ERROR' }
    $errors = $checked | Where-Object { $_ -match 'ERROR:|Assertion failed|Parse Error|Failed to load script' }
    if ($code -ne 0 -or $errors -or -not ($strs -match [regex]::Escape($Marker))) {
        throw "Failed $ScriptPath. Check $log"
    }
}

try {
    [Console]::OutputEncoding = [Text.Encoding]::UTF8
    $env:APPDATA = $run
    Invoke-EvolutionCheck ($lab+'check.gd') 'EVOLUTION PASS'
    Invoke-EvolutionCheck ($lab+'trial.gd') 'EVOLUTION TRIAL PASS'
    Invoke-EvolutionCheck ($lab+'relations_check.gd') 'RELATIONS PASS'
    Invoke-EvolutionCheck ($lab+'annual_check.gd') 'ANNUAL PASS'
    Invoke-EvolutionCheck ($lab+'bridge_check.gd') 'EVOLUTION BRIDGE PASS'
    Invoke-EvolutionCheck ($lab+'equivalence.gd') 'EQUIVALENCE PASS'
    Invoke-EvolutionCheck ($lab+'editor_check.gd') 'EVOLUTION EDITOR PASS' $UI.IsPresent
    Invoke-EvolutionCheck ($lab+'setup_editor_check.gd') 'EVOLUTION SETUP PASS' $UI.IsPresent
    Invoke-EvolutionCheck ($lab+'panel_check.gd') 'EVOLUTION PANEL PASS' $UI.IsPresent
    Invoke-EvolutionCheck ($lab+'live_check.gd') 'LIVE EVOLUTION PASS'
    Invoke-EvolutionCheck ($lab+'changes_check.gd') 'DYNAMIC EVOLUTION PASS'
    Invoke-EvolutionCheck ($lab+'foundation_policy_check.gd') 'CIVIL POLICY PASS'
    Invoke-EvolutionCheck ($lab+'foundation_structure_check.gd') 'CIVIL STRUCTURE PASS'
    Invoke-EvolutionCheck ($lab+'foundation_check.gd') 'FOUNDATION PASS'
    Invoke-EvolutionCheck ($lab+'foundation_ui.gd') 'FOUNDATION UI PASS' $UI.IsPresent
    Invoke-EvolutionCheck ($lab+'live_ui.gd') 'LIVE EVOLUTION UI PASS' $UI.IsPresent
    Invoke-EvolutionCheck ($lab+'acceptance.gd') 'EVOLUTION ACCEPTANCE PASS'
    Invoke-EvolutionCheck 'res://labs/civilization/tiles/laws/check.gd' 'TILE LAWS PASS'
    Invoke-EvolutionCheck 'res://labs/civilization/tiles/laws/check_live.gd' 'LIVE LAWS PASS'
    Invoke-EvolutionCheck 'res://labs/civilization/tiles/laws/check_live_ui.gd' 'LIVE LAWS UI PASS' $UI.IsPresent
    Invoke-EvolutionCheck 'res://labs/civilization/test.gd' 'INTEGRATED PASS'
    if ($History) {
        Invoke-EvolutionCheck 'res://tests/behavior_world.gd' 'BEHAVIOR WORLD PASS'
        Invoke-EvolutionCheck 'res://tests/region_history.gd' 'REGION HISTORY PASS'
        Invoke-EvolutionCheck 'res://tests/branches.gd' 'BRANCHES PASS'
    }
    Write-Output "ALL EVOLUTION CHECKS PASS"
} finally {
    Write-Output "Logs in $run"
    $env:APPDATA = $oldData
    [Console]::OutputEncoding = $oldEncoding
}
