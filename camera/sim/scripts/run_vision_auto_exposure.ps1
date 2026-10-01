param([string]$ModelSimDir='C:\altera\14.1\modelsim_ase\win32aloem')
$ErrorActionPreference='Stop'
$aeCameraRoot=(Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
$aeWorkPath=Join-Path $env:TEMP 'vision_ae_validation'
New-Item -ItemType Directory -Path $aeWorkPath -Force | Out-Null
Push-Location $aeWorkPath
try {
    & (Join-Path $ModelSimDir 'vlib.exe') ae_work
    $aeSourceRoot=Join-Path $aeCameraRoot 'user_source\hdl_source\uics500_cfg'
    $aeSources=@('vision_i2c_write.v','uicfgcs500.v','uics500reg.v','uics500regAE.v','SC500GainTbl.v','vision_auto_exposure_top.v') | ForEach-Object {Join-Path $aeSourceRoot $_}
    $aeTests=@('tb_vision_auto_exposure.v','tb_vision_camera_i2c.v','tb_vision_i2c_timing.v') | ForEach-Object {Join-Path $aeCameraRoot ('sim\tb\'+$_)}
    & (Join-Path $ModelSimDir 'vlog.exe') -work ae_work @aeSources @aeTests
    if($LASTEXITCODE -ne 0) {throw 'AE compilation failed'}
    foreach($aeTest in @('tb_vision_auto_exposure','tb_vision_camera_i2c','tb_vision_camera_batch_timeout','tb_vision_i2c_timing')) {
        $aeLog=Join-Path $aeWorkPath ($aeTest+'.log')
        & (Join-Path $ModelSimDir 'vsim.exe') -c -novopt -lib ae_work $aeTest -l $aeLog -do 'run -all; quit -f'
        $aeOutput=Get-Content -LiteralPath $aeLog -Raw
        if($aeOutput -notmatch ('PASS '+$aeTest) -or $aeOutput -match '\*\* (Fatal|Error)|FAIL ') {throw ('AE regression failed: '+$aeTest)}
    }
    Write-Output ('AE regressions passed; logs: '+$aeWorkPath)
} finally {Pop-Location}
