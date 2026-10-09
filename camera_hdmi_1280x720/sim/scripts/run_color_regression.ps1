param([string]$ModelSimBin='C:/altera/14.1/modelsim_ase/win32aloem',[switch]$Full,[string[]]$Only=@())
$ErrorActionPreference='Stop'
$root=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
$run=Join-Path $root 'sim/color_regression'
New-Item -ItemType Directory -Path $run -Force | Out-Null
Push-Location $run
try {
 if(-not(Test-Path work)){& "$ModelSimBin/vlib.exe" work}
 $src=@(Get-ChildItem "$root/user_source/hdl_source/vision/*.v" | Select-Object -ExpandProperty FullName)
 $src+=@(Get-ChildItem "$root/user_source/hdl_source/uics500_cfg/*.v" | Select-Object -ExpandProperty FullName)
 $src+="$root/user_source/hdl_source/video_out.v"
 $src+="$root/user_source/hdl_source/video_in.v"
 $src+="$root/user_source/hdl_source/data_96bit_to_128bit.v"
 $src | ForEach-Object { [pscustomobject]@{Path=$_;SHA256=(Get-FileHash -LiteralPath $_ -Algorithm SHA256).Hash} } | ConvertTo-Json | Set-Content compiled_sources.json
 & "$ModelSimBin/vlog.exe" -work work @src *> compile.log
 if($LASTEXITCODE -ne 0){throw 'RTL compilation failed: compile.log'}
 $tb=@(Get-ChildItem "$root/sim/tb/*" -Include *.v,*.sv | Select-Object -ExpandProperty FullName)
 & "$ModelSimBin/vlog.exe" -sv -work work @tb *> compile_tb.log
 if($LASTEXITCODE -ne 0){throw 'Test compilation failed: compile_tb.log'}
 $tests=@('tb_vision_buzzer','tb_vision_inspection','tb_inspection_production','tb_color_stability','tb_color_noise','tb_color_lighting_objects','tb_awb_frame','tb_awb_black_level','tb_awb_reference','tb_awb_black_reference','tb_camera_write_guard','tb_camera_black_guard','tb_color_scene','tb_color_counts','tb_vision_objects','tb_vision_auto_exposure','tb_vision_camera_i2c','tb_vision_i2c_timing','tb_vision_osd_numbers','tb_vision_integration')
 if($Full){$tests+=@('tb_vision_objects_fullframe','tb_color_fullframe','tb_color_ae_recovery')}
 if($Only.Count -gt 0){$tests=$Only}
 foreach($test in $tests){
  & "$ModelSimBin/vsim.exe" -c -novopt -lib work $test -l "$test.log" -do 'run -all; quit -f' *> "$test.console.log"
  $log=Get-Content "$test.log" -Raw
  if($LASTEXITCODE -ne 0 -or $log -match '(?im)(\*\* (Fatal|Error)|^# FAIL|^# .* FAIL)' -or $log -notmatch 'PASS'){throw "Regression failed: $test.log"}
  Write-Output "PASS $test"
 }
}finally{Pop-Location}
