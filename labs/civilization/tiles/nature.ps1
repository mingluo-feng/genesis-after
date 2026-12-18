param([string]$Godot = $env:GODOT_BIN, [switch]$Seasons, [switch]$Resources, [switch]$Residents,
    [switch]$Flows, [switch]$Institutions)
$ErrorActionPreference = 'Stop'
$selected = @($Seasons,$Resources,$Residents,$Flows,$Institutions | Where-Object { $_.IsPresent })
if ($selected.Count -gt 1) { throw 'Select one trial per invocation.' }
if (-not $Godot) {
    $Godot = 'godot.exe'
}
$project = Split-Path -Parent (Split-Path -Parent (Split-Path -Parent $PSScriptRoot))
$work = Join-Path $project '.tmp\lab-tiles\nature'
$profilePath = Join-Path $work 'appdata'
New-Item -ItemType Directory -Force -Path $profilePath | Out-Null
$previous = $env:APPDATA
try {
    $env:APPDATA = $profilePath
    $name = if ($Institutions) { 'institutions' } elseif ($Flows) { 'flows' } elseif ($Residents) { 'residents' } elseif ($Resources) { 'resources' } elseif ($Seasons) { 'seasons' } else { 'nature' }
    $trial = if ($Flows -or $Institutions) { 'connection_trial' } else { $name.TrimEnd('s') + '_trial' }
    $log = Join-Path $work $(if ($name -eq 'nature') { 'trial.log' } elseif ($Flows -or $Institutions) { "$name.log" } else { "$trial.log" })
    & $Godot --headless --path $project --log-file $log --script "res://labs/civilization/tiles/$trial.gd" --quit-after 5 -- $work $name
    $lines = Get-Content -LiteralPath $log -Encoding UTF8
    $markers = if ($Flows -or $Institutions) { '^CONNECTION CHECKS PASS ', "^$name PASS " } elseif ($name -eq 'nature') { '^NATURE PASS ', '^SETTLEMENT PASS ', '^CHECKS PASS ' } else { '^' + $name.TrimEnd('s') + ' CHECKS PASS '; '^' + $name + ' PASS ' }
    if ($LASTEXITCODE -ne 0 -or ($lines -match 'ERROR:|Assertion failed|Failed to load script' -notmatch '^ERROR: Failed to read the root certificate store\.$')) {
        throw "Nature trial failed. See $log"
    }
    foreach ($marker in $markers) {
        if (-not ($lines -match $marker)) { throw "Missing $marker in $log" }
    }
    Write-Output (Join-Path $work "$name.html")
} finally {
    $env:APPDATA = $previous
}
