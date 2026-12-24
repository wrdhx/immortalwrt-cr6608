# 小米 CR6608 · ImmortalWrt 24.10 定制固件云编译工程

基于 ImmortalWrt 官方源码 + GitHub Actions 云端编译，为小米 CR6608（CR660X 系列通用）定制。

## 已集成内容

| 需求 | 实现 | 包名 / 说明 |
|---|---|---|
| Argon 主题 | 官方源自带，默认启用，中文界面 | `luci-theme-argon`、`luci-app-argon-config` |
| WiFi 调优 | 首次启动注入 mt76 射频参数 | `files/etc/uci-defaults/99-cr6608-tuning` |
| 远程开关电脑 | 开机 WOL + 关机 Agent + LuCI 一键按钮 | `luci-app-wol`、`etherwake`、`/usr/bin/remote-pc`、`pc-agent/` |
| 适配小火箭协议 | PassWall，覆盖 SS / VMess / VLESS / Trojan / Hysteria | `luci-app-passwall` + Xray / shadowsocks-rust / Hysteria |
| 内网穿透 | 樱花frp 定制版客户端 + LuCI 配置页 | `files/sbin/natfrpc`（构建时自动下载 mipsle 版）、`/etc/init.d/natfrpc`、`服务 → SakuraFrp` |
| 通用增强 | 去广告、掉线自启、在线升级、流量统计、文件管理、智能队列、防暴破 | `luci-app-adblock-fast`、`watchcat`、`attendedsysupgrade`、`nlbwmon`、`filemanager`、`sqm`、`banip`（详见第三节 6） |
| 附加 | UPnP、网页终端 | `luci-app-upnp`、`luci-app-ttyd` |

> 设备：MT7621AT + 256MB DDR3 + 128MB NAND + WiFi6（MT7905DAN/MT7975DN，开源 mt76 驱动）。
> CR6606 / CR6608 / CR6609 硬件一致，但本配置针对 `xiaomi_mi-router-cr6608`。

## 一、开始云编译

1. 在 GitHub 新建一个**空仓库**（不要勾选 README / .gitignore）。
2. 把本目录所有文件（含隐藏目录 `.github` 和隐藏文件 `.config`）推送到仓库：

   ```bash
   cd immortalwrt-cr6608
   git init
   git add -A
   git commit -m "CR6608 ImmortalWrt build"
   git branch -M main
   git remote add origin https://github.com/<你的用户名>/<仓库名>.git
   git push -u origin main
   ```

   > 注意：`.config` 与 `.github` 是隐藏文件，务必确认已 `git add`（可用 `git status` 检查）。

3. 打开仓库 **Actions** → 左侧 **Build ImmortalWrt for Xiaomi CR6608** → **Run workflow**。
4. **首次建议先勾选 `test_only` 跑一次**（约 2 分钟），仅校验配置符号是否全部命中，避免浪费编译时间；全部 `[OK]` 后再取消勾选正式编译。
5. 正式编译约 1–3 小时。完成后固件在 **Artifacts** 以及 **Releases** 中下载。

### 产物说明

编译结果在 `bin/targets/ramips/mt7621/`，本工程会收集 `*cr6608*` 与 `sha256sums`：

- `...xiaomi_mi-router-cr6608-squashfs-factory.bin` —— **首次从原厂刷入**用（配合 pb-boot）
- `...xiaomi_mi-router-cr6608-squashfs-sysupgrade.bin` —— **已在 ImmortalWrt / OpenWrt 下升级**用

## 二、CR6608 刷机步骤

CR6608 首次刷第三方固件需要先解锁 SSH 并刷入 pb-boot：

1. **解锁 SSH**：登录小米路由器后台，从地址栏 `stok=` 后取得 STOK，利用 `xqsystem` 漏洞开启 SSH（具体脚本见恩山 / openwrt.ai 的 CR660X 教程）；默认 LAN 地址 CR6608 为 `192.168.10.1`。
2. **刷 pb-boot**：SSH 登录后执行 `mtd write /tmp/pb-boot.img Bootloader && reboot`。
3. **进 pb-boot**：断电 → 按住 reset 通电 → 橙灯闪 3 下松开 → 浏览器打开 `192.168.1.1`。
4. **刷 factory 底包**：在 pb-boot 中选择 `*-squashfs-factory.bin` 恢复固件。
5. **进系统**：本固件首次启动后管理地址为 **`http://192.168.6.1`**（已避开 pb-boot 的 `192.168.1.1`，防止浏览器缓存冲突），默认无密码，登录后请立即设置 root 密码与 WiFi 密码。
6. **后续升级**：在系统「备份与升级」中用 `*-sysupgrade.bin`，**取消勾选「保留配置」**。

