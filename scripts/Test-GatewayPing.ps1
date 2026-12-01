<#
.SYNOPSIS
  带时间戳持续 ping 默认网关，用于复现/验证"插拔电源后 Wi-Fi 丢包"。
  Timestamped continuous ping to the default gateway to reproduce/verify power-switch packet loss.

.DESCRIPTION
  优先取无线网卡接口的默认网关（避免 VPN/代理虚拟网卡干扰）。
  测试期间请拔掉电源、再插回，观察对应时间段是否出现 TIMEOUT 或 100ms+ 延迟尖峰。
  日志保存在当前目录 ping-log-*.txt。普通用户权限即可运行。

.PARAMETER Count
  ping 次数（约等于秒数），默认 120。

.PARAMETER Gateway
  手动指定网关 IP（如 192.168.1.1）。不指定时自动探测无线网卡的默认网关。
#>
param(
  [int]$Count = 120,
  [string]$Gateway
)

if (-not $Gateway) {
  $wifi = Get-NetAdapter -Physical -ErrorAction SilentlyContinue |
    Where-Object { $_.InterfaceDescription -match 'Wi-?Fi|Wireless|WLAN|802\.11' -and $_.Status -eq 'Up' } |
    Select-Object -First 1
  $route = $null
  if ($wifi) {
    $route = Get-NetRoute -DestinationPrefix '0.0.0.0/0' -InterfaceIndex $wifi.ifIndex -ErrorAction SilentlyContinue |
      Sort-Object RouteMetric | Select-Object -First 1
  }
  if (-not $route) {
    $route = Get-NetRoute -DestinationPrefix '0.0.0.0/0' -ErrorAction SilentlyContinue |
      Sort-Object RouteMetric | Select-Object -First 1
  }
  if (-not $route) { Write-Error '未找到默认网关，请确认已连接网络，或用 -Gateway 参数手动指定。'; exit 1 }
  $Gateway = $route.NextHop
}

$logFile = Join-Path (Get-Location) ("ping-log-{0:yyyyMMdd-HHmmss}.txt" -f (Get-Date))
Write-Host "网关: $Gateway  次数: $Count  日志: $logFile" -ForegroundColor Cyan
Write-Host "测试期间请拔掉电源、再插回，观察对应时间段的延迟变化。" -ForegroundColor Yellow
Write-Host ""

$results = @()
1..$Count | ForEach-Object {
  $ts = Get-Date -Format 'HH:mm:ss'
  $r = Test-Connection -ComputerName $Gateway -Count 1 -ErrorAction SilentlyContinue
  if ($r) {
    $ms = [int]$r.ResponseTime
    $results += $ms
    $line = "$ts  ${ms}ms"
    if ($ms -ge 100) { Write-Host $line -ForegroundColor Red }
    elseif ($ms -ge 20) { Write-Host $line -ForegroundColor Yellow }
    else { Write-Host $line }
  } else {
    $line = "$ts  TIMEOUT"
    Write-Host $line -ForegroundColor Red
  }
  $line | Out-File $logFile -Append -Encoding utf8
  if ($_ -lt $Count) { Start-Sleep -Seconds 1 }
}

$lost = $Count - $results.Count
"已发送=$Count 已接收=$($results.Count) 丢失=$lost ($([math]::Round($lost*100.0/$Count,1))%)" |
  Tee-Object -FilePath $logFile -Append
if ($results.Count -gt 0) {
  $m = $results | Measure-Object -Minimum -Maximum -Average
  "最短=$($m.Minimum)ms 最长=$($m.Maximum)ms 平均=$([math]::Round($m.Average,1))ms" |
    Tee-Object -FilePath $logFile -Append
}
Write-Host ""
Write-Host "解读：若丢包/尖峰集中在拔电或插回时刻之后，符合 PCIe ASPM 电源切换问题，" -ForegroundColor Cyan
Write-Host "请以管理员运行 Fix-WiFiPowerSchemes.ps1 与 Disable-WiFiAdapterPowerSaving.ps1 后复测。" -ForegroundColor Cyan
