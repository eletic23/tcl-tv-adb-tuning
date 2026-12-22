---
name: tcl-tv-adb-tuning
description: TCL rtd299x_tv030（Android 4.2.1 / API17）老电视的 adb 远程运维手册：电视直连 ZeroTier（手机 nc 中继备用）、用 tclsu 提权、去广告/精简桌面/装 TV 应用/禁自启的完整流程与踩坑。用户要求操作 TCL 电视、远程 adb 电视、给电视装应用或禁自启时手动调用。
disable-model-invocation: true
agent_created: true
---

# TCL 电视 adb 远程运维

针对 TCL `rtd299x_tv030`（Android 4.2.1 / API17 / 1GB RAM）的实测运维手册。覆盖异地链路、root、系统精简、应用安装、自启治理五条主线。所有命令已在真机验证，记录的是「能跑通的版本」和「踩过的坑」，不是通用教程。

## 适用设备与边界

- 电视：`rtd299x_tv030`，Android 4.2.1 / API17，约 1GB RAM，ADB 端口 5555 常开。
- 环境：Windows + Git Bash；电脑 `C:/tools/platform-tools/adb.exe`（1.0.41）。
- 用户网络：电脑在 `192.168.31.x`（ZT `192.168.168.2`），电视跑 ZeroTier 静态二进制拿到 ZT `192.168.168.10`（主链路），手机 Mi14Pro（ZT `192.168.168.11`）仅无 ZT 时做 nc 中继备用。电视局域网 `192.168.10.6`。
- 系统限制：无 `cmd`、无 `pm set-home-activity`、无 `appops`、无 `pm hide`、本机 `pm` 无 `--user` 参数、无 `md5sum`、toybox 无 `sort`。写命令前先确认该版本是否支持。

## 流程总览

按顺序推进，每步的完成判据是下一步的入口条件。

```
1. 建链路 → 2. 取 root → 3. 盘点与决策 → 4. 执行精简/安装 → 5. 重启验证 → 6. 留档
```

### 1. 建立并恢复 adb 链路

**首选：电视 ZT 直连**。电视跑 ZeroTier 官方 armhf 静态二进制（非 APK、无桌面图标），电脑直连 ZT 地址：

```sh
adb connect 192.168.168.10:5555
adb -s 192.168.168.10:5555 shell getprop ro.product.model   # rtd299x_tv030
```

- ping 通但 adb 超时：先 `adb kill-server && adb start-server`。
- daemon 被 SIGHUP 杀掉：`pidof zerotier-one` 为空时，用 `setsid` 重启（**不能用 `&`**，会被管道退出信号杀掉；`setsid -f` 在此 busybox 不支持）。
- 重启后 `/dev/net/tun` 消失，需 `mknod /dev/net/tun c 10 200` + `chmod 666`。
- 开机自启已部署在 `/system/etc/install-recovery.sh`（`flash_recovery` 钩子），脚本 `scripts/install-recovery.sh`，已真实重启验证（开机 30 秒内 ZT 直连恢复；`ztd.log` 早期可能有一条 `sendto: Network unreachable`，daemon 自动自愈）。

**备用：手机 nc 中继**（无 ZT 直连时）：
1. 从手机「无线调试」页读当前端口（**每次重开都会变**，历史值 41657→42453→37459→34729→43897→43759→33549）。
2. `adb connect 192.168.168.11:{手机端口}` 连手机。
3. 手机内起中继：`adb -s {手机} shell "nc -L -p 15556 -s 192.168.168.11 nc {电视IP} 5555 >/dev/null 2>&1 &"`。
4. `adb connect 192.168.168.11:15556` 连电视。
5. 验证 `getprop ro.product.model` 返回 `rtd299x_tv030`。

**链路断了**：走中继时先查 `pidof nc`（中继丢失比 ZT 掉线更常见）；走直连时先查 `pidof zerotier-one`。端口和电视 IP 每次重新确认，禁止套旧值。脚本 `scripts/tv_relay.sh`（中继 start/status/stop）。

完成判据：`adb devices` 中电视地址状态为 `device`，`getprop` 返回正确型号。

细节与排障：读 `references/link.md`。

### 2. 获取 root

TCL 固件藏了 setuid 后门 `/system/xbin/tclsu`（`-rwsr-sr-x root root`）。

