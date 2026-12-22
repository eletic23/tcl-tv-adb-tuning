# TV 应用禁用组件清单（真机实测）

**这是本仓库最有复用价值的一页。**

网上能找到的组件禁用清单几乎全是手机 App——写轮眼（My Android Tools）的 LetITFly 规则库里，主流是 QQ、微信、UC、淘宝、B站手机版；TV 版只有零星几条（斗鱼 TV `tv.douyu` 服务全禁、B站保留 `IjkMediaPlayerService`/`VideoDownloadService`）。酷喵、极光这类国产 TV 应用塞的阿里/腾讯系保活组件，没有公开现成清单可抄。

下面的清单全部从 `dumpsys package` 实测挖出、逐组件验证过：**禁用后强停不再复活，应用仍能正常打开看片**。

> **版本强绑定**：清单对应 `com.cibn.tv` v14.0.1.3、`com.ktcp.video` v20.7.0.1009、Android 4.2.1。应用升级后组件名可能变，且**升级会把已禁组件重置为 enabled**（实测极光 v20.6→20.7 后 `AutoBootReceiver` 复活），用前先用文末方法重新核对，不要盲抄。

## 一、CIBN 酷喵 `com.cibn.tv` v14.0.1.3

**问题现象**：打开后退出，进程常驻 70–190MB。`am force-stop com.cibn.tv` 后 3/6/10 秒反复复活（PID 22406→27851→28019→28128）。

**根因**：应用自带守护服务 `daemon.AliveService` + 阿里系 SDK 互拉。只禁第三方 SDK 无效，必须连应用自己的守护一起禁。

### 第一批 10 个（阿里推送/埋点，禁完仍复活）

| 组件 | 职责 |
|---|---|
| `com.taobao.accs.ServiceReceiver` | 淘宝 ACC 推送通道接收器 |
| `com.taobao.agoo.AgooCommondReceiver` | 阿里 Agoo 推送接收器 |
| `com.taobao.accs.ChannelService` | ACC 通道服务（**实测仍 enabled，本条未生效**） |
| `com.taobao.tao.powermsg.PowerMsgReceiver` | 系统消息接收器 |
| `com.alibaba.analytics.AnalyticsService` | 阿里埋点统计 |
| `org.android.agoo.accs.AgooService` | Agoo 推送服务 |
| `com.taobao.accs.data.MsgDistributeService` | 推送消息分发 |
| `com.taobao.orange.service.OrangeApiService` | 橙子（阿里活动/运营）服务 |
| `com.taobao.orange.accssupport.OrangeAccsService` | 橙子推送支撑 |
| `com.taobao.agoo.TaobaoMessageIntentReceiverService` | 消息意图接收 |

这一批禁完强停仍复活，说明不是根因，但断掉了推送和埋点。

### 第二批 10 个（守护/保活，禁完断根）

| 组件 | 职责 |
|---|---|
| `com.cibn.tv.daemon.AliveService` | **元凶**，酷喵自己的保活守护 |
| `com.aliott.agileplugin.dynamic.component.Dynamic00000Service` | 阿里动态插件服务 |
| `mtopsdk.xstate.XStateService` | 阿里百川 XState 状态上报 |
| `anetwork.channel.aidl.NetworkService` | 网络通道 AIDL 服务 |
| `com.yunos.tv.yingshi.boutique.bundle.inavAd.dau.agoo.UserSignInOutReceiver` | 登录状态广播接收器 |
| `com.youku.tv.nma.NmaReceiver` | 优酷推送接收器 |
| `com.youku.tv.threadhook.ThreadHookerService` | 优酷线程钩子服务 |
| `com.aliott.p2p.RemoteBackgroundService` | P2P 后台服务 |
| `com.aliott.p2p.RemoteP2pService` | P2P 远端服务 |
| `com.aliott.m3u8Proxy.p2pvideocache.BackgroundProxyService` | m3u8 缓存代理 |

**验证结果**：第二批禁用后强停，8 秒、18 秒复查进程均 `GONE`，不再复活。重新启动酷喵焦点正常在 `HomeActivity`，看片功能未受影响。

**未禁成**：`com.youku.ott.remotelog.service.AssistantService` 路径写错，未生效。

**开机自启接收器**：`com.yunos.tv.yingshi.boutique.boot.TotalActionReceiver`（BOOT_COMPLETED），已在开机自启节禁用，只管开机那一下，与运行时保活是两套机制。

**实测 disabled 总数**：19 个（上表 20 行中 `ChannelService` 仍 enabled）+ 开机自启 1 个 = 20 个。

## 二、云视听极光 `com.ktcp.video` v20.7.0.1009

注册 4 个 BOOT_COMPLETED 接收器，全部禁用，不影响应用正常打开：

| 组件 | 职责 |
|---|---|
| `com.ktcp.msg.lib.BootCompletedReceiver` | 开机自启 |
| `com.tencent.qqlivetv.keeplive.receiver.BootReceiver` | 保活 |
| `com.tencent.qqlivetv.android.recommendation.RecommendReceiver` | 推荐位 |
| `.receiver.AutoBootReceiver` | 自启 |

⚠️ **升级实测**：v20.6.0.1011 → v20.7.0.1009 应用内更新后，仅 `AutoBootReceiver` 被重置为 enabled（另 3 个保持 disabled）。重新 `pm disable` 后复查 4 个全 disabled。`AutoBootReceiver` 还监听 `CONNECTIVITY_CHANGE`（网络变化触发），务必确认它是 disabled。关掉极光后进程无守护复活（不同于酷喵）。

## 三、系统开机自启组件（TCL `rtd299x_tv030`）

Root 下 `pm disable 包/组件`，只禁接收器，应用本体可用。

