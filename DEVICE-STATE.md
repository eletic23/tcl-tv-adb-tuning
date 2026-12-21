# TCL 电视实测设备台账

记录 `rtd299x_tv030` 这台电视**实际做过哪些改动**，以及每项的回滚方式。方法论见 `SKILL.md`，本文件只记状态。

> 最后更新：2026-12-21
> 重要分水岭：2026-12-20 20:21 用户恢复出厂。此前的屏保/动画设置、清缓存、`pm clear` 桌面、卸 TCL 教育包全部被重置。以下只列恢复出厂后重做的、当前有效的操作。

## 设备与链路

| 项 | 值 |
|---|---|
| 型号 | TCL `rtd299x_tv030`，Android 4.2.1 / API 17，约 1GB RAM |
| 电视 adb | `192.168.10.6:5555`（历史上变过 IP，每次重新扫） |
| 手机 | Mi14Pro，无 root，ZT `192.168.168.11`，局域网 IP 变过 `192.168.10.3` / `192.168.10.5` |
| 手机 adb 端口 | 每次重开随机，历史值 41657→42453→37459→34729→43897 |
| 中继 | 手机 `nc -L -p 15556 -s 192.168.168.11 nc 192.168.10.6 5555`，电脑连 `192.168.168.11:15556` |
| Root | `/system/xbin/tclsu`，逐行喂命令，root 后重启仍可用 |

## 包级禁用（20 个，可回滚）

Root 下 `pm disable-user <包>`。回滚：`pm enable <包>`（root 下执行）。

**第一批 6 个**（广告/遥测，12-20）
- `com.android.tcl.messagebox`
- `com.golive.advert`
- `com.tcl.adservice`
- `com.tcl.showmessage`
- `com.tcl.sticker`
- `com.tcl.usagestats`

**第二批 10 个**（游戏中心/应用市场/教育/点播，12-20）
- `com.tcl.c2dm.client`
- `com.tcl.usercenter`
- `com.tcl.screensaver`
- `com.atet.tvgamepad`
- `com.tencent.tvgamehall`
- `com.tcl.gamecenter`
- `com.sxhl.tcltvmarket`
- `com.tcl.appmarket2`
- `com.huan.edu.lexue`
- `com.golive.cinema`

**第三批剩余 4 个**（12-21）
- `com.iflytek.xiri`
- `com.iflytek.xiri.ime`
- `com.iflytek.recognize.service`
- `com.tcl.tvos.softwaremanager`

> 第三批原本禁了 10 个，其中 6 个（xiri2.system / voicemanager / itvs / tlrclient / mtkVersionUpdate / showcome）因 `disable-user` 挡不住 system uid 自启，改为物理删 APK，见下节。禁用包数因此从 26 降到 20。

## 组件级禁用（10 个，可回滚）

Root 下 `pm disable <包>/<组件>`，只禁接收器，应用本体可用。回滚：`pm enable <包>/<组件>`。

| 包 | 组件 | 用途 |
|---|---|---|
| `com.tcl.xian.StartandroidService` | `.StartBroadcastReceiver` | 开机自启服务 |
| `com.tcl.vod` | `.BootCompletedReceiver` | TCL 点播自启 |
| `com.tcl.servicedetect` | `.broadcastreceiver.ServiceDetectReceiver` | 服务检测 |
| `com.broadcom.bt.app.bt3d` | `.Bluetooth3DReceiver` | 蓝牙 3D 眼镜 |
| `com.tcl.factory.view` | `.BootUpReceive` | 工程模式 |
| `com.ktcp.video` | `com.ktcp.msg.lib.BootCompletedReceiver` | 腾讯极光自启 |
| `com.ktcp.video` | `com.tencent.qqlivetv.keeplive.receiver.BootReceiver` | 保活 |
| `com.ktcp.video` | `com.tencent.qqlivetv.android.recommendation.RecommendReceiver` | 推荐 |
| `com.ktcp.video` | `.receiver.AutoBootReceiver` | 自启 |
| `com.cibn.tv` | `com.yunos.tv.yingshi.boutique.boot.TotalActionReceiver` | CIBN 酷喵自启 |

