# 包管理：清单、档位、物理删除、回滚

## 盘点

```bash
# 系统包 / 第三方包
adb -s {电视} shell "pm list packages -s"
adb -s {电视} shell "pm list packages -3"

# 已禁用包
adb -s {电视} shell "pm list packages -d"

# 包是否启用（enabled=1/0）
adb -s {电视} shell "dumpsys package <pkg> | grep enabled"

# 路径区分
# /data/app = 第三方包，可 pm uninstall -k
# /system/app = 系统包，root 下可禁用或物理删
```

## 禁用档位（先 disable-user，确认稳定再删）

核心原则：**先给用户带编号的清单，用户选数字后再动手**。清单每项标注：包名、路径（系统/第三方）、功能、回滚方式。

档位划分参考：

- **A 档（纯广告/遥测，可禁）**：`com.tcl.adservice`、`com.tcl.usagestats`、`com.golive.advert`、`com.tcl.sticker`、`com.tcl.showmessage`、`com.android.tcl.messagebox`、`com.tcl.bi`
- **B 档（影响功能，需确认）**：应用市场、多屏互动、AirPlay、Widi、浏览器、点播、游戏、语音、OTA、第三方内容应用
- **C 档（勿动）**：`com.tcl.cyberui`（桌面）、`com.tcl.tv`、`com.tcl.tvos.*`、`com.tcl.settings`、`com.android.*`
- **投屏组（默认保留）**：`com.tcl.airplay.sink`、`com.tcl.airplay.audioSink`、`com.dongle.server`

实测累计禁用约 26 个包（root 下 `pm disable-user`）。禁用状态重启后持久。

## 禁用命令

```bash
# 禁用整个包（可 pm enable 回滚）
printf 'pm disable-user <pkg>\necho R=$?\nexit\n' | timeout 60 adb -s {电视} shell tclsu

# 只禁用组件（保留应用本体可用）
printf 'pm disable <pkg>/<组件名>\necho R=$?\nexit\n' | timeout 60 adb -s {电视} shell tclsu
```

批量：多条命令逐行写进同一个 `printf`，末尾 `echo DONE_DISABLE` + `exit`。每条命令后跟 `echo R=$?` 记录结果。

回滚：`pm enable <pkg>` 或 `pm enable <pkg>/<组件>`。

## 物理删 APK（断 persistent 自启根）

`disable-user` 对 system uid / persistent 进程无效——`kill -9` 后仍被守护拉起（实测 xiri2.system / voicemanager / itvs / tlrclient / mtkVersionUpdate / showcome 六个）。必须物理删 APK。

标准流程（每个 APK 都走一遍）：
```bash
printf 'mount -o remount,rw /system\nmkdir -p /sdcard/apk-backup\nexit\n' | timeout 30 adb -s {电视} shell tclsu

printf 'cp /system/app/X.apk /sdcard/apk-backup/\nexit\n' | timeout 60 adb -s {电视} shell tclsu
printf 'cmp /system/app/X.apk /sdcard/apk-backup/X.apk && echo SAME\nexit\n' | timeout 30 adb -s {电视} shell tclsu
printf 'rm -f /system/app/X.apk && echo DELETED\nexit\n' | timeout 30 adb -s {电视} shell tclsu
```

- 电视无 `md5sum`，用 `cmp` 逐字节校验。
- 备份累计留档在 `/sdcard/apk-backup/`（实测累计 9 个 APK），不要清。
- 回滚：拷回 `/system/app` + `chmod 644` + 重启。

实测物理删除清单（6 个自启根 + 3 个桌面应用）：
- `SystemXiri_rt95sign`、`VoiceManager_RT95`、`IflytekTVService`、`IflytekTlrService`、`versionUpdate`、`Showcome`
- `CatLauncher`（com.jacky.launcher）、`TCL_ALL_Rainbow`（com.rainbowex）、`WeChat_TV`（com.tcl.weixin）

## 名称→包名映射

用焦点监控最快（用户逐个打开应用，每 2 秒抓焦点）：
```bash
adb -s {电视} shell "dumpsys window windows 2>/dev/null | grep -i -m1 mCurrentFocus"
```
比拉 APK 扫中文字符串快得多（adb pull 老电视只有 0.0MB/s，一个 APK 65 秒）。

## 验收

重启后复查：禁用包仍 disabled、物理删的进程不再出现、包计数符合预期、`MemFree` 变化。实测空闲内存从 54MB → 404MB。
