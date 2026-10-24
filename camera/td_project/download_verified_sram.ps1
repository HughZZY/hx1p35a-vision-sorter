[CmdletBinding()]
param([Parameter(Mandatory=$true)][string]$BuildDirectory,[string]$TdExecutable='E:/TD/bin/td_commands_prompt.exe')
$ErrorActionPreference='Stop'
$root=[IO.Path]::GetFullPath($BuildDirectory).Replace('\','/')
$manifest=Get-Content -LiteralPath "$root/sram_image_manifest.json" -Raw | ConvertFrom-Json
if($manifest.ProgrammingScope -ne 'SRAM_ONLY' -or $manifest.Device -ne 'PH1P35MDG324'){throw 'Unexpected image scope/device'}
foreach($item in @(@('camera_integrated.bit',$manifest.BitSHA256),@('camera_integrated.bmk',$manifest.MaskSHA256),@('routed.db',$manifest.RoutedDatabaseSHA256),@('final_timing.rpt',$manifest.TimingReportSHA256))){
 if((Get-FileHash -LiteralPath "$root/$($item[0])").Hash -ne $item[1]){throw "Hash mismatch: $($item[0])"}
}
. (Join-Path $PSScriptRoot 'validate_final_timing.ps1')
if(-not (Get-FinalTimingValidation -ReportPath "$root/final_timing.rpt").Qualified){throw 'Final timing is not qualified'}
$run=Join-Path $root ('sram_test_'+(Get-Date -Format 'yyyyMMdd_HHmmss_fff'))
New-Item -ItemType Directory -Path $run | Out-Null
$run=$run.Replace('\','/')
function Invoke-TdChecked([string]$Name,[string[]]$Commands) {
 $scriptPath="$run/$Name.cmds"; $logPath="$run/$Name.log"
 [IO.File]::WriteAllLines($scriptPath,$Commands,[Text.Encoding]::ASCII)
 & $TdExecutable $scriptPath *> $logPath
 $code=$LASTEXITCODE; $log=[IO.File]::ReadAllText($logPath)
 if($code -ne 0 -or $log -match '(?i)\bERROR\b|FATAL'){throw "$Name failed; inspect $logPath"}
 return $log
}
Push-Location $run
try {
 $id=Invoke-TdChecked 'identify' @('connect_cable -host_name 127.0.0.1:5555','read_device_id -host_name 127.0.0.1:5555','exit')
 if($id -notmatch '(?m)^PH1P35MDG324\s*$'){throw 'Target identity not confirmed'}
 # Fixed modes only: no SPI, Flash erase/program, or arbitrary command input.
 $download=Invoke-TdChecked 'download_sram' @('connect_cable -host_name 127.0.0.1:5555','connect_cable -current',
  "download -mode jtag -bit {$root/camera_integrated.bit}",'exit')
 if($download -notmatch 'PRG-2014.*Chip validation success: PH1P35MDG324' -or $download -notmatch 'finish command "download -mode jtag'){throw 'SRAM download completion not confirmed'}
 $verify=Invoke-TdChecked 'readback_sram' @('connect_cable -host_name 127.0.0.1:5555','connect_cable -current',
  "download -mode x_rdbk -bit {$root/camera_integrated.bit}",'exit')
 if($verify -notmatch 'PRG-2014.*Chip validation success: PH1P35MDG324' -or $verify -notmatch 'PRG-2508.*camera_integrated\.bmk' -or $verify -notmatch 'finish command "download -mode x_rdbk'){throw 'Masked SRAM readback completion not confirmed'}
 [ordered]@{Scope='SRAM_ONLY';Device='PH1P35MDG324';BitSHA256=$manifest.BitSHA256;MaskSHA256=$manifest.MaskSHA256;DownloadCompleted=$true;MaskedReadbackCompleted=$true;FlashModified=$false;BoardFunctionVerified=$false} |
  ConvertTo-Json | Set-Content -LiteralPath "$run/download_result.json" -Encoding utf8
 Write-Output "SRAM_DOWNLOAD_AND_READBACK_PASS=$run"
 Write-Output 'FLASH_UNTOUCHED; board-visible functional observations still required.'
} finally {Pop-Location}
