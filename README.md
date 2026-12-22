# TCL 老电视 adb 去广告与精简运维

Android 4.2 / API 17 老电视的 adb 实战手册：电视直连 ZeroTier、`tclsu` root 提权、系统包与自启组件禁用、物理删 APK、TV 应用侧载、默认桌面切换。针对 TCL `rtd299x_tv030`（Android 4.2.1 / 1GB RAM）实测验证。

关键词：TCL 电视去广告、Android 4.2 老电视、adb 远程运维、tclsu root、ZeroTier 直连电视、智能电视精简、开机自启治理、TV 应用侧载、Aerial Lite 桌面。

这不是通用教程。所有命令都在真机验证过，写的是「能跑通的版本」和「踩过的坑」。

## 适用性判定

先看这张表，30 秒判断本仓库能不能用在你设备上。

| 判定项 | 本仓库适用 | 不适用 |
|---|---|---|
| 系统版本 | Android 4.2 / API 17（无 `cmd`、无 `appops`、无 `pm set-home-activity`） | Android 5.0 以上，直接用新版 `cmd package` 工具链更省事 |
| 机型 | TCL `rtd299x_tv030`（Realtek 芯片，2016 年前后 eng ROM） | 其他品牌或 TCL 其他机型，`tclsu` 后门不一定存在 |
| Root | 固件自带 `/system/xbin/tclsu`（setuid root） | 无此后门且无法解锁，系统包禁用会被 ROM 拦截 |
| ADB | 电视 5555 端口常开，允许 shell | ADB 关闭或只开放受限权限 |
| 网络 | 电视能自入 ZeroTier（静态二进制），直连 `192.168.168.x:5555`；无 ZT 时用手机 nc 中继 | 电脑与电视同局域网，直接 `adb connect <电视IP>:5555` 即可 |
| 目标 | 去广告、精简桌面、禁自启、侧载 TV 应用 | 只要清理缓存，用电视自带清理工具即可 |

**不匹配时的出路**：Android 5+ 的电视看 `Gathin23/cleanyourtv` 和 GenTV 桌面；没有 `tclsu` 的 TCL 机型走 DNS 层广告拦截（AdGuard Home / Pi-hole）和电视自带隐私开关；只清缓存不需要本仓库。

## 为什么需要它

这台电视的现状是：

- 电脑和电视跨网段。电视跑 ZeroTier 静态二进制后直连 `192.168.168.10:5555`；无 ZT 时用手机做 TCP 中继（备用）。
- 系统太老：Android 4.2.1，没有 `cmd`、`pm set-home-activity`、`appops`、`pm hide`，也没有 `md5sum`。
- 出厂桌面广告多、自启多，1GB RAM 开机后被吃到只剩几十 MB。
- 官方 root 通道不存在，但固件里留了 setuid 后门 `tclsu`。

本仓库把这些环境限制和对应解法收敛成一份可复用的手册。

## 适用设备与环境

| 项 | 值 |
|---|---|
| 电视 | TCL `rtd299x_tv030`，Android 4.2.1 / API 17，约 1GB RAM，ADB 端口 5555 常开；ZT 直连 `192.168.168.10:5555` |
| 电脑 | Windows + Git Bash，adb 1.0.41（`C:/tools/platform-tools/adb.exe`），ZT `192.168.168.2` |
| 手机（备用） | 无 root，装 ZeroTier 和 toybox `nc`，同时连 ZeroTier 与电视局域网，仅无 ZT 直连时做中继 |
| 网络 | 电视 ZT `192.168.168.10`（主）；手机 ZT `192.168.168.11`（备）；电视局域网 `192.168.10.6` |
| 已验证工具 | `tclsu` 提权、`pm disable-user`、`pm disable <包>/<组件>`、物理删 `/system/app/*.apk`、ZeroTier armhf 静态二进制 |
| 自启服务 | `/system/etc/install-recovery.sh`（`flash_recovery` 钩子）拉起 ZT daemon，setsid 脱离终端，2026-12-22 重启实测通过 |

## 本机实测台账

[DEVICE-STATE.md](DEVICE-STATE.md) 记录这台 `rtd299x_tv030` 实际做过哪些改动——禁用的包和组件、物理删的 APK、装的应用、默认桌面、回滚方式。方法论看本 README 和 [SKILL.md](SKILL.md)，当前状态看台账。

## 禁用组件清单

[COMPONENT-LISTS.md](COMPONENT-LISTS.md) 是按应用分组的 TV 组件禁用清单——酷喵、极光的实测保活组件全名，系统自启接收器，关键词判定表，以及「没有现成清单时怎么自己挖」的方法。网上这类清单多为手机 App，TV 版资料稀少，这份是 `dumpsys` 实测逐组件验证的结果。

## 五条主线

1. **建链路**：电视跑 ZeroTier 静态二进制直连；无 ZT 时用手机 `nc` 中继。
2. **取 root**：用固件自带的 `/system/xbin/tclsu` 提权，绕过无 root 时 ROM 对 `pm` 的拦截。
3. **盘点决策**：抓包清单、内存占用、自启接收器、显示名与包名映射，产出带编号的候选清单后再动手。
4. **执行**：禁用包或组件、备份后物理删 APK、装 TV 应用、切默认桌面。
5. **重启验证**：重启后复查禁用状态、进程、焦点、内存，确认修改持久化。

## 快速开始

## 首选：电视 ZeroTier 直连

电视跑 ZeroTier 官方 armhf 静态二进制（非 APK，无桌面图标），电脑直接连：

```sh
adb connect 192.168.168.10:5555
adb -s 192.168.168.10:5555 shell getprop ro.product.model
# 期望返回 rtd299x_tv030
```

