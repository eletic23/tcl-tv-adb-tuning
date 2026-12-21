# 自启治理：扫描、组件禁用、记录

## 扫描方法

根因是开机自启太多：1GB RAM 下开机 90 秒内启动 105 个进程，zygote 在开机 16 秒一次性孵化 33 个常驻（RSS>5MB），RSS 合计约 1GB。

两类证据交叉验证：

**1. 进程启动时刻**（root 下 `/proc/[0-9]*/stat` 字段22 starttime + `/proc/uptime` 算启动时刻）：
```bash
# 拉回本地分析
adb -s {电视} shell "for p in /proc/[0-9]*; do echo \$p \$(cat \$p/stat 2>/dev/null | cut -d' ' -f22) \$(cat \$p/cmdline 2>/dev/null | tr '\0' ' '); done" > proc_stat.txt
```

**2. BOOT_COMPLETED 接收器**（`dumpsys package` 抓）：
```bash
# 全机扫描声明开机自启权限的包
adb -s {电视} shell "dumpsys package 2>/dev/null | grep -i -E 'Package \[|RECEIVE_BOOT_COMPLETED' | grep -B1 'RECEIVE_BOOT_COMPLETED'"

# 查具体包注册的接收器
adb -s {电视} shell "dumpsys package <pkg> | grep -i -A4 'android.intent.action.BOOT_COMPLETED'"
```

注意：声明权限 ≠ 注册接收器 ≠ 实际自启。`com.iflytek.xiri.recorder.svc`、`com.iflytek.xiri2.hal`、`com.tcl.bi` 只声明权限未注册接收器，不用管。

## 禁用组件（保留应用本体）

```bash
printf 'pm disable com.ktcp.video/com.ktcp.msg.lib.BootCompletedReceiver\necho R=$?\nexit\n' \
  | timeout 60 adb -s {电视} shell tclsu
```

返回 `new state: disabled` 即成功。验证持久化：
```bash
# root 复制限制配置到可读位置
printf 'cp /data/system/users/0/package-restrictions.xml /sdcard/pr.xml\nchmod 644 /sdcard/pr.xml\nexit\n' | timeout 60 adb -s {电视} shell tclsu
adb -s {电视} shell "grep -oE '<pkg[^>]*name=\"[^\"]+\"[^>]*>|<disabled-components>' /sdcard/pr.xml | grep -A2 -B1 '<pkg>'"
```

## 实测 BOOT_COMPLETED 清单（2026-12-21）

声明权限的 21 个包，9 个已禁用。实际注册接收器且仍启用的 9 个：

**可禁用候选**：
1. `com.dongle.server/.BootReceiver` — dongle 服务，疑似投屏/无线显示相关（保守保留）
2. `com.tcl.xian.StartandroidService/.StartBroadcastReceiver` — 开机自启服务
3. `com.tcl.vod/.BootCompletedReceiver` — TCL 视频点播（另带 MtaPkgReceiver 统计）
4. `com.tcl.servicedetect/.broadcastreceiver.ServiceDetectReceiver` — 服务检测
5. `com.broadcom.bt.app.bt3d/.Bluetooth3DReceiver` — 蓝牙 3D 眼镜
6. `com.tcl.factory.view/.BootUpReceive` — 工程模式/工厂视图

**建议保留**：
- `com.tcl.airplay.sink` + `com.tcl.airplay.audioSink` — 投屏组
- `com.tcl.cyberui/.StartUpReceiver` — 桌面核心

**新装 TV 应用的自启**（装完必查）：
- 云视听极光 `com.ktcp.video` 注册 4 个：`com.ktcp.msg.lib.BootCompletedReceiver`、`com.tencent.qqlivetv.keeplive.receiver.BootReceiver`（保活）、`com.tencent.qqlivetv.android.recommendation.RecommendReceiver`（推荐）、`.receiver.AutoBootReceiver`
- CIBN酷喵 `com.cibn.tv` 注册 1 个：`com.yunos.tv.yingshi.boutique.boot.TotalActionReceiver`

## 决策原则

- 核对权限 + 接收器 + 实际进程三重证据，再决定禁用。
- `disable-user` 挡不住 system uid / persistent 进程，物理删 APK 才是断根（见 `packages.md`）。
- 禁用组件用 `pm disable 包/组件`，不影响应用正常打开。
- 禁用后必须重启验证——`disable-user` 不杀已运行进程。
- 投屏组默认不动，除非用户明确要求。
