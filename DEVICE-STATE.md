# TCL 电视实测设备台账

记录 `rtd299x_tv030` 这台电视**实际做过哪些改动**，以及每项的回滚方式。方法论见 `SKILL.md`，本文件只记状态。

> 最后更新：2026-12-22
> 重要分水岭：2026-12-20 20:21 用户恢复出厂。此前的屏保/动画设置、清缓存、`pm clear` 桌面、卸 TCL 教育包全部被重置。以下只列恢复出厂后重做的、当前有效的操作。

## 设备与链路

| 项 | 值 |
|---|---|
| 型号 | TCL `rtd299x_tv030`，Android 4.2.1 / API 17，约 1GB RAM |
| 电视 adb（主） | ZT 直连 `192.168.168.10:5555`，2026-12-22 起为主链路 |
| 电视 adb（备） | 局域网 `192.168.10.6:5555`（历史上变过 IP，每次重新扫） |
| 电视 ZT daemon | Official armhf 静态二进制 `/data/local/zerotier/zerotier-one`，节点 ID `869cba2fc1`，RSS 约 5.5MB；setsid 启动，开机自启脚本 `/system/etc/install-recovery.sh`（12-22 重启实测通过） |
| 手机（备用） | Mi14Pro，无 root，ZT `192.168.168.11`，局域网 IP 变过 `192.168.10.3` / `192.168.10.5`，仅无 ZT 直连时做中继 |
| 手机 adb 端口 | 每次重开随机，历史值 41657→42453→37459→34729→43897→43759→33549 |
| 中继（备用） | 手机 `nc -L -p 15556 -s 192.168.168.11 nc 192.168.10.6 5555`，电脑连 `192.168.168.11:15556` |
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

## 组件级禁用（30 个，可回滚）

Root 下 `pm disable <包>/<组件>`，只禁组件，应用本体可用。回滚：`pm enable <包>/<组件>`。

### 开机自启接收器（11 个，12-20/21/22）

| 包 | 组件 | 用途 |
|---|---|---|
| `com.tcl.xian.StartandroidService` | `.StartBroadcastReceiver` | 开机自启服务 |
| `com.tcl.vod` | `.BootCompletedReceiver` | TCL 点播自启 |
| `com.tcl.vod` | `com.tencent.ktsdk.report.MtaPkgReceiver` | 腾讯 MTA 统计上报，BOOT_COMPLETED 拉起 `MtaReportService`（12-22 补禁） |
| `com.tcl.servicedetect` | `.broadcastreceiver.ServiceDetectReceiver` | 服务检测 |
| `com.broadcom.bt.app.bt3d` | `.Bluetooth3DReceiver` | 蓝牙 3D 眼镜 |
| `com.tcl.factory.view` | `.BootUpReceive` | 工程模式 |
| `com.ktcp.video` | `com.ktcp.msg.lib.BootCompletedReceiver` | 腾讯极光自启 |
| `com.ktcp.video` | `com.tencent.qqlivetv.keeplive.receiver.BootReceiver` | 保活 |
| `com.ktcp.video` | `com.tencent.qqlivetv.android.recommendation.RecommendReceiver` | 推荐 |
| `com.ktcp.video` | `.receiver.AutoBootReceiver` | 自启 |
| `com.cibn.tv` | `com.yunos.tv.yingshi.boutique.boot.TotalActionReceiver` | CIBN 酷喵自启 |

⚠️ **12-21 16:09 极光应用内更新到 20.7.0.1009 后，`AutoBootReceiver` 被重置为 enabled**（另 3 个仍 disabled）。已重新 `pm disable`，复查 4 个 BOOT 接收器全部 disabled、`enabledComponents` 为空。教训：**应用更新会重置部分组件的禁用状态，升级后必须复查**。