若 ping 通但 adb 超时，先 `adb kill-server && adb start-server` 清掉 server 坏状态。

电视侧 daemon 由 `/system/etc/install-recovery.sh` 开机自启；手动启动用 setsid（不能用 `&`，会被 SIGHUP 杀掉），重启后需重建 tun 节点。细节见 [references/link.md](references/link.md)。

## 备用：手机 nc 中继（无 ZT 直连时）

```sh
# 1. 从手机「无线调试」页读当前 adb 端口（每次重开都会变），连手机
adb connect 192.168.168.11:{手机端口}

# 2. 在手机上起 nc 中继，把电视的 5555 暴露到 15556
adb -s 192.168.168.11:{手机端口} shell \
  "nc -L -p 15556 -s 192.168.168.11 nc {电视IP} 5555 >/dev/null 2>&1 &"

# 3. 连电视，验证型号
adb connect 192.168.168.11:15556
adb -s 192.168.168.11:15556 shell getprop ro.product.model
```

链路断了先查 `adb -s 192.168.168.11:{手机端口} shell pidof nc`。中继进程丢失比 ZeroTier 掉线更常见。封装好的 `scripts/tv_relay.sh` 支持 start / status / stop。

取 root 用逐行喂命令的方式，`tclsu -c` 在这台机器上不可用（device 用直连或中继地址均可）：

```sh
printf 'id\n' | adb -s 192.168.168.10:5555 shell tclsu
# 期望 uid=0(root)
```

## 一键扫描自启

```sh
bash scripts/scan_autostart.sh 192.168.168.10:5555          # 声明权限 + 接收器 + 禁用状态 + RSS
bash scripts/scan_autostart.sh 192.168.168.10:5555 --revival # 附加守护复活测试（会 force-stop，看片时勿用）
```

## 目录结构

```
.
├── README.md                # 本文件，适用性判定 + 快速开始 + 坑速查
├── SKILL.md                 # 六步主线流程、完成判据、高频坑速查表
├── DEVICE-STATE.md          # 本机实测台账：实际改了什么、怎么回滚
├── COMPONENT-LISTS.md       # TV 应用禁用组件清单 + 自挖方法（核心价值页）
├── LICENSE                  # MIT
├── references/
│   ├── link.md              # 链路拓扑、端口变化史、HTTP 中继传大文件
│   ├── root.md              # tclsu 后门细节与调用陷阱
│   ├── packages.md          # 包清单、禁用档位、物理删除清单、回滚
│   ├── autostart.md         # 自启扫描方法、BOOT_COMPLETED 接收器清单、禁用记录
│   └── apps.md              # TV 应用装法、桌面切换、默认桌面持久化
├── scripts/
│   ├── tv_relay.sh          # 手机中继 start / status / stop（备用）
│   ├── test_tv_relay.sh     # 链路脚本测试
│   ├── scan_autostart.sh    # 一键自启扫描：权限/接收器/禁用状态/RSS/守护测试
│   ├── test_scan_autostart.sh # 自启扫描脚本测试（6 断言）
│   ├── install-recovery.sh  # ZT daemon 开机自启（部署到 /system/etc/）
│   └── test_zerotier_autostart.sh # 自启脚本测试（10 断言）
```

作为 WorkBuddy skill 使用时，把整个仓库放到 `~/.workbuddy/skills/tcl-tv-adb-tuning/`。技能设为手动调用（`disable-model-invocation: true`），不会自动触发。

## 高频坑速查

| 现象 | 原因 | 处理 |
|---|---|---|
| 电视 adb `offline`（走 ZT 直连） | ZT daemon 被 SIGHUP 杀掉 | 电视 `pidof zerotier-one`；setsid 重启 + 重建 tun 节点 |
| ping 通 ZT 地址但 adb 超时 | adb server 残留坏状态 | `adb kill-server && adb start-server` 再 connect |
| 手机中继 `offline` | 手机 nc 中继被清掉 | 手机 `pidof nc` 查；重建中继；端口从截图重新读 |
| `pm disable-user` 报 Killed 137 | 无 root，TCL ROM 拦截 | 用 `tclsu` 提权后重试 |
| `tclsu -c '...'` 报 no such file | 后门不支持带空格的 `-c` 串 | `printf 'cmd\n' \| adb shell tclsu` 逐行喂 |
| `INSTALL_FAILED_VERIFICATION_FAILURE` | framework 层校验 | root 下 `cp` 到 `/system/app` + `chmod 644` + 重启 |
| 遥控失效、桌面卡死 | 禁用了 `com.tcl.cyberui` | `pm enable com.tcl.cyberui` + 重启 |
| `adb pull` 路径报 `C:/.../sdcard` | MSYS 路径转换 | `export MSYS_NO_PATHCONV=1` |
| 后台起 wget 只下到部分 | 命令返回后进程被清理 | 前台 adb shell + run_in_background |
| 电视无 `md5sum` / `sort` | toybox 精简 | 用 `cmp` 校验；`du` 结果拉回本地排序 |

## 边界与安全

- 这些操作会改系统分区。动手前先备份 APK，回滚凭据留在电视 `/sdcard/apk-backup/`，不要清。
- 核心包勿动：`com.tcl.cyberui`（桌面）、`com.tcl.tv`、`com.tcl.settings`、`com.tcl.tvos.*`、`com.android.*`。禁用桌面会导致遥控卡死。
- 投屏组 `com.tcl.airplay.*` / `com.tcl.dongle.*` 默认保留。
- 禁用组件用 `pm disable <包>/<组件>`，保留应用本体可用，优先于禁用整个应用或删 APK。
- 物理删 APK 只针对 system uid / persistent 自启这类 `disable-user` 挡不住的进程。
- 仅用于自有设备。第三方 APK 的来源和签名自行核验。
