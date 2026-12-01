# Wi-Fi 莫名丢包 / ping 高 / 断流？可能是电源管理在作怪（MT7922 / RZ616 等网卡通用修复）

**Unexplained Wi-Fi packet loss, high ping or stuttering on your laptop? A power-management (PCIe ASPM) fix that works for MediaTek MT7922 / RZ616 and other adapters.**

---

## 先对一下症状

很多人的经历是这样的：**Wi-Fi 信号满格，却莫名其妙丢包、延迟忽高忽低、游戏跳 ping、视频卡顿**——而且：

- ping 网关（如 `192.168.1.1`）在 **几 ms 和 100–300ms 之间跳变**，间歇超时
- **刚连上 Wi-Fi 时正常，过一会儿才开始丢包**
- 2.4G 和 5G 频段都有问题
- **重启电脑、或者禁用再启用无线网卡，立刻就好了**——但过段时间又复发
- 更新驱动、换路由器信道、重置网络都没用

如果你中了多条，很可能就是本文问题。**你不需要已经发现任何规律**——很多人（包括本文案例的当事人）一开始都以为是路由器或信号问题。

> 自测方法：管理员不是必需的，先开个命令行 `ping -t 192.168.1.1`（换成你的网关地址）。丢包时观察延迟波形；**再试试把笔记本电源拔掉、插回**，如果 ping 恰好在这些时刻之后恶化，基本可以确诊。

**不适用**：有线也丢包、同一路由下其他设备也丢包（路由器/宽带问题）；只有离路由器远才丢（信号问题）。

## 根因（一句话版）

**网卡驱动/固件处理不好 PCIe 节能（ASPM）状态切换，进入省电后卡在"半睡眠"状态**——每个包都要等唤醒，于是高延迟 + 丢包，重启网卡才恢复。而 Windows 的电源管理会不断让它进入省电，**插拔电源、睡眠唤醒、厂商软件自动切换电源方案（如华硕奥创 Armoury Crate）都是常见触发时机**——这也解释了为什么故障看起来"毫无规律"。

MT7922 / RZ616（华硕 ROG、天选等机型标配）是重灾区，但其他网卡同样可能中招。

## 修复（Windows 10 / 11）

### 方式一：一键脚本

**管理员 PowerShell** 中执行（开始菜单右键 → 终端管理员）：

```powershell
powershell -ExecutionPolicy Bypass -File .\Fix-WiFiPacketLoss.ps1
```

脚本做三件事：① 全部电源方案关闭 PCIe ASPM、无线节能设为最高性能（AC/DC 都改）；② 禁止 Windows 关闭网卡供电（MTK 网卡顺便关掉"省电"）；③ 重启一次网卡生效（断网约 5 秒，**不需要重启电脑**）。

### 方式二：手动操作（不想跑脚本的话）

1. **设备管理器** → 网络适配器 → 无线网卡 → 属性：
   - 「电源管理」页：取消勾选"允许计算机关闭此设备以节约电源"
   - 「高级」页：若有"省电 / Power Saving"选项，设为禁用
2. **控制面板 → 电源选项 → 当前方案 → 更改计划设置 → 更改高级电源设置**：
   - 无线适配器设置 → 节能模式 → 最高性能
   - PCI Express → 链接状态电源管理 → 关闭
   - **注意**：华硕等厂商机器有多个电源方案且会随插拔电源自动切换，**每个方案都要改**（这正是脚本存在的意义）
3. 禁用再启用无线网卡。

### 验证

`ping -t 你的网关`，观察几分钟，期间可以试试插拔电源。修复成功：**全程无超时，延迟稳定在个位数 ms**。

## 实测数据（华硕 ROG + MT7922 + Windows 11）

| 场景 | 修复前 | 修复后 |
|---|---|---|
| ping 网关 | 平均 87ms、最高 270ms、丢包 6%–20% | 平均 3ms、0 丢包 |
| 重启网卡 | 暂时恢复，之后复发 | 不再需要 |

## 我不是 MT7922 能用吗？

可以。ASPM 和电源方案是 Windows 平台层机制，**与网卡品牌无关**。Intel AX210 / AX200 / BE200、Realtek RTL8852、高通 NCM865、MT7921 / RZ608 等，只要症状吻合就适用。Linux 用户对应思路：内核参数 `pcie_aspm=off`。

## 复发 / 还原

- **复发**：厂商控制中心（如奥创）大版本更新或重置性能模式可能重建电源方案，再跑一遍脚本即可。
- **还原**：电源选项里把上述两项改回默认值；设备管理器重新勾选节电选项即可。

## 参考资料

- [MT7922/RZ616 网卡 ping 不稳定可能的解决方法（哔哩哔哩）](https://www.bilibili.com/opus/987064337439916056)
- [MediaTek MT7922 (RZ616) 驱动异常讨论（Microsoft Q&A，大量华硕用户）](https://learn.microsoft.com/en-us/answers/questions/4309826/mediatek-wi-fi-6e-mt7922-(rz616))
- Linux mt7922 社区惯用 `pcie_aspm=off`，与本文思路一致

---

## English Summary

**Symptoms**: Wi-Fi **packet loss**, **high ping / latency spikes**, **stuttering**, **intermittent disconnects** on a laptop despite full signal. Often fine right after connecting, degrading later; temporarily fixed by **restarting the wireless adapter** or rebooting. Frequently triggered (though you may never notice the pattern) by **plugging / unplugging the charger**, **sleep / resume**, or OEM power-plan switching (e.g. **ASUS Armoury Crate**). Common on **MediaTek MT7922 / AMD RZ616** (ASUS ROG / TUF), but applies to other adapters too.

**Cause**: the Wi-Fi driver/firmware mishandles **PCIe ASPM** low-power transitions and gets stuck half-asleep, causing latency and loss until the adapter resets.

**Fix** (Administrator PowerShell): `powershell -ExecutionPolicy Bypass -File .\Fix-WiFiPacketLoss.ps1` — disables PCIe ASPM and wireless power saving on **all** power plans (AC & DC), stops Windows from powering down the NIC, restarts the adapter once. No reboot needed.

**Keywords**: MT7922 packet loss, RZ616 high ping, MT7922 断流, 无线网卡丢包, WiFi 跳 ping, 笔记本 WiFi 卡顿, WiFi packet loss on battery, WiFi latency when unplugging charger, PCIe ASPM WiFi fix, wireless adapter power saving packet loss, ASUS ROG WiFi stuttering, 华硕 天选 ROG 丢包.
