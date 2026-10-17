param([string]$ModelSimBin='D:\app\Quartus_II\modelsim_ase\win32aloem')
$ErrorActionPreference='Stop'
$simDir=Split-Path -Parent $PSScriptRoot
Push-Location $simDir
try {
    if(-not (Test-Path -LiteralPath 'servo_work')) { & (Join-Path $ModelSimBin 'vlib.exe') servo_work }
    & (Join-Path $ModelSimBin 'vlog.exe') -work servo_work '../user_source/hdl_source/vision/servo_controller.v' '../user_source/hdl_source/vision/vision_sorter.v' 'tb/tb_servo_controller.v' 'tb/tb_vision_sorter.v'
    if($LASTEXITCODE -ne 0){throw 'servo compile failed'}
    foreach($testName in @('tb_servo_controller','tb_vision_sorter')) {
        $testLog=$testName+'.log'
        & (Join-Path $ModelSimBin 'vsim.exe') -c -novopt -lib servo_work $testName -l $testLog -do 'run -all; quit -f'
        if($LASTEXITCODE -ne 0){throw ($testName+' process failed')}
        $testText=Get-Content -LiteralPath $testLog -Raw
        if($testText -match '(?m)^# FAIL|\*\* Error|\*\* Fatal' -or $testText -notmatch 'PASS (tb_servo_controller|tb_vision_sorter)'){throw ($testName+' checks failed')}
    }
    Write-Output 'SERVO_SORTER_REGRESSION_PASS'
} finally { Pop-Location }