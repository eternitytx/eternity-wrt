# OpenWrt by Eternity

[![Build](https://github.com/eternitytx/eternity-wrt/actions/workflows/build.yml/badge.svg)](https://github.com/eternitytx/eternity-wrt/actions/workflows/build.yml)

OpenWrt x86/64 完整版与单臂旁路由版 · **Snapshot Linux 6.18.68 / APK / SquashFS**。使用官方 ImageBuilder 和预编译包，未自行编译内核。独立项目，与 OpenWrt 和各插件作者无隶属关系。

## 选择镜像

两套镜像共用内核、插件和界面。通过文件名中的 `full` 或 `sidecar` 区分，启动后可执行 `cat /etc/eternity-edition` 查看。

| 版本 | 使用场景 | 地址与拨号 |
| --- | --- | --- |
| Full 完整版 | 多网口主路由、虚拟路由器 | 保留 WAN、DHCP、IPv6 和 PPPoE 组件。首次启动不在 LAN 发地址，需要时手动开启 |
| Sidecar 旁路由版 | 已有主路由，单张虚拟或实体网卡接入现有 LAN | 静态 LAN，默认没有 WAN、拨号、DHCPv6 客户端或地址通告服务。保留 DNS 管理和 PassWall 使用的 dnsmasq-full，关闭地址分配，首次启动移除 LuCI 的 DHCP 菜单、租约卡片、接口服务端设置及 DHCP 客户端入口 |

Sidecar 的 DNS 页面仍使用 `/etc/config/dhcp`。BusyBox、dnsmasq-full 和 AdGuard Home 仍含各自的 DHCP 代码。首次启动时会移除独立 DHCP 客户端脚本，已有 DHCP 上联时跳过这一步。单独升级 LuCI 或 netifd 可能恢复入口，可在确认静态地址后重新执行 `ucode /usr/libexec/eternity-sidecar-dns.uc` 并刷新 LuCI 菜单缓存。

Sidecar 保留完整 PassWall（含服务端）、Guardian、Tailscale、AdGuard Home 和原生 IPv6。镜像不含 LuCI 的 IPv6 隧道协议包、Amazon ENA、AMD XGBE、Broadcom BNX2/TG3 和 NVIDIA forcedeth 驱动。需要这些网卡时请选 Full。首次启动会清理原厂防火墙的 WAN 区域及关联规则，保留已修改的防火墙配置中的 WAN 规则。未配置无线、LED、GPIO 或 DSL 时，会移除相关 LuCI 页面及 LED、GPIO 启动脚本。

Sidecar 预装并默认启用 QEMU Guest Agent（`qemu-ga`）。Unraid / libvirt 需要 VirtIO 串口控制器和名为 `org.qemu.guest_agent.0` 的通道，见 [虚拟机模板](scripts/lab.xml)。在宿主机上用 `virsh domifaddr <虚拟机名称> --source agent` 验证。没有 VirtIO 端口的实体机启动时会跳过该服务。

Sidecar 的防火墙页面保留常规设置、通信规则和 IP 集合，隐藏端口转发与 NAT 规则编辑入口。已有转发和地址伪装规则继续生效。单独升级 luci-app-firewall 可能恢复这两个入口。

Sidecar 使用第一张网卡 `eth0`。在隔离网络设置与现有 LAN 同网段的空闲静态地址，将网关及上游 DNS 指向主路由。启用 IPv4 转发和 LAN 地址伪装，关闭 ICMP 重定向。只需给目标终端指定旁路由作为网关和 DNS。不要在同一局域网开启第二个 DHCP 服务，AdGuard Home 的 DHCP 也应保持关闭。升级保留旧配置时必须检查已有地址池、接口绑定和 DHCP 服务设置。

两个版本都支持 VirtIO，保留 Realtek r8169、对应固件与 Intel e1000/e1000e/igb/ixgbe。RTL8125 使用 Linux 内核自带的 r8169 驱动。PCI 直通和裸机安装前核对具体设备 ID、网口顺序、启动模式和控制台。更换网卡前留好回退通道。

## 试用

1. 进入 [Actions](https://github.com/eternitytx/eternity-wrt/actions/workflows/build.yml)，从成功构建下载 `eternity-x86-64`。解压后进入所选版本目录运行 `sha256sum -c SHA256SUMS`，检查 manifest 中的实际版本。
2. 新建 **独立** x86_64 虚拟机。传统 BIOS 选 `squashfs-combined.img.gz`，UEFI 选 `squashfs-combined-efi.img.gz`。解压为 raw 磁盘。勿覆盖已有系统盘。
3. 先在隔离环境中用串口设置 root 密码。默认 LAN 地址为 `192.168.77.1/24`，关闭 LAN DHCP、RA 和 DHCPv6。可在独立虚拟交换机接一台静态地址的测试机。确认无冲突后再调整网络。**不要把默认无密码的系统直接接入生产网络。**
4. [实验机模板](scripts/lab.xml) 使用 BIOS、VirtIO、串口、2 vCPU、1536 MiB 内存，无网卡。请根据宿主环境修改磁盘路径。

## 内置功能

| 组件 | 用途 |
| --- | --- |
| LuCI Bootstrap + ETERNITY | 自定义标志、主机名、虚拟机标识，保留底层硬件信息 |
| PassWall、Xray、sing-box | 自行添加节点，按需启用 |
| [PassWall Guardian](https://github.com/eternitytx/luci-app-passwall-guardian) | 监测主线路，按地区或评分验证候选，默认关闭 |
| AdGuard Home、Tailscale | 各自带 LuCI 管理页，需自行配置 |
| nlbwmon、tcpdump-mini、mtr、ethtool | 流量统计和网络诊断 |

不含账号、订阅、业务规则、密钥或现网备份。Guardian 需要 PassWall 统一主节点模式。请先仅监测，避免多个程序同时控制线路。

## 构建与更新

在 Ubuntu 24.04 x86_64 上执行 `bash build.sh`，结果在 `out/full/` 和 `out/sidecar/`。也可执行 `EDITION=sidecar bash build.sh` 或 `EDITION=full bash build.sh` 单独构建。每周及手动触发 GitHub Actions，检查上游版本并重新组装镜像。构建需要 Git 和 Docker。ImageBuilder、PassWall 和 Argon 发布包通过固定 SHA256 校验。Full 使用 Guardian 0.4.1（9187cf4），Sidecar 使用 Guardian 0.4.2-r2（ef15a80），测试后打包。其余软件包随签名仓库更新，构建结果可能变化。固件不自动刷写，历史构建保留 30 天。磁盘镜像可用于新建虚拟机或对应启动模式的 x86 升级测试，跨版本迁移建议新建虚拟机，保留旧磁盘回退。

- [OpenWrt 官方下载](https://downloads.openwrt.org/releases/25.12.7/targets/x86/64/)
- [PassWall Releases](https://github.com/Openwrt-Passwall/openwrt-passwall/releases)
- [PassWall 软件源及公钥](https://github.com/moetayuko/openwrt-passwall-build)

## 管理界面

基于 LuCI Bootstrap 扩展。侧栏搜索使用当前账号可见的菜单，概览跟随 LuCI 的系统、内存和存储状态刷新。手机上点左上角按钮打开导航。点击「完整系统状态」可展开原始状态表。需要 Bootstrap 和 JavaScript。若没有相应的数据或菜单，保留 LuCI 自带视图。

在工程根目录执行 `sh scripts/test-ui.sh` 验证主题脚本与首次启动适配。更新 LuCI 或 Guardian 包可能覆盖已有模板，必要时重新运行仓库内的 `files/etc/uci-defaults/99-zz-eternity-brand`，然后强制刷新浏览器。仓库不附带任何真实设备的管理数据。

### 监测面板

可在 LuCI 中切换定制 Bootstrap 与 Argon 3.2.2。首页和对应插件页显示实时网卡流量、Guardian 节点最近 30 个评分样本和 AdGuard Home 统计。评分历史保存在内存，重启后重新积累。请在同一浏览器使用相同主机地址登录本机 AdGuard Home，再刷新面板。统计接口只返回汇总值，无需另存密码。升级主题后可重新执行 `files/etc/uci-defaults/99-zz-eternity-metrics` 恢复面板入口。

## 内核分支

推送和手动构建默认选择 x86/64 Snapshot，目标为 Linux 6.18.68。官方快照会滚动替换，若校验不通过，须先核实新 ImageBuilder 和对应的内核版本再更新锁定值。每周定时构建保留 25.12.7 稳定版。可用 `CHANNEL=stable bash build.sh` 单独构建稳定版。两条分支的内核模块不能混用。

## Sidecar 网络中心

在「服务 → 网络中心」查看。仅旁路由版内置，使用 LuCI 登录和权限检查。后台进程由 procd 管理，可通过 `/etc/init.d/eternity-center stop` 停止采样。

- **网络质量**每 5 分钟检查网关、DNS、百度、example.com 和经 PassWall SOCKS5h 的 ChatGPT、Claude、Gemini、GitHub。只检查 HTTPS 响应，不验证账号或模型可用性。默认网络路径可能受透明代理规则影响。
- **流量分析**读取 nlbwmon 周期统计和连接跟踪。约每 20 秒估算 IPv4 TCP 透明重定向增量，短连接、UDP 和计数器重置会导致漏计。单一出站与 Guardian 一致时按节点归集，目标地区按 chnroute 归类。DNS 排行复用同一浏览器的 AdGuard Home 登录，仅请求汇总统计。
- **出口身份**只有手动确认才会向 ident.me、ipwho.is 和 whoami.akamai.net 查询，IP 归属查询会向服务商提供所查地址。网络类型按运营商名称推测。浏览器 WebRTC 测试单独调用 Google STUN。解析器和候选地址只供排查，不能单独判定泄漏。

采样历史保存在内存目录 `/tmp/eternity-center`，重启清零。主机名、订阅、密钥和登录凭据不进入构建。使用 OpenWrt 的 Lua 5.1 和 luci.jsonc，在 `/usr/share/eternity-center` 目录下运行仓库的 `scripts/test-center.lua` 可离线验证估算和模拟出口数据。

在「服务 → PassWall Guardian → 保障分析」查看当前节点站点评分、订阅和节点评分趋势。自动隔离位于 Guardian 的「策略设置」，默认关闭。连续 3 次失败的备用节点会在自动切换时暂时跳过，复测成功后恢复。
