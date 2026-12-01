# 笔记本插拔电源后 Wi-Fi 丢包 / 高延迟修复（MT7922 / RZ616 及同类网卡）

**Laptop Wi-Fi packet loss & latency spikes after plugging / unplugging the charger — root cause and one-click fix (MediaTek MT7922 / RZ616, ASUS ROG and others)**

---

## 你是不是这个问题？（症状自查）

符合得越多，越可能是本文问题：

- [ ] **插着电源一切正常，拔掉充电器（用电池）后 Wi-Fi 开始丢包、延迟飙升**；或者插拔电源的瞬间开始出问题
- [ ] ping 网关（如 `192.168.1.1`）延迟在 **2–5ms 和 100–300ms 之间跳变**，间歇超时，丢包率 5%–30%
- [ ] **信号满格也丢包**，2.4G 和 5G 频段都一样
- [ ] 刚连上 Wi-Fi 时正常，**过一会儿才开始丢包**
- [ ] **禁用再启用无线网卡（或重启电脑）立刻恢复**，但下次插拔电源又复发
- [ ] 设备管理器里网卡是 MediaTek **MT7922 / RZ616**（华硕 ROG、天选等机型常见），或其他网卡但症状完全一致

**不是本文问题的情况**：有线也丢包、同一路由下手机等其他设备也丢包（那是路由器/线路问题）；只在远离路由器时丢包（信号问题）。

> 判断基准：**ping 网关**（内网），不要 ping 百度/谷歌——排除外网质量干扰。

## 根因（两层叠加）

1. **网卡驱动/固件缺陷**：MT7922 等网卡不能正确处理 **PCIe ASPM（链接状态电源管理）** 的节能状态切换。链路进入 L1 等低功耗状态后，网卡卡在"半睡眠"状态——每个包都要等唤醒，表现为高延迟 + 丢包，直到网卡重启。
2. **厂商电源方案自动切换（导火索）**：华硕 Armoury Crate（奥创）等厂商软件会在**插拔电源时自动切换 Windows 电源方案**（例如插电用 `PD Performance`，拔电自动切到 `Performance`）。这些方案默认把 **PCIe ASPM 设为"最大电源节省量"**，于是每次插拔电源都在反复触发网卡的缺陷。

这解释了所有"玄学"现象：为什么插拔电源必现、为什么重启网卡就好、为什么换频段没用（问题在 PCIe 链路层，不在射频层）。

## 一键修复（Windows 10 / 11，需管理员权限）

**以管理员身份打开 PowerShell**（开始菜单右键 → 终端管理员 / Windows PowerShell 管理员），进入本目录后：

```powershell
# ① 关闭全部电源方案的 PCIe ASPM + 无线适配器节能（AC/DC 都改，防止厂商切方案后失效）
powershell -ExecutionPolicy Bypass -File .\scripts\Fix-WiFiPowerSchemes.ps1

# ② 禁止 Windows 关闭网卡供电（PnPCapabilities=24）；若网卡有"省电"属性则一并禁用
#    注意：此脚本会重启一次无线网卡，网络断开约 5 秒
powershell -ExecutionPolicy Bypass -File .\scripts\Disable-WiFiAdapterPowerSaving.ps1
```

修复后**不需要重启电脑**。

### 验证

```powershell
# 持续 ping 网关并带时间戳记录（默认 120 秒，自动探测无线网卡的默认网关）
powershell -ExecutionPolicy Bypass -File .\scripts\Test-GatewayPing.ps1

# 可选：手动指定网关 / 自定义时长（秒）
powershell -ExecutionPolicy Bypass -File .\scripts\Test-GatewayPing.ps1 -Gateway 192.168.1.1 -Count 180
```

测试期间拔掉电源、再插回。修复成功的标准：**全程 0 超时，延迟稳定在个位数 ms，插拔瞬间也无 100ms+ 尖峰**。

## 修复内容明细（脚本到底改了什么）

| 层级 | 设置 | 修改为 |
|---|---|---|
| 全部电源方案 × AC/DC | 无线适配器节能模式 | 最高性能（索引 0） |
| 全部电源方案 × AC/DC | PCI Express 链接状态电源管理（ASPM） | 关闭（索引 0） |
| 无线网卡驱动 | `PnPCapabilities` | `24`（禁止"允许计算机关闭此设备以节约电源"） |
| 无线网卡驱动（如存在该属性） | `LowPowerEnable`（MTK"省电"） | `0`（禁用） |

脚本只修改上述电源相关项，不碰 IP、DNS、代理等任何网络配置。

### 补充建议（可选）

- **关闭 Windows 快速启动**：控制面板 → 电源选项 → 选择电源按钮的功能 → 更改当前不可用的设置 → 取消勾选"启用快速启动"。避免关机后网卡固件异常状态残留到下次开机。
- 保持网卡驱动为官方最新版。

## 我不是 MT7922，是别的网卡，能用吗？

**可以。** PCIe ASPM 与电源方案是 Windows / 平台层机制，与网卡品牌无关：