> 若刷机后 PPPoE 拨号失败，可在「系统 → 启动项 → 本地启动脚本」加入开机重启 wan 的兜底命令。

## 三、各插件使用说明

### 1. Argon 主题
默认已启用。可在「系统 → 系统 → 语言和界面」切换深色/浅色、背景图等。

### 2. WiFi 调优（首次启动生效一次）
脚本 `files/etc/uci-defaults/99-cr6608-tuning` 会在首次启动时写入：

| 参数 | 2.4G | 5G |
|---|---|---|
| 地区码 | US | US |
| 信道 | 6 | 149（非 DFS） |
| 频宽 | HE20 | HE80（WiFi6） |
| 发射功率 | 20 dBm | 23 dBm |
| cell_density | 0 | 0 |
| he_bss_color | — | 42 |

- `country=US` 可解锁更高功率与信道，**请按所在地区法规自行改回 `CN`**（改后需重新编译，或进系统后手动改）。
- 想调整参数：修改脚本后重新编译，或直接进系统改 `/etc/config/wireless`。
- 提示：MT7621 不要安装 `turboacc` 硬件加速，社区反馈高负载下易死机重启。

### 3. 远程控制开关电脑（一键方案）

固件已内置 `/usr/bin/remote-pc` 和 LuCI 页面「**服务 → 远程开关电脑**」，提供**唤醒开机 / 远程关机 / 在线检测**三个按钮，也可 SSH 执行 `remote-pc on|off|status`。

**① 开机（WOL）**
- 电脑主板 BIOS 开启 Wake-on-LAN，网卡驱动开启「允许此设备唤醒计算机」和「允许 Magic Packet 唤醒」；
- 记下电脑**有线网卡 MAC 地址**，填入 `/etc/config/remotepc` 的 `mac`；
- 点「唤醒开机」即由路由器在 LAN 内发魔术包。

**② 关机（电脑端 Agent）**
- 在**要关机的电脑**上运行一键安装脚本（目录 `pc-agent/`）：
  - **Windows**：右键「使用 PowerShell 运行」`install-windows.ps1 -Action Install`（无需管理员权限）。自动生成一个访问密钥并注册开机自启的计划任务，屏幕会打印**密钥、端口、MAC**，记下它们。
  - **Linux**：`sudo ./install-linux.sh install`，同样输出密钥与端口。
- 把电脑的**局域网 IP** 填到 `agent_host`、端口填 `agent_port`（默认 `18080`）、密钥填 `token`：
  ```sh
  uci set remotepc.pc.name='我的电脑'
  uci set remotepc.pc.mac='AA:BB:CC:DD:EE:FF'
  uci set remotepc.pc.agent_host='192.168.6.100'
  uci set remotepc.pc.agent_port='18080'
  uci set remotepc.pc.token='安装脚本输出的密钥'
  uci commit remotepc
  ```
- 点「远程关机」，路由器向电脑 Agent 发送带密钥的关机请求，Agent 校验通过后执行关机（Windows `shutdown /s /t 5`，Linux `shutdown -h +1`）。密钥错误会被拒绝（403）。

**③ 从公网远程触发（配合樱花frp）**
两种任选其一：
- **方式 A（推荐）**：在樱花frp 面板建一条隧道，把路由器的 LuCI（`127.0.0.1:80`）映射出去，外网打开「服务 → 远程开关电脑」即可一键开关机（务必先设强 root 密码）。
- **方式 B**：单独给电脑 Agent 的 `18080` 端口建隧道，外网直接访问 `http://<樱花域名>/shutdown?token=<密钥>` 关机；开机仍需从 LAN 内经路由器触发（WOL 依赖广播）。

> 安全提示：Agent 仅监听关机接口且强制校验密钥；不要把密钥写进公开仓库或网页。

### 4. 适配小火箭（Shadowrocket）协议 — PassWall
「服务 → PassWall」中按节点类型填入服务器信息即可。已内置核心覆盖小火箭常用协议：

- **Shadowsocks** → shadowsocks-rust-sslocal
- **VMess / VLESS / Trojan** → Xray-core
- **Hysteria / Hysteria2** → Hysteria
- 配套：Simple-Obfs 插件、geoip/geosite 数据

> 若只想用单一客户端，也可改用 `luci-app-openclash`（需自行下载内核），本工程默认选更轻量的 PassWall，更适合 128MB NAND。

### 5. 内网穿透 — 樱花frp (Sakura Frp)

> **为什么不用通用 frpc**：樱花frp 使用定制版客户端（DKC 加密、`-f 访问密钥:隧道ID` 从服务器自动拉取配置），开源版 frpc 无法连接其节点。本工程在云编译时会自动下载 **SakuraFrp 官方 `frpc_linux_mipsle`**（适配 CR6608 的 MIPSel 架构）并打包为 `/sbin/natfrpc`，附带开机自启脚本和图形配置页。

