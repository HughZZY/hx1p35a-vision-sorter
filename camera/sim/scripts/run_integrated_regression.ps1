[CmdletBinding()]
param([switch]$Full,[switch]$Render)
$ErrorActionPreference='Stop'
foreach($script in @('run_vision_controls.ps1','run_vision_objects.ps1','run_vision_auto_exposure.ps1','run_video_out_alignment.ps1','run_vision_snapshot_cdc.ps1')) {
 & (Join-Path $PSScriptRoot $script)
 if(-not $?){throw "Regression failed: $script"}
}
& (Join-Path $PSScriptRoot 'run_vision_edge.ps1') -Full:$Full
& (Join-Path $PSScriptRoot 'run_vision_integration.ps1') -Full:$Full -Render:$Render
Write-Output 'Integrated RTL regressions completed. TD implementation and board validation are separate.'