- **Intel AX210 / AX200 / BE200、Realtek RTL8852 系列、高通 NCM865、MT7921 / RZ608** 等：只要症状符合自查清单，直接运行脚本即可。`Fix-WiFiPowerSchemes.ps1` 完全通用；`Disable-WiFiAdapterPowerSaving.ps1` 自动识别无线网卡，`LowPowerEnable` 仅在驱动支持时写入（MTK 专属），其他网卡只改通用的 `PnPCapabilities`。
- 也可手动操作设备管理器 → 无线网卡 → 属性：
  - "电源管理"页：取消勾选"允许计算机关闭此设备以节约电源"
  - "高级"页：若有"省电 / Power Saving / MIMO Power Save"等选项，设为禁用
- Linux 用户：对应思路是内核参数 `pcie_aspm=off`，并检查网卡驱动的 power save 选项。

## 复发怎么办？

华硕 Armoury Crate **大版本更新、切换/重置性能模式时可能重建电源方案**，导致修复被覆盖。症状复发时**重新运行一遍脚本 ① 即可**。

## 如何还原默认设置

电源选项 → 当前方案 → 更改计划设置 → 更改高级电源设置，手动改回：

- 无线适配器设置 → 节能模式 → 按需（默认通常为"中等节能"，索引 2）
- PCI Express → 链接状态电源管理 → 默认通常为"最大电源节省量"（索引 2）

或用命令（以 ASPM 为例，对指定方案恢复默认索引 2）：

```powershell
powercfg /setdcvalueindex SCHEME_CURRENT 501a4d13-42af-4429-9fd1-a8218c268e20 ee12f906-d277-404b-b6da-e5fa1a576df5 2
powercfg /setactive SCHEME_CURRENT
```

`PnPCapabilities` 还原：设备管理器 → 网卡属性 → 电源管理 → 重新勾选"允许计算机关闭此设备以节约电源"。

## 实测数据（MT7922 + 华硕 ROG + Windows 11）

| 场景 | 修复前 | 修复后 |
|---|---|---|
| 插电 ping 网关 | 平均 87ms，最高 270ms，丢包 6%–20% | 2–4ms，0 丢包 |
| 拔电（电池）ping 网关 | 持续丢包 + 100–250ms 尖峰 | 平均 3ms，0 丢包 |
| 插拔电源两个方向 | 必现异常，需重启网卡恢复 | 全程 120 包 0 丢失，平均 3ms |

## 参考资料

- [MT7922/RZ616 网卡 ping 不稳定可能的解决方法（哔哩哔哩）](https://www.bilibili.com/opus/987064337439916056) —— 关闭网卡"省电"（LowPowerEnable）
- [MediaTek Wi-Fi 6E MT7922 (RZ616) 驱动异常讨论（Microsoft Q&A）](https://learn.microsoft.com/en-us/answers/questions/4309826/mediatek-wi-fi-6e-mt7922-(rz616)) —— 大量华硕机型用户确认重启网卡/断电可临时恢复
- Linux mt7922 社区惯用解法：`pcie_aspm=off`（禁用 PCIe 主动状态电源管理），与本文思路一致

---

## English Summary (for search indexing)

**Symptoms**: Laptop Wi-Fi **packet loss**, **high ping / latency spikes** (2ms ↔ 200ms), **intermittent disconnects / stuttering** — triggered by **unplugging the charger**, **switching between AC and battery**, or **after sleep**. Signal strength is fine; both 2.4GHz and 5GHz affected; **restarting the wireless adapter temporarily fixes it**. Commonly reported on **MediaTek MT7922 / AMD RZ616** (ASUS ROG / TUF, Armoury Crate), but the fix applies to other adapters (Intel AX210 / BE200, Realtek, Qualcomm NCM865) with identical symptoms.

**Root cause**: buggy handling of **PCIe ASPM (Active State Power Management)** transitions by the Wi-Fi driver/firmware, repeatedly triggered because OEM software (e.g. ASUS Armoury Crate) **automatically switches Windows power plans on AC/battery change**, and those plans default PCIe link state power management to "Maximum power savings".

**Fix** (run PowerShell as Administrator):

```powershell
# Disable PCIe ASPM + set wireless power saving to max performance on ALL power plans (AC & DC)
powershell -ExecutionPolicy Bypass -File .\scripts\Fix-WiFiPowerSchemes.ps1

# Stop Windows from powering down the NIC (PnPCapabilities=24); restarts the adapter once
powershell -ExecutionPolicy Bypass -File .\scripts\Disable-WiFiAdapterPowerSaving.ps1

# Verify: timestamped ping to your gateway while plugging / unplugging the charger
powershell -ExecutionPolicy Bypass -File .\scripts\Test-GatewayPing.ps1
```

**Keywords**: MT7922 packet loss, RZ616 high ping, WiFi packet loss on battery, WiFi latency when unplugging charger, ASUS ROG WiFi stuttering, PCIe ASPM WiFi fix, wireless adapter power saving packet loss, MT7922 断流, 拔电源丢包, 插拔电源 WiFi 卡顿, 电池模式丢包, 华硕 奥创 电源方案 丢包.