**配置步骤**：

1. 登录 [樱花frp 管理面板](https://www.natfrp.com/tunnel/)：
   - 「用户信息」→ 查看并复制**访问密钥（Token）**（注意与登录密码不同）；
   - 「隧道列表」→ 创建隧道，本地 IP 填内网电脑地址（如 `192.168.6.100`）、本地端口填 `22`（SSH）或 `3389`（远程桌面）；记下**隧道 ID**，也可勾选隧道后「批量操作 → 配置文件」直接复制启动参数。
2. 路由器进入「**服务 → SakuraFrp 内网穿透**」：
   - 勾选**启用**；
   - 填**访问密钥 (Token)**；
   - 填**隧道 ID**（多个用英文逗号分隔，如 `114514,114516`）；
   - 保存后会自动启用开机自启并重启服务。
3. 验证：「状态 → 系统日志」查看 natfrpc 连接日志，出现隧道连接成功即可用樱花分配的公网地址访问内网电脑，配合上文实现远程关机。

**SSH 配置方式**（可选，等同图形页）：编辑 `/etc/config/sakurafrp` 的 `token`、`tunnels`，把 `enabled` 改为 `1`，然后：

```sh
/etc/init.d/natfrpc enable
/etc/init.d/natfrpc restart
```

> 客户端版本由构建工作流自动取 CDN 最新 `0.51.0-sakura-*` 版；如遇协议更新，重新编译即可升级，或手动替换 `/sbin/natfrpc`。

### 6. 通用增强插件

均为 ImmortalWrt 官方源包，装好即用，下面只列 CR6608 上的关键配置点：

| 插件 | 菜单位置 | 用法与注意 |
|---|---|---|
| **去广告** `adblock-fast` | 服务 → AdBlock Fast | 勾选启用、选一套轻量规则集（如 `adblock` / `easyprivacy`）即可；规则集别贪多，256MB 内存下过多会拖慢 DNS |
| **掉线自动重启** `watchcat` | 系统 → Watchcat | 建议加两条：①「Ping 检测」目标填网关或 `223.5.5.5`，失败 N 次重启网络；②「定时重启」如每周一次，长期挂机更稳 |
| **流量统计** `nlbwmon` | 状态 → 流量 | 首次启用后按日/月统计各设备流量；数据默认存 overlay，可在设置里把目录改到 `/tmp` 或缩短保留月数，省 NAND |
| **网页文件管理** `filemanager` | 服务 → 文件管理 | 可在线上传/编辑 `/etc/config` 等文件；**务必先设强 root 密码**，且不要经公网暴露（配合樱花frp 时尤其注意） |
| **智能队列** `SQM` | 网络 → SQM QoS | 填 WAN 口、上下行带宽设为实测值 **80% 左右**；队列选 `fq_codel`，**不要选 CAKE**（MT7621 单线程跑不动百兆以上）。⚠️ 启用 SQM 需在「防火墙 → 软件流量卸载」**关闭 Hardware/Software Flow Offloading**，否则不生效 |
| **防暴破 / 封禁** `banIP` | 网络 → banIP | 只勾选需要的白/黑名单（如 `ssh`、`dropbear` 防暴破），别一次全开；全量列表会占用较多内存与 NAND，且需 `ca-certificates`（已内置） |

> **在线固件升级（Attended SysUpgrade）特别提醒**：「系统 → Attended SysUpgrade」连接的是 ImmortalWrt 官方构建服务器，它会按**官方默认包列表**重编固件，**不会带上本工程 `files/` 注入的定制文件**（樱花frp 客户端、远程开关机脚本、LuCI 自定义页、WiFi 调优脚本等）。因此：**本套定制固件后续的升级，请优先重新用 GitHub Actions 编译并刷入 `sysupgrade.bin`**（或先备份 `/etc/config` 与 `files/` 注入内容），不要直接用 Attended SysUpgrade 覆盖，以免丢失定制功能。该插件仅建议用于查看可用版本。

## 四、常见问题

- **编译报某包不存在**：先跑 `test_only=true` 看哪个 `[MISS]`；通常是源码分支与包名不匹配，可切换到 `openwrt-24.10` 或在 `.config` 中注释该包。
- **NAND 空间紧张**：128MB NAND 装全套插件较满，可按需注释 `.config` 第 6/7 节中暂不用的插件（如 `banip`、`adblock-fast`、`attendedsysupgrade`、UPnP / ttyd），或 PassWall 的 `INCLUDE_V2ray_Geodata`、Hysteria；也可把 `nlbwmon` 统计目录改到内存 `/tmp`。
- **管理地址**：首次启动后为 `192.168.6.1`，不是默认的 `192.168.1.1`。
