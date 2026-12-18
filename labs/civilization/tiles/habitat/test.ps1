param([string]$Godot = $env:GODOT_BIN, [switch]$UI)
$ErrorActionPreference = 'Stop'
if (-not $Godot) {
    $Godot = 'godot.exe'
}
$project = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..\..\..\..')).Path
$previous = $env:APPDATA
try {
    $checks = @('check')
    if ($UI) { $checks += 'ui_check' }
    foreach ($test in $checks) {
        $work = Join-Path $project ".tmp\lab-tiles\habitat\$test"
        New-Item -ItemType Directory -Force -Path $work | Out-Null
        $env:APPDATA = $work
        $log = Join-Path $work 'run.log'
        $arguments = @('--path',$project,'--log-file',$log,'--script',"res://labs/civilization/tiles/habitat/$test.gd")
        $marker = '^HABITAT PASS'
        if ($test -eq 'ui_check') {
            $marker = '^HABITAT UI PASS'
            $arguments += @('--rendering-method','gl_compatibility','--windowed','--resolution','1440x900','--audio-driver','Dummy','--max-fps','60','--quit-after','2400')
        } else {
            $arguments += @('--headless','--quit-after','5')
        }
        $arguments += @('--',$work)
        & $Godot @arguments
        if ($LASTEXITCODE -ne 0 -or -not (Select-String -LiteralPath $log -Pattern $marker -Quiet) -or
            (Select-String -LiteralPath $log -Pattern 'SCRIPT ERROR:|^ERROR: (?!Failed to read the root certificate store\.)' -Quiet)) {
            throw "Habitat test failed. See $log"
        }
    }
} finally {
    $env:APPDATA = $previous
}