⚠️ **12-22 补禁 `MtaPkgReceiver`**：之前以为禁用 `com.tcl.vod/.BootCompletedReceiver` 就断了点播自启，实测开机后 `com.tcl.vod` 进程仍常驻 36MB。查 `dumpsys activity services com.tcl.vod` 定位到真正拉起者是同包内另一个 BOOT_COMPLETED 接收器 `com.tencent.ktsdk.report.MtaPkgReceiver` → `MtaReportService`。补禁后 `am force-stop com.tcl.vod`，T+3/8/18 秒均 GONE、服务列表清空。教训：**同一包的多个 BOOT_COMPLETED 接收器要逐个核对，不能只禁一个就收工**。

> 同日只读探测 `com.tcl.cyberui`（104MB，2 进程）：`userId=1000 / sharedUser=android.uid.system`，持有 `com.tcl.ShortcutKey`、`INJECT_EVENTS`、`MANAGE_APP_TOKENS` 等权限，`.StartUpReceiver` 监听 `BOOT_P0`/`BOOT_COMPLETED`/`STR_RESUME_COMPLETED` 等 6 个广播——它是系统桌面 + 遥控快捷键分发 + 休眠唤醒中枢，之前整包禁用导致遥控失效的根因即在此。**保持 enabled=1 不动**；`:remote` 进程 28MB 由主进程 bind 的 `LauncherUpdateService` 撑起，收益小风险高，未动。

### CIBN 酷喵保活/推送组件（19 个，12-21）

用户实测「打开酷喵再退出」后进程仍存活；`am force-stop com.cibn.tv` 后 3/6/10 秒反复复活（PID 一直换）。根因是应用自带守护 `AliveService` + 阿里系 SDK 互拉。分两批 root `pm disable`，最终强停后 8 秒、18 秒均不再复活；重新启动酷喵焦点正常在 HomeActivity，功能未坏。

**第一批 10 个**（阿里推送/埋点 SDK，禁完仍复活，非根因）
- `com.taobao.accs.ServiceReceiver`
- `com.taobao.agoo.AgooCommondReceiver`
- `com.taobao.accs.ChannelService` ← 实测仍 enabled，本条未生效
- `com.taobao.tao.powermsg.PowerMsgReceiver`
- `com.alibaba.analytics.AnalyticsService`
- `org.android.agoo.accs.AgooService`
- `com.taobao.accs.data.MsgDistributeService`
- `com.taobao.orange.service.OrangeApiService`
- `com.taobao.orange.accssupport.OrangeAccsService`
- `com.taobao.agoo.TaobaoMessageIntentReceiverService`

**第二批 10 个**（真正的守护/保活，禁完断根）
- `com.cibn.tv.daemon.AliveService` ← 元凶，应用自己的保活守护
- `com.aliott.agileplugin.dynamic.component.Dynamic00000Service`
- `mtopsdk.xstate.XStateService`
- `anetwork.channel.aidl.NetworkService`
- `com.yunos.tv.yingshi.boutique.bundle.inavAd.dau.agoo.UserSignInOutReceiver`
- `com.youku.tv.nma.NmaReceiver`
- `com.youku.tv.threadhook.ThreadHookerService`
- `com.aliott.p2p.RemoteBackgroundService`
- `com.aliott.p2p.RemoteP2pService`
- `com.aliott.m3u8Proxy.p2pvideocache.BackgroundProxyService`

另：`com.youku.ott.remotelog.service.AssistantService` 路径写错，未禁成。上表 19 个（`TotalActionReceiver` 已在上面开机自启节计入）是 `dumpsys package com.cibn.tv` 实际确认 disabled 的清单；`ChannelService` 是唯一仍 enabled 的推送组件，未断干净但已不影响保活。

**保留未禁**：`com.dongle.server/.BootReceiver` —— 疑似无线显示/投屏相关，与「投屏不动」要求冲突，留着。

持久化位置：`/data/system/users/0/package-restrictions.xml` 的 `<disabled-components>` 段，重启后复查确认写入。

