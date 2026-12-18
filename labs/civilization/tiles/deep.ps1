param([string]$Godot = $env:GODOT_BIN, [switch]$UI, [string]$LegacyReplay, [switch]$Joint)
$ErrorActionPreference = 'Stop'
if (-not $Godot) {
    $Godot = 'godot.exe'
}
$project = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..\..\..')).Path
$previous = $env:APPDATA
$checks = [ordered]@{
    deep_geography = 'DEEP GEOGRAPHY PASS'
    deep_water = 'DEEP WATER PASS'
    coastal_waters = 'COAST PASS'
}
if ($Joint) { $checks['deep_joint'] = 'DEEP JOINT PASS' }
if ($UI) { $checks['deep_ui'] = 'DEEP UI PASS' }
try {
    foreach ($test in $checks.Keys) {
        $work = Join-Path $project ".tmp\lab-tiles\deep\$test"
        $profileDir = Join-Path $work 'GenesisEvolution'
        New-Item -ItemType Directory -Force -Path $profileDir | Out-Null
        $env:APPDATA = $work
        $log = Join-Path $work 'run.log'
        $arguments = @('--path',$project,'--log-file',$log,'--script',"res://tests/$test.gd")
        if ($test -eq 'deep_ui') {
            $arguments += @('--rendering-method','gl_compatibility','--windowed','--resolution','1440x900','--audio-driver','Dummy','--max-fps','60','--quit-after','2400')
        } else {
            $arguments += @('--headless','--quit-after','5')
        }
        $arguments += @('--',$work)
        if ($test -eq 'deep_water' -and $LegacyReplay) {
            $file = Get-Item -LiteralPath $LegacyReplay
            if ($file.Extension -ne '.replay') { throw 'Expected a .replay file' }
            Copy-Item -LiteralPath $file.FullName -Destination $profileDir
            $arguments += $file.Name
        }
        & $Godot @arguments
        if ($LASTEXITCODE -ne 0 -or -not (Select-String -LiteralPath $log -Pattern $checks[$test] -Quiet) -or
            (Select-String -LiteralPath $log -Pattern 'SCRIPT ERROR:|^ERROR: (?!Failed to read the root certificate store\.)' -Quiet)) {
            throw "Deep water test failed. See $log"
        }
    }
} finally {
    $env:APPDATA = $previous
}
