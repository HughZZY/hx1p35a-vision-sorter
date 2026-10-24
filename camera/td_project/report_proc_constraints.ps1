param([Parameter(Mandatory=$true)][string]$BuildDirectory,[string]$TdExecutable='E:/TD/bin/td_commands_prompt.exe')
$ErrorActionPreference='Stop'
$root=[IO.Path]::GetFullPath($BuildDirectory).Replace('\','/')
if(-not(Test-Path -LiteralPath "$root/routed.db")){throw 'routed.db is required; synthesis results cannot qualify routing'}
$commands=@"
import_device ph1_35p.db -package PH1P35MDG324 -speed 3
import_db {$root/routed.db}
update_timing -mode final
report_timing_exception -file {$root/final_exceptions.rpt} -ep_num 64 -path_num 1
report_route_status -drc
report_route_status -file {$root/final_route_status.rpt}
check_timing -verbose -file {$root/final_check_timing.rpt}
analyze_clock -detail -all
report_abnormal_timing_target -file {$root/final_abnormal_targets.rpt}
report_timing_ignored -file {$root/final_ignored_timing.rpt} -ep_num 64 -path_num 1
export_sdc -file {$root/effective_constraints.sdc}
exit
"@
[IO.File]::WriteAllText("$root/report_proc_constraints.cmds",$commands,[Text.UTF8Encoding]::new($false))
Push-Location $root
try {
 & $TdExecutable "$root/report_proc_constraints.cmds" *> "$root/proc_constraints_console.log"
 if($LASTEXITCODE -ne 0 -or -not(Test-Path "$root/final_exceptions.rpt")){throw 'Timing exception audit failed'}
 $report=[IO.File]::ReadAllText("$root/final_exceptions.rpt")
 if($report -notmatch 'S_proc_ticks_gray' -or $report -notmatch 'S_proc_ticks_gray_meta'){throw 'PROC Gray crossing absent from report'}
 Write-Output "PROC_EXCEPTION_REPORT=$root/final_exceptions.rpt"
 Write-Output 'Inspect matched paths and worst slack before qualifying the crossing.'
} finally {Pop-Location}
