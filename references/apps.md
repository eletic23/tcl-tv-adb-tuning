# 应用安装与桌面切换

## 选版（API17 兼容是硬约束）

老电视 Android 4.2.1 / API17，新版 TV 应用普遍要求 API19+，必须挑对版本。

验证 APK 的 minSdk：
- 解析二进制 AndroidManifest 时，中文包名要用 `data.decode('utf-16le')` 才能命中（UTF-8 正则找不到）。
- 安装前先查 minAPI，别推完 30MB 才发现版本不对。

已验证的兼容版本（2026-12）：

| 应用 | 包名 | 版本 | 来源 |
|---|---|---|---|
| 云视听小电视（B站TV） | `com.xiaodianshi.tv.yst` | v1.9.0.2（官方 latest，minAPI17） | `https://dl.hdslb.com/mobile/latest/android_tv_yst/iBiliTV-master.apk`（从 app.bilibili.com 页面抓 `data-type="TV"` 的 href） |
| CIBN酷喵 | `com.cibn.tv` | v14.0.1.3 | `http://app.znds.com/down/20260920/yk10013600_14.0.1.3_dangbei.apk`（需 Referer） |
| 云视听极光（腾讯极光TV） | `com.ktcp.video` | v20.6.0.1011 | `https://apps.dangbei.net/down/20261215/txsp16158_20.6.0.1011_dangbei.apk`（需 Referer） |
| 当贝市场极速版 | `com.dbappstore.lite` | v4.3.1 | `https://app.qingyingyong.net/down/20261217/dbscjsb_4.3.1_dangbei.apk`（需 Referer + UA，否则 HTTP 567） |
| Emby TV | `tv.emby.embyatv` | v1.1.76g / code 1176 | 2016 老版，免费只能浏览不能播（播放需 Premiere） |

下载站直链普遍要 `Referer: https://www.dangbei.com/` 或 `https://down.znds.com/` + 浏览器 UA，否则 403/567。

反面案例：
- Emby 官网 `app-google-release.apk` 是最新版需 Android 5+，文件名骗人。
- Aptoide TV minAPI17 但标注 Requires Android TV，国产 TCL 固件缺 Android TV 框架，装不上。
- 第三方下载站的 MD5 可能与官网不同（版本不同），以实际下载文件为准。

## 传输与安装

大文件走 HTTP 中继（见 `link.md`），小文件可 adb push。安装走电视 shell 内 `pm install -r`：

```bash
adb -s {电视} shell "pm install -r /sdcard/x.apk"
```

Git Bash 里 `adb install <本地路径>` 会被 MSYS 转成 Windows 路径（报 `C:/Users/.../sdcard/...`），改用电视 shell 内安装绕开。

安装失败 `INSTALL_FAILED_VERIFICATION_FAILURE`（framework 层校验，settings verifier 设 0 也没用）：root 下绕过——
```bash
printf 'mount -o remount,rw /system\ncp /sdcard/x.apk /system/app/X.apk\nchmod 644 /system/app/X.apk\nexit\n' | timeout 60 adb -s {电视} shell tclsu
# 重启让系统扫描注册
```
Aerial Lite 就是这样装成的系统包。

启动验证：
```bash
adb -s {电视} shell "monkey -p <pkg> -c android.intent.category.LAUNCHER 1"
adb -s {电视} shell "dumpsys activity activities | grep -i -m2 -E 'mResumedActivity|mFocusedActivity'"
```
注意 Android 4.2 的 `dumpsys window windows | grep mCurrentFocus` 可能返回 null，用 `dumpsys activity activities` 更准。

## 换桌面

候选桌面：
- **Aerial Lite** `app.orchard.tv.lite`（v2.33，GitHub releases 直链）—— Apple TV 风格，实测可用，`am start` 后焦点 HomeActivity 正常、无崩溃。
- CatLauncher —— 在 Android 4.2 上 UI 卡死、遥控失效，已弃用并物理删除。
- 完整版 Aerial Standard 需 Android 5+，本机装不上。

### 设为默认（不禁用原桌面）

Android 4.2 无 `cmd`、无 `pm set-home-activity`，官方教程不适用。可行方案：

```bash
adb -s {电视} shell "am start -a android.intent.action.MAIN -c android.intent.category.HOME"
```

弹出系统原生 ResolverActivity 桌面选择器，用户遥控选目标 + 「始终」。完全不碰原桌面。

持久化位置：`/data/system/users/0/package-restrictions.xml` 的 `<preferred-activities>` 段（不是 packages.xml）。重启后验证：开机第一屏仍进 `com.tcl.cyberui`（固件硬编码），但按 HOME 键进新桌面。Lite 版无桌面守护，接管不了开机第一屏。

### 遥控失效事故

禁用 `com.tcl.cyberui` 会导致桌面/遥控异常（com.tcl.tv 在跑但 UI 无响应）。恢复：`pm enable com.tcl.cyberui` + 重启。核心包永远别禁。

## 装完必做

新装 TV 应用查自启接收器并按需禁用（见 `autostart.md`）。
