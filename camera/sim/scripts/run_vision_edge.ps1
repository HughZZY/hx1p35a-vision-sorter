param(
    [switch]$Full,
    [string]$ModelSimBin = 'C:\altera\14.1\modelsim_ase\win32aloem',
    [string]$PythonPath = 'C:\Users\zzy\.cache\codex-runtimes\codex-primary-runtime\dependencies\python\python.exe'
)
$ErrorActionPreference = 'Stop'
$simRoot = Split-Path -Parent $PSScriptRoot
$hdlRoot = [IO.Path]::GetFullPath((Join-Path $simRoot '..\user_source\hdl_source\vision'))
$runDir = Join-Path $simRoot 'edge_regression'
New-Item -ItemType Directory -Force -Path $runDir | Out-Null
$vlib = Join-Path $ModelSimBin 'vlib.exe'
$vlog = Join-Path $ModelSimBin 'vlog.exe'
$vsim = Join-Path $ModelSimBin 'vsim.exe'
$generator = Join-Path $PSScriptRoot 'edge_stream_golden.py'
$files = @('vision_delay.v','vision_window3.v','vision_gaussian5.v','vision_edge_stream.v') | ForEach-Object { Join-Path $hdlRoot $_ }
$files += @('tb_vision_delay.v','tb_vision_edge_link.v','tb_vision_edge_stream.v') | ForEach-Object { Join-Path (Join-Path $simRoot 'tb') $_ }
function Invoke-EdgeCase([string]$Top,[string]$Log,[string]$Pass,[string[]]$Overrides=@()) {
    & $vsim -c -novopt -lib work @Overrides $Top -l $Log -do 'run -all; quit -f'
    if ($LASTEXITCODE -ne 0) { throw "$Top simulator exit $LASTEXITCODE" }
    $content = Get-Content -LiteralPath $Log -Raw
    if ($content -notmatch [regex]::Escape($Pass) -or $content -match '\*\* (Fatal|Error)') {
        throw "$Top did not pass; inspect $Log"
    }
}
Push-Location $runDir
try {
    & $PythonPath $generator
    if ($LASTEXITCODE -ne 0) { throw 'Golden generation failed' }
    & $vlib work
    if ($LASTEXITCODE -ne 0) { throw 'vlib failed' }
    & $vlog -work work @files
    if ($LASTEXITCODE -ne 0) { throw 'RTL compile failed' }
    Invoke-EdgeCase 'tb_vision_delay' 'vision_delay.log' 'VISION_DELAY PASS'
    Invoke-EdgeCase 'tb_vision_edge_link' 'vision_edge_link.log' 'EDGE_LINK PASS'
    Invoke-EdgeCase 'tb_vision_edge_stream' 'vision_edge_stream.log' 'EDGE_STREAM PASS'
    if ($Full) {
        & $PythonPath $generator --full
        if ($LASTEXITCODE -ne 0) { throw 'Full-size golden generation failed' }
        Invoke-EdgeCase 'tb_vision_edge_stream' 'vision_edge_full.log' 'EDGE_STREAM PASS' @('-gW=1024','-gH=600','-gHT=1344','-gVT=635','-gNF=2')
    }
    Write-Output "Edge regression passed. Logs: $runDir"
} finally { Pop-Location }