**保留未禁**：`com.dongle.server/.BootReceiver` —— 疑似无线显示/投屏相关，与「投屏不动」要求冲突，留着。

持久化位置：`/data/system/users/0/package-restrictions.xml` 的 `<disabled-components>` 段，重启后复查确认写入。

## 物理删除 APK（9 个，备份可回滚）

备份目录：电视 `/sdcard/apk-backup/`。删除前用 `cmp` 逐字节校验备份一致（电视无 `md5sum`）。删除流程：root remount `/system` rw → `cp` 备份 → `cmp` 验证 → `rm` 源 APK → 重启。

**6 个 system uid 自启 APK**（12-21）
- `SystemXiri_rt95sign.apk`
- `VoiceManager_RT95.apk`
- `IflytekTVService.apk`
- `IflytekTlrService.apk`
- `versionUpdate.apk`
- `Showcome.apk`

**3 个桌面应用**（12-21，包名靠焦点监控确认）
- `com.jacky.launcher` — 猫桌面
- `com.rainbowex` — 彩虹视频
- `com.tcl.weixin` — 微信引导（StartUpActivity）

回滚：从 `/sdcard/apk-backup/` 拷回 `/system/app/` + `chmod 644` + 重启。备份累计 9 个 APK，不要清。

## 卸载第三方包（1 个）

- `com.tcl.bi` — 第三方 `/data/app`，`pm uninstall -k` 成功。

## 安装应用（5 个）

| 应用 | 包名 | 版本 | 安装方式 |
|---|---|---|---|
| B站 TV | `com.xiaodianshi.tv.yst` | 1.9.0.2 | HTTP 中继 + `pm install -r` |
| Aerial Lite 桌面 | `app.orchard.tv.lite` | 2.33 | 校验失败，root 直接 cp 到 `/system/app/` + 重启 |
| 当贝市场极速版 | `com.dbappstore.lite` | 4.3.1 | adb install |
| CIBN 酷喵 | `com.cibn.tv` | 14.0.1.3 | adb install |
| 云视听极光 | `com.ktcp.video` | 20.6.0.1011 | adb install |

## 桌面

- Aerial Lite 设为默认 HOME：触发系统 HOME 选择器，遥控选 Aerial + 「始终」。**不禁用原桌面** `com.tcl.cyberui`，仍 `enabled=1`。
- 持久化位置 `/data/system/users/0/package-restrictions.xml` 的 `<preferred-activities>`，重启后验证生效。
- 开机第一屏仍进 TCL cyberui（固件硬编码），按 HOME 键进 Aerial Lite。Lite 版无桌面守护，接管不了开机第一屏。

## 投屏组（未动）

按用户要求全程保留：`com.tcl.airplay.sink`、`com.tcl.airplay.audioSink`、`com.tcl.dongle.server`，以及 `com.dongle.server/.BootReceiver` 组件。

## 效果

| 指标 | 基线 | 当前 |
|---|---|---|
| 空闲内存 MemFree | 54MB | 393MB |
| 禁用包 | 0 | 20 |
| 禁用组件 | 0 | 10 |
| 物理删 APK | 0 | 9 |
| 开机自启进程 | 90 秒内 105 个 | 6 个自启 APK 删除后对应进程消失 |

卡顿根因是开机自启太多，不是单个应用。空闲内存提升主要来自禁用 + 物理删自启 APK + 重启。

## 回滚总原则

- 包级/组件级禁用：`pm enable <包>` 或 `pm enable <包>/<组件>`，root 下执行，立即生效。
- 物理删 APK：`/sdcard/apk-backup/` 拷回 `/system/app/` + `chmod 644` + 重启。
- 卸载第三方包：本地 APK 在 `downloads/` 有留存，重新 `pm install` 即可。
- 默认桌面：再触发一次 HOME 选择器，选回 TCL cyberui + 「始终」。
