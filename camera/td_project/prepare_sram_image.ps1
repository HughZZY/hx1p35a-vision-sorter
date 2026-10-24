[CmdletBinding()]
param([Parameter(Mandatory=$true)][string]$BuildDirectory,[string]$TdExecutable='E:/TD/bin/td_commands_prompt.exe')
$ErrorActionPreference='Stop'
$root=[IO.Path]::GetFullPath($BuildDirectory).Replace('\','/')
foreach($file in @('routed.db','final_timing.rpt','routed_area.rpt','source_sha256.json','console.log')) {
 if(-not(Test-Path -LiteralPath "$root/$file")){throw "Missing $file"}
}
if(Test-Path -LiteralPath "$root/camera_integrated.bit"){throw 'Bitstream already exists; inspect its manifest instead of overwriting it'}
. (Join-Path $PSScriptRoot 'validate_final_timing.ps1')
$timing=Get-FinalTimingValidation -ReportPath "$root/final_timing.rpt"
if(-not $timing.Qualified){throw 'Routed setup/hold qualification failed'}
$area=[IO.File]::ReadAllText("$root/routed_area.rpt")
$slices=[regex]::Match($area,'(?m)^#slice\s+(\d+)\s+out of\s+(\d+)')
if(-not $slices.Success -or [int]$slices.Groups[1].Value -gt [int]$slices.Groups[2].Value){throw 'Routed slice capacity failed'}
$routeLog=[IO.File]::ReadAllText("$root/console.log")
if($routeLog -notmatch 'No multi-drive' -or $routeLog -notmatch 'No abnormal timing path' -or $routeLog -notmatch 'over cnt = 0\(0%\), over = 0, worst = 0'){throw 'Missing completed routing checks'}
$pins=[IO.File]::ReadAllText("$root/user_source/constraints_source/pin.adc")
foreach($assignment in @(@('O_servo_pwm','C18'),@('O_servo_pwm_green','D15'),@('O_servo_pwm_blue','E16'))){
 $pattern='(?m)set_pin_assignment\s*\{\s*'+$assignment[0]+'\s*\}\s*\{[^}]*LOCATION\s*=\s*'+$assignment[1]+'\s*;[^}]*IOSTANDARD\s*=\s*LVCMOS33'
 if($pins -notmatch $pattern){throw "Unverified pin assignment: $($assignment[0])"}
}
$databaseHash=(Get-FileHash -LiteralPath "$root/routed.db" -Algorithm SHA256).Hash
$commands=@"
import_device ph1_35p.db -package PH1P35MDG324 -speed 3
import_db {$root/routed.db}
bitgen -bit {$root/camera_integrated.bit} -gen_mask
exit
"@
[IO.File]::WriteAllText("$root/bitgen_for_sram.cmds",$commands,[Text.UTF8Encoding]::new($false))
Push-Location $root
try {
 & $TdExecutable "$root/bitgen_for_sram.cmds" *> "$root/bitgen_for_sram.log"
 if($LASTEXITCODE -ne 0){throw 'Bitgen process failed'}
} finally {Pop-Location}
$log=[IO.File]::ReadAllText("$root/bitgen_for_sram.log")
if($log -match '(?i)\bERROR\b|FATAL' -or $log -notmatch 'finish command "bitgen'){throw 'Bitgen did not complete cleanly; inspect log'}
foreach($name in @('camera_integrated.bit','camera_integrated.bmk')){
 if(-not(Test-Path "$root/$name") -or (Get-Item "$root/$name").Length -eq 0){throw "Missing or empty $name"}
}
if((Get-FileHash "$root/routed.db").Hash -ne $databaseHash){throw 'Routed database changed during image generation'}
$manifest=[ordered]@{
 SchemaVersion=1;ProgrammingScope='SRAM_ONLY';Device='PH1P35MDG324';
 BuildDirectory=$root;RoutedDatabaseSHA256=$databaseHash;
 TimingReportSHA256=$timing.ReportSHA256;SetupWNSns=$timing.SetupWNSns;HoldWNSns=$timing.HoldWNSns;
 BitFile='camera_integrated.bit';BitSHA256=(Get-FileHash "$root/camera_integrated.bit").Hash;
 MaskFile='camera_integrated.bmk';MaskSHA256=(Get-FileHash "$root/camera_integrated.bmk").Hash;
 PinAssignment='R:J2-1/C18; G:J2-2/D15; B:J2-4/E16';
 BoardFunctionVerified=$false;FlashModified=$false
}
$manifest | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath "$root/sram_image_manifest.json" -Encoding utf8
Write-Output "SRAM_IMAGE_READY=$root/sram_image_manifest.json"
