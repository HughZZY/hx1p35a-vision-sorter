param([string]$ModelSimBin='C:\altera\14.1\modelsim_ase\win32aloem',[string]$PythonExe='C:\Users\zzy\AppData\Local\Programs\Python\Python314\python.exe')
$ErrorActionPreference='Stop'
$simDir=Split-Path -Parent $PSScriptRoot
Push-Location $simDir
try {
    & $PythonExe (Join-Path $PSScriptRoot 'threshold_golden.py')
    if($LASTEXITCODE -ne 0){throw 'threshold golden failed'}
    if(-not (Test-Path -LiteralPath 'controls_work')) { & (Join-Path $ModelSimBin 'vlib.exe') controls_work }
    & (Join-Path $ModelSimBin 'vlog.exe') -work controls_work '../user_source/hdl_source/vision/vision_unsigned_divider.v' '../user_source/hdl_source/vision/vision_auto_threshold.v' '../user_source/hdl_source/vision/vision_mode_ctrl.v' '../user_source/hdl_source/vision/vision_buzzer.v' 'tb/tb_vision_controls.v' 'tb/tb_vision_auto_threshold.v' 'tb/tb_vision_auto_threshold_fullframe.v'
    if($LASTEXITCODE -ne 0){throw 'controls compile failed'}
    foreach($testName in @('tb_vision_controls','tb_vision_auto_threshold','tb_vision_auto_threshold_fullframe')) {
        $testLog=$testName+'.log'
        & (Join-Path $ModelSimBin 'vsim.exe') -c -novopt -lib controls_work $testName -l $testLog -do 'run -all; quit -f'
        if($LASTEXITCODE -ne 0){throw ($testName+' process failed')}
        $testText=Get-Content -LiteralPath $testLog -Raw
        if($testText -match '(?m)^# FAIL|\*\* Error|\*\* Fatal' -or $testText -notmatch 'PASS vision_'){throw ($testName+' checks failed')}
    }
} finally { Pop-Location }
