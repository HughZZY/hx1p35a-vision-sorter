param([switch]$Full,[switch]$Render,[string]$ModelSimBin='C:\altera\14.1\modelsim_ase\win32aloem')
$ErrorActionPreference='Stop'
$sim=Split-Path -Parent $PSScriptRoot
$rtl=[IO.Path]::GetFullPath((Join-Path $sim '..\user_source\hdl_source\vision'))
$run=Join-Path $sim 'integration_regression'
New-Item -ItemType Directory -Force -Path $run | Out-Null
Push-Location $run
try {
 if(-not(Test-Path -LiteralPath 'work')) { & (Join-Path $ModelSimBin 'vlib.exe') work }
 $sources=Get-ChildItem -LiteralPath $rtl -Filter *.v | Select-Object -ExpandProperty FullName
 & (Join-Path $ModelSimBin 'vlog.exe') -work work @sources
 if($LASTEXITCODE -ne 0){throw 'RTL compile failed'}
 & (Join-Path $ModelSimBin 'vlog.exe') -sv -work work (Join-Path $sim 'tb\tb_vision_integration.v')
 if($LASTEXITCODE -ne 0){throw 'Compile failed'}
 & (Join-Path $ModelSimBin 'vlog.exe') -work work (Join-Path $sim 'tb\tb_vision_osd_numbers.v')
 if($LASTEXITCODE -ne 0){throw 'BCD compile failed'}
 & (Join-Path $ModelSimBin 'vsim.exe') -c -novopt -lib work tb_vision_osd_numbers -l osd_numbers.log -do 'run -all; quit -f'
 if($LASTEXITCODE -ne 0 -or (Get-Content osd_numbers.log -Raw) -notmatch 'OSD NUMBERS PASS'){throw 'BCD regression failed'}
 & (Join-Path $ModelSimBin 'vsim.exe') -c -novopt -lib work tb_vision_integration -l integration.log -do 'run -all; quit -f'
 $log=Get-Content -LiteralPath integration.log -Raw
 if($LASTEXITCODE -ne 0 -or $log -notmatch 'INTEGRATION PASS' -or $log -match '\*\* (Fatal|Error)'){throw 'Integration regression failed'}
 if($Full) {
  & (Join-Path $ModelSimBin 'vsim.exe') -c -novopt -lib work -gW=1024 -gH=600 -gHT=1344 -gVT=635 tb_vision_integration -l integration_full.log -do 'run -all; quit -f'
  $fullLog=Get-Content -LiteralPath integration_full.log -Raw
  if($LASTEXITCODE -ne 0 -or $fullLog -notmatch 'INTEGRATION PASS' -or $fullLog -match '\*\* (Fatal|Error)'){throw 'Full integration regression failed'}
 }
 if($Render) {
  & (Join-Path $ModelSimBin 'vlog.exe') -work work (Join-Path $sim 'tb\tb_vision_osd_render.v')
  if($LASTEXITCODE -ne 0){throw 'Render compile failed'}
  & (Join-Path $ModelSimBin 'vsim.exe') -c -novopt -lib work tb_vision_osd_render -l osd_render.log -do 'run -all; quit -f'
  if($LASTEXITCODE -ne 0 -or (Get-Content osd_render.log -Raw) -notmatch 'OSD RENDER PASS'){throw 'OSD render failed'}
 }
} finally {Pop-Location}

