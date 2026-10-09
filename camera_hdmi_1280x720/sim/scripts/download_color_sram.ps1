param([Parameter(Mandatory=$true)][string]$BuildDirectory,
 [string]$TdExecutable='D:/FPGA/Anlogic/TD6.2.1/bin/td_commands_prompt.exe')
$ErrorActionPreference='Stop'
$build=(Resolve-Path -LiteralPath $BuildDirectory).Path
$qualification=Get-Content -LiteralPath (Join-Path $build 'timing_qualification.json') -Raw | ConvertFrom-Json
if(-not $qualification.Qualified){throw 'SRAM download requires qualified routed setup/hold timing.'}
$bit=Join-Path $build 'camera_integrated.bit'
$mask=Join-Path $build 'camera_integrated.bmk'
if(-not(Test-Path -LiteralPath $mask)){throw 'Matching bitgen mask is missing.'}
$bitHash=(Get-FileHash -LiteralPath $bit -Algorithm SHA256).Hash
if($bitHash -ne $qualification.BitstreamSHA256){throw 'Bitstream does not match the timing qualification record.'}
$board=Join-Path $build 'board'
New-Item -ItemType Directory -Path $board -Force | Out-Null
$bitPath=$bit.Replace('\','/')
$commands=@"
connect_cable -host_name 127.0.0.1:5555
connect_cable -current
read_device_id -host_name 127.0.0.1:5555
download -mode jtag -bit $bitPath
download -mode x_rdbk -bit $bitPath
exit
"@
$commandFile=Join-Path $board 'sram.cmds'
$commands | Set-Content -LiteralPath $commandFile -Encoding ascii
Push-Location $board
try {
 & $TdExecutable $commandFile.Replace('\','/') *> sram.log
 $exitCode=$LASTEXITCODE
 $log=Get-Content -LiteralPath sram.log -Raw
 $passed=$exitCode -eq 0 -and $log -match 'PH1P35MDG324' -and $log -match 'PRG-2014' -and
   $log -match 'PRG-2508' -and $log -notmatch '(?i)\bERROR\b|failed|mismatch'
 [pscustomobject]@{Bitstream=$bit;BitstreamSHA256=$bitHash;MaskSHA256=(Get-FileHash $mask -Algorithm SHA256).Hash;
   ExitCode=$exitCode;LogChecksPassed=$passed;RequiresReadbackCompletionReview=$true;Operation='volatile SRAM only'} |
   ConvertTo-Json | Set-Content -LiteralPath sram_result.json
 if(-not $passed){throw 'Download/readback log checks failed; inspect sram.log.'}
 Write-Output 'SRAM download log checks passed. Confirm readback completion in sram.log.'
} finally {Pop-Location}
