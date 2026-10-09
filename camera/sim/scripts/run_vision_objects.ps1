param([string]$ModelSimBin='C:\altera\14.1\modelsim_ase\win32aloem')
$ErrorActionPreference='Stop'
$simDir=Split-Path -Parent $PSScriptRoot
Push-Location $simDir
try {
    if(-not (Test-Path -LiteralPath 'objects_work')) { & (Join-Path $ModelSimBin 'vlib.exe') objects_work }
    & (Join-Path $ModelSimBin 'vlog.exe') -work objects_work '../user_source/hdl_source/vision/vision_color_classifier.v' '../user_source/hdl_source/vision/vision_objects.v' 'tb/tb_vision_objects.v' 'tb/tb_vision_objects_fullframe.v'
    if($LASTEXITCODE -ne 0) { throw 'vision_objects compilation failed' }
    foreach($testName in @('tb_vision_objects','tb_vision_objects_fullframe')) {
        $testLog=$testName+'.log'
        & (Join-Path $ModelSimBin 'vsim.exe') -c -novopt -lib objects_work $testName -l $testLog -do 'run -all; quit -f'
        if($LASTEXITCODE -ne 0) { throw ($testName+' simulation process failed') }
        $testText=Get-Content -LiteralPath $testLog -Raw
        if($testText -match '(?m)^# FAIL|\*\* Error|\*\* Fatal' -or $testText -notmatch 'PASS vision_objects') { throw ($testName+' checks failed; see '+$testLog) }
    }
} finally { Pop-Location }
