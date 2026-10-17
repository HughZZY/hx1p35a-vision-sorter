[CmdletBinding()]
param(
    # 缺省取 build/ 下最新的 camera_integrated.bit
    [string]$BitFile = '',
    [string]$TdDir = 'D:/app/TD_6.2.1/bin',
    [string]$HostName = '127.0.0.1',
    [int]$Port = 5555,
    [switch]$StartServer
)

$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path $PSScriptRoot -Parent

# --- 1. 定位 bitstream ---------------------------------------------------
if (-not $BitFile) {
    $newest = Get-ChildItem -LiteralPath (Join-Path $projectRoot 'build') -Directory -ErrorAction SilentlyContinue |
        Where-Object { Test-Path -LiteralPath (Join-Path $_.FullName 'camera_integrated.bit') } |
        Sort-Object Name -Descending | Select-Object -First 1
    if (-not $newest) { throw "No bitstream found under $projectRoot\build" }
    $BitFile = Join-Path $newest.FullName 'camera_integrated.bit'
}
if (-not (Test-Path -LiteralPath $BitFile -PathType Leaf)) { throw "Bitstream not found: $BitFile" }
$BitFile = [IO.Path]::GetFullPath($BitFile).Replace('\', '/')
Write-Output "BIT=$BitFile"

# --- 2. 确认 hwserver 在监听 --------------------------------------------
$listening = Get-NetTCPConnection -LocalPort $Port -State Listen -ErrorAction SilentlyContinue
if (-not $listening) {
    if ($StartServer) {
        $hw = Join-Path $TdDir 'hwserver.exe'
        if (-not (Test-Path -LiteralPath $hw)) { throw "hwserver not found: $hw" }
        Start-Process -FilePath $hw -ArgumentList '-r', '-s', $Port | Out-Null
        Write-Output "HWSERVER=started on $Port"
        Start-Sleep -Seconds 2
    } else {
        throw "Port $Port not listening. Start it first:  & '$TdDir\hwserver.exe' -r -s $Port   (or re-run with -StartServer)"
    }
} else {
    Write-Output "HWSERVER=already listening on $Port"
}

# --- 3. 生成下载脚本并执行 ----------------------------------------------
$stamp = Get-Date -Format 'yyyyMMdd_HHmmss'
$logDir = Join-Path $projectRoot 'sim/board_precheck'
New-Item -ItemType Directory -Path $logDir -Force | Out-Null
$cmds = Join-Path $logDir "sram_download_$stamp.cmds"
$log  = Join-Path $logDir "sram_download_$stamp.log"

@(
    "connect_cable -host_name ${HostName}:${Port}",
    'connect_cable -current',
    "download -mode jtag -bit {$BitFile}",
    'exit'
) | Set-Content -LiteralPath $cmds -Encoding ascii
Write-Output "CMDS=$cmds"

$td = Join-Path $TdDir 'td_commands_prompt.exe'
if (-not (Test-Path -LiteralPath $td)) { throw "TD not found: $td" }
& $td $cmds.Replace('\', '/') 2>&1 | Tee-Object -FilePath $log
$code = $LASTEXITCODE

$ok = Select-String -LiteralPath $log -Pattern 'PRG-2014' -Quiet
$err = Select-String -LiteralPath $log -Pattern 'ERROR|ERROR-' -Quiet
Write-Output "EXIT=$code"
Write-Output "STATUS=$(if ($ok -and -not $err) { 'OK: chip validated, SRAM programmed (lost on power-off)' } else { 'CHECK LOG: ' + $log })"
Write-Output "LOG=$log"
