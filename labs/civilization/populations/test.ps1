param([string]$Godot = $env:GODOT_BIN, [string]$World, [string]$Pack, [switch]$WithTiles)
$ErrorActionPreference = "Stop"
if (-not $Godot) { $Godot = "godot.exe" }
$lab = Split-Path -Parent $PSScriptRoot
$dev = Split-Path -Parent (Split-Path -Parent $lab)
$tmpRoot = Join-Path $dev ".tmp\lab-populations"
$project = Join-Path $tmpRoot $(if ($World) { "player-base" } else { "base-tests" })
$module = Join-Path $project "labs\civilization\populations"
$profileDir = Join-Path $tmpRoot "profile"
New-Item -ItemType Directory -Force -Path $module,$profileDir | Out-Null
Copy-Item -LiteralPath (Join-Path $dev "project.godot") -Destination $project
$simulation = Join-Path $project 'simulation'
New-Item -ItemType Directory -Force -Path $simulation | Out-Null
foreach ($folder in 'populations','species') {
    Copy-Item -LiteralPath (Join-Path $dev "simulation\$folder") -Destination $simulation -Recurse -Force
}
$extra = @()
if ($World) {
    $entry = "trial.gd"
    $marker = "POPULATIONS TRIAL OK"
    Copy-Item -LiteralPath $World -Destination (Join-Path $module "input.json")
    if ($Pack) {
        Copy-Item -LiteralPath $Pack -Destination (Join-Path $module "pack.json")
        $extra = @("--", "with-pack")
    }
} else {
    $entry = "test.gd"
    $marker = "POPULATIONS PASS"
    Copy-Item -LiteralPath (Join-Path $lab "case.json") -Destination (Split-Path -Parent $module)
    foreach ($script in "player_world.json","eight_world.json","lifecycle.json","refuge_world.json","origin_world.json") {
        Copy-Item -LiteralPath (Join-Path $PSScriptRoot $script) -Destination $module
    }
    if ($WithTiles) {
        Copy-Item -LiteralPath (Join-Path $dev "simulation\tiles") -Destination $simulation -Recurse -Force
        $extra = @("--", "with-tiles")
    }
    $roster = Join-Path $dev "data\civilizations.json"
    $data = Join-Path $project "data"
    New-Item -ItemType Directory -Force -Path $data | Out-Null
    Copy-Item -LiteralPath $roster -Destination $data
    foreach ($id in (Get-Content -Raw -Encoding UTF8 -LiteralPath $roster | ConvertFrom-Json).initial) {
        if ($id -notmatch '^[a-z0-9_]+$') { throw "Invalid built-in country id" }
        $folder = "data\races\$id"
        $target = Join-Path $project $folder
        New-Item -ItemType Directory -Force -Path $target | Out-Null
        foreach ($file in "race.json","lore.md") {
            Copy-Item -LiteralPath (Join-Path $dev "$folder\$file") -Destination $target
        }
    }
}
Copy-Item -LiteralPath (Join-Path $PSScriptRoot $entry) -Destination $module
$old = @{}
try {
    foreach ($key in "APPDATA","LOCALAPPDATA","TEMP","TMP") {
        $old[$key] = [Environment]::GetEnvironmentVariable($key)
        [Environment]::SetEnvironmentVariable($key, $profileDir)
    }
    $output = & $Godot --headless --path $project --script "res://labs/civilization/populations/$entry" --quit-after 30 @extra
    $output
    if ($LASTEXITCODE -ne 0 -or $output -notcontains $marker) {
        throw "Population tests failed ($LASTEXITCODE)"
    }
} finally {
    foreach ($key in $old.Keys) {
        [Environment]::SetEnvironmentVariable($key, $old[$key])
    }
}
