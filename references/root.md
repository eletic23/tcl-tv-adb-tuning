# root：tclsu 后门

## 后门位置

`/system/xbin/tclsu`，`-rwsr-sr-x root root`，setuid 提权程序。TCL 2016 年 rtd299x_tv030 固件内置。

案例来源：rocka.me《揭秘太差了智障电视》同型号 rtd299x_tv030 + CN-SEC 智能电视漏洞挖掘 + 论坛帖子，均证实 TCL 藏 tclsu 提权后门。

## 调用方式（关键坑）

```bash
# 正确：printf 逐行喂，timeout 包住，末尾 exit
printf 'id\n' | timeout 30 adb -s {电视} shell tclsu
printf 'pm disable-user com.tcl.adservice\necho R=$?\nexit\n' | timeout 60 adb -s {电视} shell tclsu
```

失败方式：
- `tclsu -c '复合命令'` → `exec failed ... No such file or directory`（该 su 不支持 -c 带空格串）。
- `tclsu id` 直接进交互 shell 卡住。
- root prompt 会停在末尾等输入，所以管道末尾要加 `exit` 或用 `timeout` 包住。

批量命令模板：
```bash
printf 'pm disable com.ktcp.video/.receiver.AutoBootReceiver\necho R=$?\nexit\n' \
  | timeout 60 adb -s {电视} shell tclsu
```
返回含 `new state: disabled` 即成功。

## 验证

```bash
printf 'id\n' | adb -s {电视} shell tclsu
# uid=0(root) gid=0(root) groups=...
```

root 下 `pm disable-user` 成功（shell 下被 Killed 的现在正常），`pm list packages -d` 可见禁用包。

## /system 挂载

- `/system` 每次重启回 ro，改系统分区前先 `mount -o remount,rw /system`。
- 物理删 APK 的标准流程见 `packages.md`。
- 重启后 tclsu 仍在，`uid=0` 正常，ADB 链路无需手动恢复。

## 无 root 时的替代（效果有限）

shell 下（uid=2000）做不到的：
- `pm disable-user` / `pm disable` 系统包 → SecurityException, uid 2000→10060，进程 Killed 137。
- `pm uninstall -k` 系统包 → Failure（/system/app 只读）。
- `pm hide` / `appops` / `cmd package suspend` → 命令不存在（Android 4.2 未引入）。
- 本机 `pm` 无 `--user` 参数（Unknown option），别照抄新版教程。

shell 下能做的（settings 持久，重启不丢）：
```bash
settings put secure screensaver_enabled 0
settings put global send_action_app_error 0
settings put global window_animation_scale 0.5
settings put global transition_animation_scale 0.5
settings put global animator_duration_scale 0.5
```
`am force-stop` / `pm clear` 是临时的，常驻服务会被系统重新拉起。

## 警告

root 后别乱删核心包（cyberui / settings / tv / systemui2 / tvos 系列）。优先 `pm disable-user`（可回滚），确认稳定再考虑删 APK。
