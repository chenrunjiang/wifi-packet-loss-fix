<#
.SYNOPSIS
  禁止 Windows 关闭无线网卡供电（PnPCapabilities=24）；如网卡支持"省电"属性则一并禁用。
  Disable NIC device power management (PnPCapabilities=24); disable vendor "power saving" if present.

.DESCRIPTION
  自动识别无线网卡（不限品牌），定位其驱动注册表键。
  - PnPCapabilities = 24：等效于设备管理器取消勾选"允许计算机关闭此设备以节约电源"（通用）
  - LowPowerEnable = 0：仅当驱动已存在该值时写入（MediaTek MT7921/MT7922 的"省电"开关）

  需要管理员权限。为使设置生效，脚本会重启一次无线网卡（网络断开约 5 秒）。
#>
#Requires -RunAsAdministrator
$ErrorActionPreference = 'Stop'

$adapter = Get-NetAdapter -Physical |
  Where-Object { $_.InterfaceDescription -match 'Wi-?Fi|Wireless|WLAN|802\.11' -and $_.Status -ne 'Not Present' } |
  Select-Object -First 1

if (-not $adapter) {
  Write-Error '未找到无线网卡 / No wireless adapter found.'
  exit 1
}
Write-Host "目标网卡: $($adapter.InterfaceDescription)  (接口: $($adapter.Name))" -ForegroundColor Cyan

# 通过 NetCfgInstanceId = 网卡 InterfaceGuid 定位驱动 class key
$CLASS_KEY = 'HKLM:\SYSTEM\CurrentControlSet\Control\Class\{4d36e972-e325-11ce-bfc1-08002be10318}'
$driverKey = Get-ChildItem $CLASS_KEY |
  Where-Object { (Get-ItemProperty $_.PSPath -ErrorAction SilentlyContinue).NetCfgInstanceId -eq $adapter.InterfaceGuid } |
  Select-Object -First 1

if (-not $driverKey) {
  Write-Error '未找到网卡驱动注册表键 / Driver registry key not found.'
  exit 1
}
Write-Host "驱动键: $($driverKey.PSChildName)"

Set-ItemProperty -Path $driverKey.PSPath -Name 'PnPCapabilities' -Value 24 -Type DWord
Write-Host "  [OK] PnPCapabilities = 24（禁止 Windows 关闭网卡供电）" -ForegroundColor Green

# MTK 专属"省电"开关：仅在驱动已定义该值时修改，避免给其他网卡写入无意义键值
$lowPower = Get-ItemProperty -Path $driverKey.PSPath -Name 'LowPowerEnable' -ErrorAction SilentlyContinue
if ($null -ne $lowPower) {
  Set-ItemProperty -Path $driverKey.PSPath -Name 'LowPowerEnable' -Value 0 -Type DWord
  Write-Host "  [OK] LowPowerEnable = 0（禁用网卡省电）" -ForegroundColor Green
} else {
  Write-Host "  [--] 该网卡无 LowPowerEnable 属性，跳过（正常，非 MTK 网卡）"
}

Write-Host "`n重启无线网卡使设置生效（网络将断开约 5 秒）..." -ForegroundColor Yellow
Disable-NetAdapter -Name $adapter.Name -Confirm:$false
Start-Sleep -Seconds 3
Enable-NetAdapter -Name $adapter.Name -Confirm:$false
Start-Sleep -Seconds 5

$after = Get-NetAdapter -Name $adapter.Name
Write-Host "网卡状态: $($after.Status)，链路速率: $($after.LinkSpeed)" -ForegroundColor Cyan
Write-Host "完成。请重新连接 Wi-Fi 后运行 Test-GatewayPing.ps1 验证。" -ForegroundColor Yellow
