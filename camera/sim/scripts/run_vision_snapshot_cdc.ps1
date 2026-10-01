param([string]$ModelSimBin = 'C:\altera\14.1\modelsim_ase\win32aloem')
$ErrorActionPreference = 'Stop'
$simRoot = Split-Path -Parent $PSScriptRoot
$hdlRoot = [IO.Path]::GetFullPath((Join-Path $simRoot '..\user_source\hdl_source\vision'))
$runDir = Join-Path $simRoot 'cdc_regression'
New-Item -ItemType Directory -Force -Path $runDir | Out-Null
Push-Location $runDir
try {
    & (Join-Path $ModelSimBin 'vlib.exe') work
    if ($LASTEXITCODE -ne 0) { throw 'vlib failed' }
    & (Join-Path $ModelSimBin 'vlog.exe') -work work `
        (Join-Path $hdlRoot 'vision_snapshot_cdc.v') `
        (Join-Path $simRoot 'tb\tb_vision_snapshot_cdc.v')
    if ($LASTEXITCODE -ne 0) { throw 'RTL compile failed' }
    $cases = @(
        @{ Log='vision_snapshot_cdc.log'; Args=@() },
        @{ Log='vision_snapshot_cdc_slow_source.log'; Args=@('-gSRC_HALF=13','-gDST_HALF=5','-gDST_PHASE=2') }
    )
    foreach ($case in $cases) {
        $overrides = $case.Args
        & (Join-Path $ModelSimBin 'vsim.exe') -c -novopt -lib work @overrides `
            tb_vision_snapshot_cdc -l $case.Log -do 'run -all; quit -f'
        if ($LASTEXITCODE -ne 0) { throw 'Simulation failed' }
        $content = Get-Content -LiteralPath $case.Log -Raw
        if ($content -notmatch 'VISION_SNAPSHOT_CDC PASS' -or $content -match '\*\* (Fatal|Error)') {
            throw "Snapshot CDC did not pass; inspect $($case.Log)"
        }
    }
    Write-Output "Snapshot CDC regression passed. Logs: $runDir"
} finally { Pop-Location }
