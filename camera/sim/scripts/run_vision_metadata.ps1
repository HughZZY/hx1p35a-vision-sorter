param([string]$ModelSimBin='C:\altera\14.1\modelsim_ase\win32aloem', [string]$OutputRoot='')
$ErrorActionPreference='Stop'
$sim=Split-Path -Parent $PSScriptRoot
$rtl=[IO.Path]::GetFullPath((Join-Path $sim '..\user_source\hdl_source\vision'))
if(-not $OutputRoot) { $OutputRoot=Join-Path $sim 'metadata_regression' }
New-Item -ItemType Directory -Force -Path $OutputRoot | Out-Null
Push-Location $OutputRoot
try {
 if(-not(Test-Path work)) { & (Join-Path $ModelSimBin 'vlib.exe') work }
 $sources=Get-ChildItem -LiteralPath $rtl -Filter *.v | Select-Object -ExpandProperty FullName
 & (Join-Path $ModelSimBin 'vlog.exe') -work work @sources
 if($LASTEXITCODE -ne 0){throw 'RTL compile failed'}
 foreach($test in @('tb_vision_metadata','tb_vision_osd_status')) {
  & (Join-Path $ModelSimBin 'vlog.exe') -work work (Join-Path $sim "tb\$test.v")
  if($LASTEXITCODE -ne 0){throw "$test compile failed"}
  & (Join-Path $ModelSimBin 'vsim.exe') -c -lib work $test -l "$test.log" -do 'run -all; quit -f'
  $log=Get-Content -LiteralPath "$test.log" -Raw
  if($LASTEXITCODE -ne 0 -or $log -notmatch '(VISION METADATA|OSD STATUS) PASS' -or $log -match '\*\* (Fatal|Error)') {throw "$test failed"}
 }
 Write-Output 'VISION_METADATA_REGRESSION_PASS'
} finally {Pop-Location}