- 调用方式：`printf 'id\n' | adb -s {电视} shell tclsu`。
- `tclsu -c '复合命令'` 会报 `exec failed ... No such file or directory`；`tclsu id` 会卡在交互 shell。必须逐行喂命令，用 `timeout` 包住，末尾加 `exit`。
- `/system` 默认 ro，重启后回 ro；每次改系统分区前先 `mount -o remount,rw /system`。
- 验证：`printf 'id\n' | adb -s {电视} shell tclsu` 返回 `uid=0(root)`。

无 root 时 `pm disable-user` / `pm uninstall` 系统包会被 TCL ROM 拦截（SecurityException, uid 2000→10060，进程 Killed 137），别在无 root 状态下硬试。

完成判据：root shell 返回 `uid=0(root)`，且能在 root 下成功 `pm disable-user` 一个包。

细节：读 `references/root.md`。

### 3. 盘点与决策

先取证再动手。三类清单：

- **包清单**：`pm list packages -s`（系统包）/ `-3`（第三方包）。`/data/app` 是第三方、`/system/app` 是系统包。
- **内存/自启**：root 下 `/proc/[0-9]*/stat` 字段22(starttime) 算启动时刻，配合 `dumpsys package` 抓 `BOOT_COMPLETED` 接收器。
- **包名映射**：显示名→包名用焦点监控最快——用户逐个打开应用，每 2 秒抓 `dumpsys window windows | grep -i mCurrentFocus`。

决策规则：
1. 第三方包（`/data/app`）可 `pm uninstall -k`，可回滚（先备份 APK 到 `/sdcard/apk-backup/`）。
2. 普通系统包 root 下 `pm disable-user`（可 `pm enable` 回滚）。
3. **system uid / persistent 自启进程**：`disable-user` 挡不住（kill -9 后仍被守护拉起），必须备份后物理删 `/system/app/` 下的 APK。
4. 核心包勿动：`com.tcl.cyberui`（桌面）、`com.tcl.tv`、`com.tcl.settings`、`com.tcl.tvos.*`、`com.android.*`。禁用 cyberui 会导致桌面/遥控卡死。
5. 投屏组（`com.tcl.airplay.*`、`com.tcl.dongle.*`）默认保留，除非用户明确要求动。
6. **绝不用未授权的包做卸载实测**——`pm uninstall -k` 会删 APK + 数据，无备份无法恢复。判定能否卸载用 `pm list packages -s` 查是否系统包即可。

完成判据：产出带编号的候选清单，用户已选数字，且每个候选标注了包名、路径、功能、回滚方式。

细节：读 `references/packages.md` 和 `references/autostart.md`。

### 4. 执行精简 / 安装 / 换桌面

**禁用**：root 下 `pm disable-user <包>` 或 `pm disable <包>/<组件>`；批量时逐行喂给 tclsu，末尾 `echo R=$?` 记录每个结果。禁用组件用 `pm disable 包/组件名`，保留应用本体可用。

**物理删 APK**（断自启根）：
```
mount -o remount,rw /system
mkdir -p /sdcard/apk-backup
cp /system/app/X.apk /sdcard/apk-backup/
cmp /system/app/X.apk /sdcard/apk-backup/X.apk && echo SAME
rm -f /system/app/X.apk && echo DELETED
```
电视无 `md5sum`，用 `cmp` 逐字节校验。备份累计留档，回滚=拷回 + `chmod 644` + 重启。

**装 TV 应用**：
- 选版：优先官方 CDN 直链，避开需要 API17 以上或验证码的站。验证 APK 的 `minSdk` 兼容 API17（中文包名在二进制 Manifest 里要用 `utf-16le` 解码才能命中）。
- 大文件（>20MB）走 HTTP 中继比 adb push 快 10 倍：电脑 `python -m http.server 18080` → 手机 `nc -L -p 18080 -s {手机局域网IP} nc 192.168.168.2 18080` → 电视 `wget -O /sdcard/x.apk http://{手机局域网IP}:18080/x.apk`（电视 busybox wget 不支持 HTTPS）。
- 安装：电视 shell 内 `pm install -r /sdcard/x.apk`（绕开 Git Bash 的 MSYS 路径转换）。
- 校验失败（`INSTALL_FAILED_VERIFICATION_FAILURE`）时：root 下把 APK 直接 `cp` 到 `/system/app/` + `chmod 644` + 重启，让系统扫描注册。

