[CmdletBinding()]
param([string]$BuildDir='')
$ErrorActionPreference='Stop'
$projectRoot=Split-Path $PSScriptRoot -Parent
$rtl=Join-Path $projectRoot 'user_source/hdl_source'
$alText=Get-Content -LiteralPath (Join-Path $PSScriptRoot 'camera.al') -Raw
$required=@('vision_mode_ctrl','vision_delay','vision_window3','vision_gaussian5','vision_edge_stream','vision_threshold_gauss3','vision_auto_threshold','vision_unsigned_divider','vision_objects','vision_text_osd','vision_osd_numbers','vision_pipeline','vision_hdmi_adapter','vision_buzzer','vision_snapshot_cdc')
foreach($name in $required) {
 $rel="vision/$name.v"
 if(-not(Test-Path -LiteralPath (Join-Path $rtl $rel)) -or $alText -notmatch [regex]::Escape($rel)){throw "Missing RTL or project registration: $rel"}
}
foreach($name in @('vision_auto_exposure_top','vision_i2c_write','uicfgcs500','uics500reg','uics500regAE')) {
 $rel="uics500_cfg/$name.v"
 if(-not(Test-Path -LiteralPath (Join-Path $rtl $rel)) -or $alText -notmatch [regex]::Escape($rel)){throw "Missing camera RTL or registration: $rel"}
}
$top=Get-Content -LiteralPath (Join-Path $rtl 'design_top_wrapper.v') -Raw
foreach($name in @('vision_hdmi_adapter','vision_mode_ctrl','vision_auto_exposure_top','vision_snapshot_cdc','vision_buzzer','u_ddr_read_token')) {
 if($top -notmatch $name){throw "Missing integration: $name"}
}
if($top -match 'input\s+wire\s+I_rst_n\s*,' -or $top -match 'O_screen_pwm'){throw 'Legacy non-board reset/PWM ports remain'}
if($top -notmatch 'assign\s+S_vision_rd_req\s*=\s*S_hdmi_de'){throw 'DDR request is not tied to original VTC DE'}
$adc=Get-Content -LiteralPath (Join-Path $projectRoot 'user_source/constraints_source/pin.adc') -Raw
foreach($pin in @('D5','A9','B9','C7','C12')){if($adc -notmatch "\b$pin\b"){throw "Missing pin: $pin"}}
if(-not(Test-Path -LiteralPath (Join-Path $PSScriptRoot 'camera.sdc'))){throw 'Missing SDC'}
Write-Output 'SOURCE_CHECK=PASS (registration, top wiring, constraints; not synthesis or timing proof)'
if($BuildDir) {
 $resolved=(Resolve-Path -LiteralPath $BuildDir).Path
 foreach($name in @('build.ok','source_sha256.json','final_timing.rpt','camera_integrated.bit','bitstream.sha256')) {
  if(-not(Test-Path -LiteralPath (Join-Path $resolved $name))){throw "Incomplete integrated build: $name"}
 }
 $sha=(Get-FileHash -LiteralPath (Join-Path $resolved 'camera_integrated.bit') -Algorithm SHA256).Hash
 if((Get-Content -LiteralPath (Join-Path $resolved 'bitstream.sha256') -Raw) -notmatch $sha){throw 'Bitstream hash mismatch'}
 Write-Output "INTEGRATED_BITSTREAM_SHA256=$sha"
 . (Join-Path $PSScriptRoot 'validate_final_timing.ps1')
 $qualification=Get-FinalTimingValidation -ReportPath (Join-Path $resolved 'final_timing.rpt')
 if(-not $qualification.Qualified){throw ('TIMING_QUALIFIED=false: '+($qualification.Issues -join '; '))}
 Write-Output "TIMING_QUALIFIED=true SWNS=$($qualification.SetupWNSns) STNS=$($qualification.SetupTNSns) HWNS=$($qualification.HoldWNSns) HTNS=$($qualification.HoldTNSns)"
} else {Write-Output 'BUILD_CHECK=NOT_REQUESTED. Old independent bitstreams do not validate this RTL.'}
