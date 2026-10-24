param([string]$ModelSimBin='C:\altera\14.1\modelsim_ase\win32aloem',[string]$OutputRoot='')
$ErrorActionPreference='Stop'
$sim=Split-Path -Parent $PSScriptRoot
$rtl=[IO.Path]::GetFullPath((Join-Path $sim '..\user_source\hdl_source\vision'))
if(-not $OutputRoot){$OutputRoot=Join-Path $sim 'belt_regression'}
New-Item -ItemType Directory -Force -Path $OutputRoot | Out-Null
Push-Location $OutputRoot
try {
 if(-not(Test-Path work)){& (Join-Path $ModelSimBin 'vlib.exe') work}
 & (Join-Path $ModelSimBin 'vlog.exe') -sv -work work (Join-Path $rtl 'vision_belt_lines.v') (Join-Path $rtl 'vision_color_classifier.v') (Join-Path $rtl 'vision_light_monitor.v') (Join-Path $sim 'tb\reference\vision_belt_lines_reference.v') (Join-Path $sim 'tb\tb_belt_equivalence.sv') (Join-Path $sim 'tb\tb_color_scene.sv')
 if($LASTEXITCODE -ne 0){throw 'Belt RTL/test compile failed'}
 foreach($size in @(@(1024,600,11),@(256,160,9),@(1280,720,11))) {
  $logName="belt_$($size[0]).log"
  & (Join-Path $ModelSimBin 'vsim.exe') -c -lib work "-gW=$($size[0])" "-gH=$($size[1])" "-gC=$($size[2])" tb_belt_equivalence -l $logName -do 'run -all; quit -f'
  $log=Get-Content -LiteralPath $logName -Raw
  if($LASTEXITCODE -ne 0 -or $log -notmatch 'BELT EQUIVALENCE PASS' -or $log -match '\*\* (Fatal|Error)'){throw "$logName failed"}
 }
 & (Join-Path $ModelSimBin 'vsim.exe') -c -lib work tb_color_scene -l color_scene.log -do 'run -all; quit -f'
 $log=Get-Content -LiteralPath color_scene.log -Raw
 if($LASTEXITCODE -ne 0 -or $log -notmatch 'PASS color_scene' -or $log -match '\*\* (Fatal|Error)'){throw 'Color scene regression failed'}
 Write-Output 'BELT_REGRESSION_PASS'
} finally {Pop-Location}
