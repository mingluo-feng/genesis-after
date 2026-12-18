param([string]$Godot = $env:GODOT_BIN, [switch]$ShowReport, [string]$Pack, [switch]$RefreshWorkshop)
$ErrorActionPreference = 'Stop'
if (-not $Godot) {
    $Godot = 'godot.exe'
}
$lab = Split-Path -Parent $PSScriptRoot
$dev = Split-Path -Parent (Split-Path -Parent $lab)
$work = Join-Path $dev '.tmp\lab-growth'
$project = Join-Path $work 'project'
$profileDir = Join-Path $work 'appdata'
$target = Join-Path $project 'labs\civilization'
New-Item -ItemType Directory -Force -Path "$project\simulation", $profileDir, "$target\growth", "$target\populations" | Out-Null
Set-Content -LiteralPath "$project\project.godot" -Value 'config_version=5' -Encoding ASCII
Copy-Item -LiteralPath "$lab\case.json" -Destination $target
foreach ($folder in 'growth','populations','species','tiles') {
    Copy-Item -LiteralPath "$dev\simulation\$folder" -Destination "$project\simulation" -Recurse -Force
}
Copy-Item -LiteralPath "$PSScriptRoot\test.gd","$PSScriptRoot\presets.gd" -Destination "$target\growth"
Copy-Item -LiteralPath "$lab\populations\eight_world.json" -Destination "$target\populations"
foreach ($nation in 'chong','leviathan','tuomatou','niciyuan','mingmingming') {
    $folder = Join-Path $project "data\races\$nation"
    New-Item -ItemType Directory -Force -Path $folder | Out-Null
    Copy-Item -LiteralPath "$dev\data\races\$nation\race.json","$dev\data\races\$nation\lore.md" -Destination $folder
}
Copy-Item -LiteralPath "$dev\data\civilizations.json" -Destination "$project\data"
$workshop = Get-ChildItem -LiteralPath $PSScriptRoot -Filter '*.html' | Select-Object -First 1
$html = Get-Content -Raw -Encoding UTF8 -LiteralPath $workshop.FullName
$section = [regex]::Match($html,'(?s)<script id="data" type="application/json">(.+?)</script>').Groups[1]
if (-not $section.Success) { throw 'Missing workshop data section.' }
$embedded = $section.Value
if ($RefreshWorkshop) {
    $source = Get-Content -Raw -Encoding UTF8 -LiteralPath "$dev\simulation\growth\skills.json"
    $null = ConvertFrom-Json -InputObject $source
    $embedded = [Environment]::NewLine + $source.Replace('<', '\u003c')
    $updated = $html.Remove($section.Index,$section.Length).Insert($section.Index,$embedded)
    [System.IO.File]::WriteAllText($workshop.FullName, $updated, [System.Text.UTF8Encoding]::new($false))
}
[System.IO.File]::WriteAllText("$target\growth\embedded.json", $embedded, [System.Text.UTF8Encoding]::new($false))
$old = @{}
try {
    foreach ($key in 'APPDATA','LOCALAPPDATA','TEMP','TMP') {
        $old[$key] = [Environment]::GetEnvironmentVariable($key)
        [Environment]::SetEnvironmentVariable($key,$profileDir)
    }
    $log = Join-Path $work 'godot.log'
    $extra = @()
    if ($Pack) {
        Copy-Item -LiteralPath $Pack -Destination "$target\growth\trial.json"
        $extra = @('--','--pack')
    }
    $out = & $Godot --headless --log-file $log --path $project --script res://labs/civilization/growth/test.gd --quit-after 3 @extra
    $out
    if ($LASTEXITCODE -ne 0 -or -not ($out -match '^GROWTH PASS') -or (Select-String -LiteralPath $log -SimpleMatch 'SCRIPT ERROR:')) { throw 'Growth checks failed.' }
    if ($ShowReport) { Get-Content -Encoding UTF8 -LiteralPath "$project\report.json" }
} finally {
    foreach ($key in $old.Keys) { [Environment]::SetEnvironmentVariable($key,$old[$key]) }
}
