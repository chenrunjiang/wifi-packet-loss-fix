<#
.SYNOPSIS
  一键修复 Wi-Fi 莫名丢包 / ping 高 / 断流（电源管理与 PCIe ASPM 类问题）。
  One-click fix for unexplained Wi-Fi packet loss / latency spikes (power management / PCIe ASPM).

.DESCRIPTION
  做三件事：
  1. 全部电源方案（AC+DC）：无线适配器节能 = 最高性能，PCIe ASPM = 关闭。
     防止厂商软件（如华硕 Armoury Crate）插拔电源自动切换方案后修复失效。
  2. 无线网卡：PnPCapabilities = 24（禁止 Windows 关闭网卡供电）。
     若驱动存在 LowPowerEnable（MediaTek "省电"开关）则一并设为 0。
  3. 重启一次无线网卡使设置生效（网络断开约 5 秒）。

  以管理员身份运行：右键 → 使用 PowerShell 运行；或管理员 PowerShell 中执行：
    powershell -ExecutionPolicy Bypass -File .\Fix-WiFiPacketLoss.ps1
#>
#Requires -RunAsAdministrator
$ErrorActionPreference = 'Stop'

# ---------- 1. 电源方案 ----------
$SUB_WIRELESS = '19cbb8fa-5279-450e-9fac-8a3d5fedd0c1'
$SET_WIRELESS = '12bbebe6-58d6-4636-95bb-3217ef867c1a'
$SUB_PCIEXPRESS = '501a4d13-42af-4429-9fd1-a8218c268e20'
$SET_ASPM = 'ee12f906-d277-404b-b6da-e5fa1a576df5'

$schemes = powercfg /list |
  Select-String 'GUID:\s*([0-9a-fA-F-]{36})' |
  ForEach-Object { $_.Matches[0].Groups[1].Value } |
  Sort-Object -Unique

Write-Host "[1/3] 修复 $($schemes.Count) 个电源方案（无线节能=最高性能，PCIe ASPM=关闭，AC+DC）" -ForegroundColor Cyan
foreach ($guid in $schemes) {
  powercfg /setacvalueindex $guid $SUB_WIRELESS $SET_WIRELESS 0 | Out-Null
  powercfg /setdcvalueindex $guid $SUB_WIRELESS $SET_WIRELESS 0 | Out-Null
  powercfg /setacvalueindex $guid $SUB_PCIEXPRESS $SET_ASPM 0 | Out-Null
  powercfg /setdcvalueindex $guid $SUB_PCIEXPRESS $SET_ASPM 0 | Out-Null
}
powercfg /setactive SCHEME_CURRENT | Out-Null
Write-Host "      完成" -ForegroundColor Green

# ---------- 2. 无线网卡 ----------
Write-Host "[2/3] 关闭无线网卡设备节电" -ForegroundColor Cyan
$adapter = Get-NetAdapter -Physical |
  Where-Object { $_.InterfaceDescription -match 'Wi-?Fi|Wireless|WLAN|802\.11' -and $_.Status -ne 'Not Present' } |
  Select-Object -First 1

if (-not $adapter) {
  Write-Warning '未找到无线网卡，电源方案部分已修复，网卡部分跳过。'
  exit 0
}
Write-Host "      网卡: $($adapter.InterfaceDescription)"

$CLASS_KEY = 'HKLM:\SYSTEM\CurrentControlSet\Control\Class\{4d36e972-e325-11ce-bfc1-08002be10318}'
$driverKey = Get-ChildItem $CLASS_KEY |
  Where-Object { (Get-ItemProperty $_.PSPath -ErrorAction SilentlyContinue).NetCfgInstanceId -eq $adapter.InterfaceGuid } |
  Select-Object -First 1

if ($driverKey) {
  Set-ItemProperty -Path $driverKey.PSPath -Name 'PnPCapabilities' -Value 24 -Type DWord
  Write-Host "      PnPCapabilities = 24" -ForegroundColor Green
  if ($null -ne (Get-ItemProperty -Path $driverKey.PSPath -Name 'LowPowerEnable' -ErrorAction SilentlyContinue)) {
    Set-ItemProperty -Path $driverKey.PSPath -Name 'LowPowerEnable' -Value 0 -Type DWord
    Write-Host "      LowPowerEnable = 0（MediaTek 省电已禁用）" -ForegroundColor Green
  }
} else {
  Write-Warning '未定位到网卡驱动注册表键，请手动在设备管理器中取消勾选"允许计算机关闭此设备以节约电源"。'
}

# ---------- 3. 重启网卡 ----------
Write-Host "[3/3] 重启无线网卡（网络断开约 5 秒）" -ForegroundColor Cyan
Disable-NetAdapter -Name $adapter.Name -Confirm:$false
Start-Sleep -Seconds 3
Enable-NetAdapter -Name $adapter.Name -Confirm:$false
Start-Sleep -Seconds 5
Write-Host "      网卡状态: $((Get-NetAdapter -Name $adapter.Name).Status)" -ForegroundColor Green

Write-Host ""
Write-Host "全部完成，无需重启电脑。重新连接 Wi-Fi 后验证：" -ForegroundColor Yellow
Write-Host "  ping -t 你的网关地址（如 ping -t 192.168.1.1）" -ForegroundColor Yellow
Write-Host "  观察几分钟，并可尝试插拔电源，延迟应稳定在个位数 ms、无超时。" -ForegroundColor Yellow
