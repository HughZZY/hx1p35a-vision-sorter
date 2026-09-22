$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path $PSScriptRoot -Parent
$top = Join-Path $projectRoot 'user_source/hdl_source/design_top_wrapper.v'
$al = Join-Path $PSScriptRoot 'camera.al'
$bitFiles = @(Get-ChildItem $PSScriptRoot -Recurse -File -Include *.bit,*.bin,*.fs -ErrorAction SilentlyContinue)
$topText = Get-Content $top -Raw
$alText = Get-Content $al -Raw
$pipelineInstantiated = $topText -match '(?m)^\s*(vision_pipeline|vision_hdmi_adapter)\s*(#\(|\w+\s*#?\()'
$pipelineRegistered = $alText -match 'vision/vision_pipeline\.v'
Write-Output "TOP_MODULE=design_top_wrapper"
Write-Output "PIPELINE_REGISTERED=$pipelineRegistered"
Write-Output "PIPELINE_INSTANTIATED=$pipelineInstantiated"
Write-Output "PIN_CONSTRAINT=$(Test-Path (Join-Path $projectRoot 'user_source/constraints_source/pin.adc'))"
Write-Output "SDC_CONSTRAINT=$(Test-Path (Join-Path $PSScriptRoot 'camera.sdc'))"
Write-Output "BITSTREAM_COUNT=$($bitFiles.Count)"
if (-not $pipelineRegistered) { throw 'vision_pipeline is not registered in camera.al' }
if (-not $pipelineInstantiated) { throw 'vision_pipeline is not instantiated by design_top_wrapper' }
if ($bitFiles.Count -eq 0) { throw 'No project bitstream exists' }