| 包 | 组件 | 职责 |
|---|---|---|
| `com.tcl.xian.StartandroidService` | `.StartBroadcastReceiver` | 开机自启服务 |
| `com.tcl.vod` | `.BootCompletedReceiver` | TCL 视频点播自启 |
| `com.tcl.vod` | `com.tencent.ktsdk.report.MtaPkgReceiver` | 腾讯 MTA 上报，开机拉起 `MtaReportService`，实测是 36MB 常驻进程的真正根因 |
| `com.tcl.servicedetect` | `.broadcastreceiver.ServiceDetectReceiver` | 服务检测 |
| `com.broadcom.bt.app.bt3d` | `.Bluetooth3DReceiver` | 蓝牙 3D 眼镜 |
| `com.tcl.factory.view` | `.BootUpReceive` | 工程模式 |
| `com.ktcp.video` | 上节 4 个 | 腾讯极光自启 |
| `com.cibn.tv` | `.boot.TotalActionReceiver` | 酷喵自启 |

**保留未禁**：
- `com.dongle.server/.BootReceiver` — 疑似投屏/无线显示相关，按「投屏不动」要求保留
- `com.tcl.airplay.sink` + `com.tcl.airplay.audioSink` — 投屏组
- `com.tcl.cyberui/.StartUpReceiver` — 桌面核心，禁用会导致遥控异常

### 动手前先判「系统中枢」还是「普通常驻」（12-22 实测）

同样占内存，处理方式完全不同。先查三项再决定：

1. `dumpsys package <包>` 看 `userId` / `sharedUser` / `pkgFlags`：`userId=1000` + `sharedUser=android.uid.system` 是系统身份，再查是否持有 `com.tcl.ShortcutKey`、`INJECT_EVENTS`、`MANAGE_APP_TOKENS` 等按键/窗口权限。
2. `dumpsys activity services <包>` 看**具体是哪个 Service 撑起进程**，`ServiceRecord` 的 `processName` 和 `createTime` 能定位常驻根因。
3. `dumpsys package` 全机 BOOT_COMPLETED 段核对**同一包内有几个接收器**，别禁一个就以为断了自启。

| 包 | 内存 | 判定 | 处理 |
|---|---|---|---|
| `com.tcl.vod` | 36MB | `u0_a21` 普通 uid、无 sharedUser/依赖；真凶是 `MtaPkgReceiver` → `MtaReportService` | 禁单个接收器 + force-stop，进程不复活 |
| `com.tcl.cyberui` | 104MB（2 进程） | `uid=1000 / android.uid.system`，持快捷键与事件注入权限，`.StartUpReceiver` 管 `BOOT_P0`/`BOOT_COMPLETED`/`STR_RESUME_COMPLETED` 等 6 个广播 | 系统按键+桌面+唤醒中枢，**保持不动**；整包禁用必致遥控失效 |

## 四、没有现成清单时，怎么自己挖

这套方法适用于任何 TV 应用——这才是清单之外真正可复用的部分。

**1. 找出保活组件**（`dumpsys` 拉回本地排序，电视没有 `sort`）：

```bash
adb -s {电视} shell "dumpsys activity services 2>/dev/null" \
  | grep -oE 'com\.包名/[A-Za-z0-9_.]+' | sort -u

adb -s {电视} shell "dumpsys package com.包名 2>/dev/null" \
  | grep -oE 'com\.包名/[A-Za-z0-9_.]+' | sort -u
```

**2. 关键词判定**（网友规则库 + 本次实测归纳）：

| 关键词 | 判定 | 例子 |
|---|---|---|
| `push` / `accs` / `agoo` / `nma` | 推送通道，可禁 | `AgooCommondReceiver`、`NmaReceiver` |
| `analytics` / `report` / `statistic` / `XState` | 埋点上报，可禁 | `AnalyticsService`、`XStateService` |
| `daemon` / `Alive` / `keepalive` / `Live` | 保活守护，可禁 | `AliveService` |
| `update` / `Upgrade` | 升级服务，可禁但会失去自动更新 | `FirmwareDownloadService` |
| `ad` / `orange` / `promotion` | 广告运营，可禁 | `OrangeApiService` |
| `Player` / `Download` / `Play` | 核心播放下载，**保留** | `IjkMediaPlayerService`、`VideoDownloadService` |
| `DLNA` / `Cast` / `Airplay` | 投屏相关，**保留** | `ControlService` |

**3. 逐组件禁用并验证**：

```bash
# root 下逐行喂命令，末尾 exit 让 shell 正常退出
printf 'pm disable com.包名/组件名\necho R=$?\nexit\n' \
  | timeout 60 adb -s {电视} shell tclsu

# 强停后观察是否复活——这是判断保活有没有断干净的唯一标准
adb -s {电视} shell "am force-stop com.包名"
sleep 8
adb -s {电视} shell "ps | grep -i 包名 | grep -v grep || echo GONE"
```

`GONE` 才说明断根。复活就继续挖漏网的守护服务，重复第 1–3 步。

**4. 验证持久化**：确认 `/data/system/users/0/package-restrictions.xml` 写入 `<disabled-components>`，重启后复查。

## 五、回滚

```bash
# root 下恢复单个组件
printf 'pm enable com.包名/组件名\nexit\n' | adb -s {电视} shell tclsu

# 应用更新后组件被重新启用，重新跑一遍禁用即可
```

## 边界

- 清单只针对上表标注的版本。别的品牌、别的 Android 版本、应用升级后，组件名和数量都可能变，先用第四节方法核对。
- 禁用组件不影响应用本体，但会失去推送、自动更新、部分埋点功能。
- 投屏组和桌面核心不要动。
- 仅用于自有设备。
