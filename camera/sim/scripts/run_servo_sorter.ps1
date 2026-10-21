param([string]$ModelSimBin='D:\app\Quartus_II\modelsim_ase\win32aloem')
$ErrorActionPreference='Stop'
$simDir=Split-Path -Parent $PSScriptRoot
$workLib=Join-Path $simDir 'servo_work_regression'
Push-Location $simDir
try {
    if(Test-Path -LiteralPath $workLib) { Remove-Item -LiteralPath $workLib -Recurse -Force }
    & (Join-Path $ModelSimBin 'vlib.exe') $workLib
    & (Join-Path $ModelSimBin 'vlog.exe') -work $workLib '../user_source/hdl_source/vision/servo_controller.v' '../user_source/hdl_source/vision/vision_sorter.v' 'tb/tb_servo_controller.v' 'tb/tb_vision_sorter.v' 'tb/tb_three_color_sorter.v'
    if($LASTEXITCODE -ne 0){throw 'servo compile failed'}
    foreach($testName in @('tb_servo_controller','tb_vision_sorter','tb_three_color_sorter')) {
        $testLog=$testName+'_regression.log'
        & (Join-Path $ModelSimBin 'vsim.exe') -c -lib $workLib $testName -l $testLog -do 'run -all; quit -f'
        if($LASTEXITCODE -ne 0){throw ($testName+' process failed')}
        $testText=Get-Content -LiteralPath $testLog -Raw
        if($testText -match '(?m)^# FAIL|\*\* Error|\*\* Fatal' -or $testText -notmatch ('PASS '+$testName)){throw ($testName+' checks failed')}
    }
    Write-Output 'SERVO_SORTER_REGRESSION_PASS'
} finally {
    if(Test-Path -LiteralPath $workLib) { Remove-Item -LiteralPath $workLib -Recurse -Force }
    Pop-Location
}
