<#
.SYNOPSIS
  关闭全部 Windows 电源方案的 PCIe ASPM，并将无线适配器节能模式设为最高性能（AC/DC）。
  Disable PCIe ASPM and set wireless power saving to max performance on ALL power plans (AC & DC).

.DESCRIPTION
  解决"插拔电源后 Wi-Fi 丢包/高延迟"的核心脚本。
  厂商软件（如华硕 Armoury Crate）会在插拔电源时自动切换电源方案，
  因此必须修改【全部】方案，否则切换后修复失效。

  需要管理员权限。不会重启网卡，不影响当前网络连接。
#>
#Requires -RunAsAdministrator
$ErrorActionPreference = 'Stop'

# 无线适配器设置 → 节能模式（0 = 最高性能）
$SUB_WIRELESS = '19cbb8fa-5279-450e-9fac-8a3d5fedd0c1'
$SET_WIRELESS = '12bbebe6-58d6-4636-95bb-3217ef867c1a'
# PCI Express → 链接状态电源管理 / ASPM（0 = 关闭）
$SUB_PCIEXPRESS = '501a4d13-42af-4429-9fd1-a8218c268e20'
$SET_ASPM = 'ee12f906-d277-404b-b6da-e5fa1a576df5'

# 自动枚举系统中的全部电源方案 GUID（兼容中英文系统输出）
$schemes = powercfg /list |
  Select-String 'GUID:\s*([0-9a-fA-F-]{36})' |
  ForEach-Object { $_.Matches[0].Groups[1].Value } |
  Sort-Object -Unique

if (-not $schemes) {
  Write-Error '未找到任何电源方案 / No power schemes found.'
  exit 1
}

Write-Host "发现 $($schemes.Count) 个电源方案，逐一修复（无线节能=最高性能，PCIe ASPM=关闭，AC+DC）..." -ForegroundColor Cyan

foreach ($guid in $schemes) {
  powercfg /setacvalueindex $guid $SUB_WIRELESS $SET_WIRELESS 0 | Out-Null
  powercfg /setdcvalueindex $guid $SUB_WIRELESS $SET_WIRELESS 0 | Out-Null
  powercfg /setacvalueindex $guid $SUB_PCIEXPRESS $SET_ASPM 0 | Out-Null
  powercfg /setdcvalueindex $guid $SUB_PCIEXPRESS $SET_ASPM 0 | Out-Null
  Write-Host "  [OK] $guid" -ForegroundColor Green
}

# 重新应用当前方案，使修改立即生效
powercfg /setactive SCHEME_CURRENT | Out-Null

Write-Host "`n全部完成。当前活动方案的 ASPM 读回校验：" -ForegroundColor Cyan
powercfg /query SCHEME_CURRENT $SUB_PCIEXPRESS $SET_ASPM | Select-String 'GUID|索引|index'
Write-Host "`n请运行 Test-GatewayPing.ps1 并在测试期间插拔电源验证。" -ForegroundColor Yellow
