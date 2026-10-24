param([string]$ModelSimBin='C:\altera\14.1\modelsim_ase\win32aloem',[string]$OutputRoot='')
$ErrorActionPreference='Stop'
$sim=Split-Path -Parent $PSScriptRoot
$rtl=[IO.Path]::GetFullPath((Join-Path $sim '..\user_source\hdl_source\vision'))
if(-not $OutputRoot){$OutputRoot=Join-Path $sim 'smooth_regression'}
New-Item -ItemType Directory -Force -Path $OutputRoot | Out-Null
Push-Location $OutputRoot
try {
 if(-not(Test-Path work)){& (Join-Path $ModelSimBin 'vlib.exe') work}
 & (Join-Path $ModelSimBin 'vlog.exe') -sv -work work (Join-Path $rtl 'vision_smooth4.v') (Join-Path $sim 'tb\reference\vision_smooth4_reference.v') (Join-Path $sim 'tb\tb_smooth_equivalence.sv')
 if($LASTEXITCODE -ne 0){throw 'Smooth RTL/test compile failed'}
 foreach($width in @(256,1024,1280)){
  $logName="smooth_$width.log"
  & (Join-Path $ModelSimBin 'vsim.exe') -c -lib work "-gW=$width" tb_smooth_equivalence -l $logName -do 'run -all; quit -f'
  $log=Get-Content -LiteralPath $logName -Raw
  if($LASTEXITCODE -ne 0 -or $log -notmatch 'SMOOTH EQUIVALENCE PASS' -or $log -match '\*\* (Fatal|Error)'){throw "$logName failed"}
 }
 Write-Output 'SMOOTH_REGRESSION_PASS'
} finally {Pop-Location}