**换默认桌面（不禁用原桌面）**：
```
adb -s {电视} shell "am start -a android.intent.action.MAIN -c android.intent.category.HOME"
```
弹出系统原生桌面选择器，用户遥控选目标 + 「始终」。默认记录写在 `/data/system/users/0/package-restrictions.xml` 的 `<preferred-activities>`。开机第一屏仍进 TCL cyberui（固件硬编码），HOME 键进新桌面。

完成判据：每个操作有 `Success` / `disabled` / `DELETED` 回显，且关键项有 `cmp` 或状态复查。

细节：读 `references/apps.md`。

### 5. 重启验证

重启是验收环节，不是可选项：

- `reboot` 后等待开机（约 30-40 秒），确认 `boot_completed=1`。
- 复查：禁用包仍 disabled、物理删的进程不再出现、包计数符合预期、root 仍可用（`tclsu` 未丢）、桌面焦点正常、`MemFree` 变化。
- 注意 `disable-user` 不杀已运行进程，被守护的进程（usagestats/c2dm 类）必须重启才停。
- 开机自启太多是卡顿根因：1GB RAM 下开机 90 秒内启动上百进程，空闲内存从 54MB 提升到 400MB 是合理目标。

完成判据：重启后所有预期状态保持，系统焦点正常，内存较基线改善。

### 6. 留档

- 所有跑过的脚本留一份副本：归档库 `C:/Users/ZEEnd/WorkBuddy/ds1900-scripts/local/`，写归档头（用途/背景/环境/用法）。
- 每次重大操作写工作日志到当前会话 `.workbuddy/memory/YYYY-MM-DD.md`（append-only）。
- 回滚凭据（备份 APK）留在电视 `/sdcard/apk-backup/`，不要清。

## 高频坑速查

| 现象 | 原因 | 处理 |
|---|---|---|
| ZT 直连 `offline` | zerotier daemon 被 SIGHUP 杀 | 电视 `pidof zerotier-one`；setsid 重启 + 重建 tun |
| ping 通 ZT 地址但 adb 超时 | adb server 坏状态 | `adb kill-server && adb start-server` 再 connect |
| 手机中继 `offline` | 手机 nc 中继被清掉 | 手机 `pidof nc` 查；重建中继；端口从截图重新读 |
| `pm disable-user` 报 Killed 137 | 无 root，TCL ROM 拦截 | 用 tclsu 提权后重试 |
| `tclsu -c '...'` 报 no such file | 后门不支持 -c 带空格串 | `printf 'cmd\n' \| adb shell tclsu` 逐行喂 |
| `INSTALL_FAILED_VERIFICATION_FAILURE` | framework 层校验 | root 下 cp 到 `/system/app` + 重启 |
| 遥控失效、桌面卡死 | 禁用了 cyberui | `pm enable com.tcl.cyberui` + 重启 |
| `adb pull` 路径报 `C:/.../sdcard` | MSYS 路径转换 | `export MSYS_NO_PATHCONV=1` |
| 后台起 wget 只下到部分 | 命令返回后进程被清理 | 用前台 adb shell + run_in_background |
| 电视无 md5sum / sort | toybox 精简 | 用 `cmp` 校验；du 结果拉回本地排序 |

## 脚本与参考

- `scripts/tv_relay.sh`：手机中继 start/status/stop，环境变量覆盖端口和 IP。
- `scripts/test_tv_relay.sh`：链路脚本的测试。
- `scripts/scan_autostart.sh`：一键自启扫描（权限/接收器/禁用状态/RSS/守护测试），`--revival` 附加守护测试。
- `scripts/test_scan_autostart.sh`：自启扫描脚本测试（6 断言）。
- `scripts/install-recovery.sh`：ZT daemon 开机自启（部署到 `/system/etc/install-recovery.sh`）。
- `scripts/test_zerotier_autostart.sh`：自启脚本测试（10 断言）。
- `references/link.md`：ZT 直连、手机中继、端口变化史、HTTP 中继传大文件。
- `references/root.md`：tclsu 后门细节与调用陷阱。
- `references/packages.md`：包清单、禁用档位、物理删除清单、回滚。
- `references/autostart.md`：自启扫描方法、BOOT_COMPLETED 接收器清单、禁用记录。
- `references/apps.md`：TV 应用装法、桌面切换、默认桌面持久化。
