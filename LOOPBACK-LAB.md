# CarWithin 回环实验版测试说明

版本：1.2.0-lab1（build 29），显示名 CarWithin Lab。未签名 IPA，用 SideStore 签名安装，占一个自签名额。
身份：需要 MFi 身份。已有 CarWithin 官方版且同 Bundle ID/同签名覆盖安装可保留；否则把 certificate.p7b、leaf.cer、private.x963 放进 App 的 Documents/IdentityImport 后重启 App。OpenXPlay 的 identity.pk8 + certificate.p7b 需先用 Tools/convert_diplay_identity.swift 转换（Mac 上跑），不要把身份文件发到聊天或公开仓库。

## 模式（设置 → Wi-Fi 与网络 → 回环实验模式，改完返回保存）
- 0 正常（连 Wi-Fi 基线，先验证身份和出图）
- 1 = 127.0.0.1，省略 Wi-Fi 组
- 2 = 127.0.0.1，带 Wi-Fi 组（用页面上的名称/密码/信道）
- 3 = en0 fe80，省略
- 4 = en0 fe80%en0，省略
- 5 = en0 fe80，带 Wi-Fi 组
- 6 = utun（VPN）地址，省略
- 7 = utun，带 Wi-Fi 组
- 8 = 个人热点 bridge 地址，省略
- 9 = 个人热点 bridge，带 Wi-Fi 组（名称填自己热点名）

## 每轮记录
输出选“本机显示”。每个模式启动后等 45 秒，记录日志最后几行，重点看：
1. 回环实验 mode=… 申报地址=…
2. iAP2 链路/认证/识别是否完成
3. 已请求启动 CarPlay 后，是否出现“收到控制连接 peer=…”
4. 是否出图

判读：出现“收到控制连接”= 控制面过了；iAP2 识别完成但一直没有控制连接 = iOS 拒绝该申报地址。
顺序建议：0（基线）→ 3 → 1 → 6（开 WireGuard 回环）→ 8/9（开个人热点）→ 其余。
测 1/3 时 Wi-Fi 开着但断开所有网络；测 6 时开 VPN 且 Wi-Fi 断开。
