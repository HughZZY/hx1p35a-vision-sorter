param([string]$ModelSimBin = 'C:\altera\14.1\modelsim_ase\win32aloem')
$ErrorActionPreference = 'Stop'
$simRoot = Split-Path -Parent $PSScriptRoot
$hdlRoot = [IO.Path]::GetFullPath((Join-Path $simRoot '..\user_source\hdl_source'))
$runDir = Join-Path $simRoot 'video_alignment_regression'
New-Item -ItemType Directory -Force -Path $runDir | Out-Null
Push-Location $runDir
try {
    # The test owns a synchronous FIFO stub. Keep it isolated from vendor IP.
    & (Join-Path $ModelSimBin 'vlib.exe') input_audit
    if ($LASTEXITCODE -ne 0) { throw 'vlib failed' }
    & (Join-Path $ModelSimBin 'vlog.exe') -work input_audit `
        (Join-Path $hdlRoot 'video_out.v') `
        (Join-Path $hdlRoot 'vision\vision_delay.v') `
        (Join-Path $simRoot 'tb\tb_video_out_alignment.v')
    if ($LASTEXITCODE -ne 0) { throw 'RTL compile failed' }
    & (Join-Path $ModelSimBin 'vsim.exe') -c -novopt -lib input_audit `
        tb_video_out_alignment -l video_out_alignment.log -do 'run -all; quit -f'
    if ($LASTEXITCODE -ne 0) { throw 'Simulation failed' }
    $content = Get-Content -LiteralPath 'video_out_alignment.log' -Raw
    if ($content -notmatch 'VIDEO_OUT_ALIGNMENT PASS' -or $content -match '\*\* (Fatal|Error)') {
        throw 'Readback alignment did not pass; inspect video_out_alignment.log'
    }
    Write-Output "Video readback alignment passed. Logs: $runDir"
} finally { Pop-Location }
