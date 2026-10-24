param([string]$ModelSimBin='C:\altera\14.1\modelsim_ase\win32aloem',[string]$OutputRoot='')
$ErrorActionPreference='Stop'
$sim=Split-Path -Parent $PSScriptRoot
if(-not $OutputRoot){$OutputRoot=Join-Path $sim 'proc_timer_regression'}
New-Item -ItemType Directory -Force -Path $OutputRoot | Out-Null
$source=[IO.File]::ReadAllText((Join-Path $sim '..\user_source\hdl_source\design_top_wrapper.v'))
# Exercise the actual top-level timer block without vendor PHY simulation IP.
$match=[regex]::Match($source,'(?s)    reg \[31:0\] S_proc_ticks;.*?assign S_proc_ticks_hdmi=gray_to_bin\(S_proc_ticks_gray_hdmi\);')
if(-not $match.Success){throw 'PROC timer source boundary changed; update the harness explicitly'}
$template=[IO.File]::ReadAllText((Join-Path $sim 'tb\tb_proc_timer.v'))
$harness=$template.Replace('// INSERT_PRODUCTION_TIMER', $match.Value)
[IO.File]::WriteAllText((Join-Path $OutputRoot 'tb_proc_timer_generated.v'),$harness,[Text.UTF8Encoding]::new($false))
Push-Location $OutputRoot
try {
 if(-not(Test-Path work)){& (Join-Path $ModelSimBin 'vlib.exe') work}
 & (Join-Path $ModelSimBin 'vlog.exe') -work work tb_proc_timer_generated.v
 if($LASTEXITCODE -ne 0){throw 'PROC timer compile failed'}
 & (Join-Path $ModelSimBin 'vsim.exe') -c -lib work tb_proc_timer -l proc_timer.log -do 'run -all; quit -f'
 $log=Get-Content -LiteralPath proc_timer.log -Raw
 if($LASTEXITCODE -ne 0 -or $log -notmatch 'PROC TIMER PASS' -or $log -match '\*\* (Fatal|Error)'){throw 'PROC timer regression failed'}
} finally {Pop-Location}
