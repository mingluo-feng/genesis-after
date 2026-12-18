param([string]$Godot = $env:GODOT_BIN, [switch]$ShowReport, [string]$CustomMap,
      [switch]$WorldSetup, [switch]$CheckSetup, [switch]$CaptureSetup)

$ErrorActionPreference = 'Stop'
if (-not $Godot) {
    $Godot = 'godot.exe'
}
$lab = Split-Path -Parent $PSScriptRoot
$dev = Split-Path -Parent (Split-Path -Parent $lab)
$work = Join-Path $dev '.tmp\lab-tiles'
$project = Join-Path $work 'project'
$scripts = Join-Path $project 'labs\civilization\tiles'
$profilePath = Join-Path $work 'appdata'
$simulation = Join-Path $project 'simulation'
$populations = Join-Path $simulation 'populations'
New-Item -ItemType Directory -Force -Path $scripts, $profilePath, $populations | Out-Null
Copy-Item -LiteralPath (Join-Path $dev 'simulation\populations\nutrition.gd') -Destination $populations
Copy-Item -LiteralPath (Join-Path $dev 'simulation\tiles') -Destination $simulation -Recurse -Force
Set-Content -LiteralPath (Join-Path $project 'project.godot') -Value 'config_version=5' -Encoding ASCII
Copy-Item -LiteralPath (Join-Path $lab 'case.json') -Destination (Join-Path $project 'labs\civilization')
foreach ($file in 'test.gd', 'custom_tiles.json', 'world_setup.gd', 'long_trial.gd', 'terrain_trial.gd') {
    Copy-Item -LiteralPath (Join-Path $PSScriptRoot $file) -Destination $scripts
}
$previous = $env:APPDATA
try {
    $env:APPDATA = $profilePath
    $log = Join-Path $work 'test.log'
    if ($WorldSetup -or $CheckSetup -or $CaptureSetup) {
        $ui = @('--path',$project,'--log-file',$log,'--script','res://labs/civilization/tiles/world_setup.gd')
        if ($CheckSetup) {
            $ui += @('--headless','--quit-after','20','--',(Join-Path $work 'check-world.json'),'headless')
        } else {
            $ui += @('--resolution','1040x660','--rendering-method','gl_compatibility','--audio-driver','Dummy')
            if ($CaptureSetup) {
                $ui += @('--quit-after','60','--',(Join-Path $work 'check-world.json'),(Join-Path $work 'world-setup.png'))
            } else {
                $ui += @('--',(Join-Path $work 'selected-world.json'))
            }
        }
        # Piping also waits for the GUI executable before reading its exit code and log.
        & $Godot @ui | Out-Host
        if ($LASTEXITCODE -ne 0 -or (Select-String -LiteralPath $log -Pattern 'SCRIPT ERROR:' -Quiet) -or
            (($CheckSetup -or $CaptureSetup) -and -not (Select-String -LiteralPath $log -Pattern 'SETUP PASS' -Quiet))) {
            throw "World setup failed. See $log"
        }
        return
    }
    $arguments = @('--headless','--path',$project,'--log-file',$log,'--script','res://labs/civilization/tiles/test.gd','--quit-after','5')
    if ($CustomMap) {
        Copy-Item -LiteralPath $CustomMap -Destination (Join-Path $project 'preview.json')
        $report = Join-Path $work 'custom-report.json'
        $arguments += @('--','--custom',$report)
    } elseif ($ShowReport) {
        $arguments += @('--','--report')
    }
    $output = & $Godot @arguments
    if ($CustomMap) {
        $output
        if ($LASTEXITCODE -ne 0 -or -not ($output -match '^CUSTOM PASS ') -or
            (Select-String -LiteralPath $log -Pattern 'SCRIPT ERROR:' -Quiet)) {
            throw "Custom map failed. See $log"
        }
        if ($ShowReport) { Get-Content -LiteralPath $report -Raw -Encoding UTF8 }
        Write-Output "Custom map report saved to $report"
        return
    }
    $output -notmatch '^(TRIAL|LONG|TERRAIN) '
    $terrain = $output -match '^TERRAIN '
    $longTrial = $output -match '^LONG '
    $decade = $output -match '^LAND '
    $trials = $output -match '^TRIAL '
    if ($LASTEXITCODE -ne 0 -or -not ($output -match '^TILES PASS ') -or $trials.Count -ne 65 -or $decade.Count -ne 11 -or $longTrial.Count -ne 541 -or
        (Select-String -LiteralPath $log -Pattern 'SCRIPT ERROR:|Assertion failed|Failed to load script' -Quiet)) {
        throw 'Tile checks failed or did not finish.'
    }
    if ($terrain.Count -ne 41) { throw 'Missing terrain results.' }
    $terrainRows = $terrain -replace '^TERRAIN ', ''
    $terrainRows | Set-Content -LiteralPath (Join-Path $work 'terrain.csv') -Encoding UTF8
    $catalog = (Get-Content -LiteralPath (Join-Path $simulation 'tiles/terrains.json') -Raw -Encoding UTF8).Replace('<','\u003c')
    $page = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'terrain.html.in') -Raw -Encoding UTF8
    $page.Replace('__TERRAIN_CSV__', ($terrainRows -join "`n")).Replace('__CATALOG__', $catalog) |
        Set-Content -LiteralPath (Join-Path $work 'terrain.html') -Encoding UTF8
    $csv = Join-Path $work 'comparison.csv'
    $rows = $longTrial -replace '^LONG ', ''
    $rows | Set-Content -LiteralPath (Join-Path $work 'maintenance.csv') -Encoding UTF8
    $template = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'maintenance.html.in') -Raw -Encoding UTF8
    $template.Replace('__TRIAL_CSV__', ($rows -join "`n")) | Set-Content -LiteralPath (Join-Path $work 'maintenance.html') -Encoding UTF8
    Write-Output "60-year comparisons saved to $work\maintenance.html"
    ($decade -replace '^LAND ', '') | Set-Content -LiteralPath (Join-Path $work 'decade.csv') -Encoding UTF8
    ($trials -replace '^TRIAL ', '') | Set-Content -LiteralPath $csv -Encoding UTF8
    Write-Output "64 relief cases saved to $csv"
} finally {
    $env:APPDATA = $previous
}
