[CmdletBinding()]
param(
    [string]$TdExecutable = 'D:/FPGA/Anlogic/TD6.2.1/bin/td_commands_prompt.exe',
    [string]$OutputRoot = '',
    [switch]$PrepareOnly,
    [switch]$SkipBitgen,
    [switch]$SynthesisOnly
)
$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path $PSScriptRoot -Parent
if (-not $OutputRoot) { $OutputRoot = Join-Path $projectRoot 'build' }
if (-not $PrepareOnly -and -not (Test-Path -LiteralPath $TdExecutable -PathType Leaf)) {
    throw "TD executable not found: $TdExecutable. Pass -TdExecutable to override."
}
# Snapshot the small source/IP tree before TD reads it. Concurrent RTL edits
# cannot silently change the design associated with this bitstream's hashes.
$buildName = 'integrated_' + (Get-Date -Format 'yyyyMMdd_HHmmss_fff') + '_' + [Guid]::NewGuid().ToString('N').Substring(0, 6)
$outputDir = Join-Path ([IO.Path]::GetFullPath($OutputRoot)) $buildName
$snapshotProject = Join-Path $outputDir 'td_project'
New-Item -ItemType Directory -Path $snapshotProject -ErrorAction Stop | Out-Null
Copy-Item -LiteralPath (Join-Path $projectRoot 'user_source') -Destination $outputDir -Recurse
foreach ($name in @('camera.al', 'camera.sdc', 'build_integrated.tcl', 'validate_final_timing.ps1')) {
    Copy-Item -LiteralPath (Join-Path $PSScriptRoot $name) -Destination $snapshotProject
}
$projectFile = Join-Path $snapshotProject 'camera.al'
$projectText = [IO.File]::ReadAllText($projectFile)
$snapshotPath = $snapshotProject.Replace('\', '/')
$projectText = [regex]::Replace($projectText, '(<Project\b[^>]*\bPath=")[^"]*', '${1}' + $snapshotPath)
# Project sources are intentionally relative to td_project. Fail clearly if
# an external or missing source is introduced without updating this runner.
foreach ($entry in [regex]::Matches($projectText, '<File Path="([^"]+)"')) {
    $entryPath = $entry.Groups[1].Value
    if ([IO.Path]::IsPathRooted($entryPath)) { throw "Project input must be relative: $entryPath" }
    $resolved = [IO.Path]::GetFullPath((Join-Path $snapshotProject $entryPath))
    if (-not $resolved.StartsWith($outputDir + [IO.Path]::DirectorySeparatorChar, [StringComparison]::OrdinalIgnoreCase)) {
        throw "Project input escapes snapshot: $entryPath"
    }
    if (-not (Test-Path -LiteralPath $resolved -PathType Leaf)) { throw "Missing project input: $entryPath" }
    $projectText = $projectText.Replace($entry.Value, '<File Path="' + $resolved.Replace('\', '/') + '"')
}
[IO.File]::WriteAllText($projectFile, $projectText, [Text.UTF8Encoding]::new($false))
$manifest = @(Get-ChildItem -LiteralPath $outputDir -Recurse -File | Sort-Object FullName | ForEach-Object {
    [pscustomobject]@{ Path = $_.FullName.Substring($outputDir.Length + 1).Replace('\', '/'); SHA256 = (Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash }
})
$manifest | ConvertTo-Json -Depth 3 | Set-Content -LiteralPath (Join-Path $outputDir 'source_sha256.json') -Encoding utf8
Write-Output "BUILD_DIR=$outputDir"
$scriptPath = (Join-Path $snapshotProject 'run_build.cmds').Replace('\', '/')
$tdSource = (Join-Path $outputDir 'user_source').Replace('\', '/')
$tdOutput = $outputDir.Replace('\', '/')
# TD 6.2's command dispatcher is reliable with literal arguments. Resolve
# paths here, then generate a relocatable invocation for this exact snapshot.
$commands = [IO.File]::ReadAllText((Join-Path $snapshotProject 'build_integrated.tcl'))
$commands = $commands.Replace('@PROJECT_DIR@', $snapshotPath).Replace('@SOURCE_DIR@', $tdSource).Replace('@OUTPUT_DIR@', $tdOutput)
if ($SynthesisOnly) {
    # Fast, comparable area checkpoint. Do not create implementation success
    # markers or timing qualification for a synthesis-only run.
    $commands = [regex]::Replace($commands, '(?ms)^place\s*\r?\n.*\z', "exit`n")
} elseif ($SkipBitgen) {
    $commands = [regex]::Replace($commands, '(?m)^bitgen .*\r?\n', '')
    $commands = $commands.Replace('Synthesis, place, route, final timing report and bitgen completed.', 'Synthesis, place, route and final timing report completed; bitgen skipped.')
}
[IO.File]::WriteAllText($scriptPath, $commands, [Text.UTF8Encoding]::new($false))
if ($PrepareOnly) { return }
$consoleLog = Join-Path $outputDir 'console.log'
Push-Location $snapshotProject
try {
    # TD treats a backslash in its script argument as a Tcl escape.
    & $TdExecutable $scriptPath 2>&1 | Tee-Object -FilePath $consoleLog
    $tdExitCode = $LASTEXITCODE
} finally { Pop-Location }
if ($SynthesisOnly) {
    $areaFile = Join-Path $outputDir 'gate_area.rpt'
    $gateDb = Join-Path $outputDir 'gate.db'
    if ($tdExitCode -ne 0 -or -not (Test-Path -LiteralPath $areaFile) -or -not (Test-Path -LiteralPath $gateDb)) {
        throw "TD synthesis failed or output is incomplete (exit $tdExitCode). Inspect $consoleLog"
    }
    'Synthesis only; placement, routing, final timing and bitgen not run.' |
        Set-Content -LiteralPath (Join-Path $outputDir 'synthesis.ok') -Encoding ascii
    Write-Output "GATE_AREA=$areaFile"
    Write-Output 'IMPLEMENTATION_QUALIFIED=false (synthesis only)'
    return
}
$bitFile = Join-Path $outputDir 'camera_integrated.bit'
$timingFile = Join-Path $outputDir 'final_timing.rpt'
if ($tdExitCode -ne 0 -or -not (Test-Path -LiteralPath (Join-Path $outputDir 'build.ok')) -or
    (-not $SkipBitgen -and -not (Test-Path -LiteralPath $bitFile)) -or -not (Test-Path -LiteralPath $timingFile)) {
    throw "TD build failed or output is incomplete (exit $tdExitCode). Inspect $consoleLog"
}
$bitHash = $null
if (-not $SkipBitgen) {
    $bitHash = (Get-FileHash -LiteralPath $bitFile -Algorithm SHA256).Hash
    "$bitHash  camera_integrated.bit" | Set-Content -LiteralPath (Join-Path $outputDir 'bitstream.sha256') -Encoding ascii
    Write-Output "BITSTREAM=$bitFile"
    Write-Output "SHA256=$bitHash"
} else {
    Write-Output 'BITGEN_SKIPPED=true'
}
Write-Output "FINAL_TIMING=$timingFile"
. (Join-Path $snapshotProject 'validate_final_timing.ps1')
$qualification = Get-FinalTimingValidation -ReportPath $timingFile
$qualification | Add-Member -NotePropertyName BitstreamSHA256 -NotePropertyValue $bitHash
$qualification | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath (Join-Path $outputDir 'timing_qualification.json') -Encoding utf8
if (-not $qualification.Qualified) { throw ('TIMING_QUALIFIED=false: ' + ($qualification.Issues -join '; ')) }
Write-Output 'TIMING_QUALIFIED=true (Routed, both corners, setup and hold closed)'