**现成规则参考（搜网友整理，TV 版 applicable 的少）**：LetITFly BBS 是 My Android Tools 的规则库，但主流是手机 App（QQ/微信/UC/淘宝），TV 版只有零星条目（如斗鱼 TV `tv.douyu` 服务全禁、B站保留 `IjkMediaPlayerService`/`VideoDownloadService`）。通用规律：带 `push`/`ad`/`update`/`daemon`/`Alive`/`accs`/`agoo`/`analytics`/`XState` 的服务和接收器可禁，核心播放/下载服务保留。酷喵这 19 个是本机 `dumpsys` 实测挖出来的，没有现成 TV 版清单可抄。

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
| 云视听极光 | `com.ktcp.video` | 20.7.0.1009 | adb install，12-21 16:09 应用内更新（原 20.6.0.1011） |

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
| 禁用组件 | 0 | 30（开机自启 11 + 酷喵保活 19）|
| 物理删 APK | 0 | 9 |
| 开机自启进程 | 90 秒内 105 个 | 6 个自启 APK 删除后对应进程消失 |

卡顿根因是开机自启太多，不是单个应用。空闲内存提升主要来自禁用 + 物理删自启 APK + 重启。

## 2026-12-22 重启验证（全量持久化确认）

重启命令：`printf 'reboot\nexit\n' | adb -s 192.168.168.10:5555 shell tclsu`（shell 用户直接 `reboot` 报 `Operation not permitted`）。

| 检查项 | 结果 |
|---|---|
| ZT 开机自启 | 通过。开机 30 秒后 `192.168.168.10:5555` 直连恢复；daemon PID 1463（PPID 796 = init 拉起的 `/system/bin/sh`，即 `install-recovery.sh`），`ztr4nw2yen` 接口 `192.168.168.10/24`，MAC `aa:4a:3b:9d:83:0b` 不变 |
| `/dev/net/tun` | 重建成功，权限 `crw-rw-rw- root root 10,200` |
| `ztd.log` | 仅一行 `sendto: Network unreachable`（init 早期网络尚未就绪），daemon 自动重连自愈，不影响最终连通 |
| root | `/system/xbin/tclsu` 重启后仍可用，`id` 返回 uid=0 |
| 包级禁用 | `pm list -d` 20 个，与重启前一致 |
| 组件禁用 | 开机自启接收器 10 / 10 仍 `DISABLED`（复查 `scan_autostart.sh`）；酷喵 `disabledComponents` 20 个（19 保活 + `TotalActionReceiver`）、`ChannelService` 仍 enabled；极光 4 个全在禁用状态 |
| 默认桌面 | `/data/system/users/0/package-restrictions.xml` 的 `<preferred-activities>` 仍为 `app.orchard.tv.lite/.HomeActivity`；开机第一屏为 TCL `cyberui/.MainActivity`，按 HOME 进 Aerial Lite |
| 投屏组 | `com.dongle.server`、`com.tcl.airplay.sink`、`com.tcl.airplay.audioSink` 均保留且进程在跑 |
| 酷喵守护 | 开机后有 `com.cibn.tv` 进程（PID 2276），`am force-stop com.cibn.tv` 后 T+3/8/18 秒均 `GONE`，不复活 |
| 空闲内存 | 重启后稳定 `MemFree` 约 235MB（重启前 109MB、出厂基线 54MB） |

至此 `install-recovery.sh` 的真实 init 开机自启不再是「模拟验证」，全部禁用项与桌面设置均经真实重启确认持久化。

## 回滚总原则

- 包级/组件级禁用：`pm enable <包>` 或 `pm enable <包>/<组件>`，root 下执行，立即生效。
- 物理删 APK：`/sdcard/apk-backup/` 拷回 `/system/app/` + `chmod 644` + 重启。
- 卸载第三方包：本地 APK 在 `downloads/` 有留存，重新 `pm install` 即可。
- 默认桌面：再触发一次 HOME 选择器，选回 TCL cyberui + 「始终」。
