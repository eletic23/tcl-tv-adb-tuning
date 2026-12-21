# 链路：拓扑、变化史、大文件传输

## 拓扑

```
电脑 (192.168.31.199 / ZT 192.168.168.2)
  │  ZT 互联网
手机 Mi14Pro (ZT 192.168.168.11 / wlan 192.168.10.x)
  │  局域网 + toybox nc 用户态中继
电视 (192.168.10.x:5555)
```

电脑 ping 不通电视（跨网段无路由），手机能 ping 通电视。手机无 root（`ip_forward=0`、无 `su`），做不了 iptables DNAT；toybox `nc -L -p -s` 可在用户态转发 TCP。

## 建立链路

```bash
# 1. 从手机"无线调试"页读当前端口（每次重开都变）
adb connect 192.168.168.11:{手机端口}

# 2. 手机起中继：把电视 5555 桥到 ZT 的 15556
adb -s 192.168.168.11:{手机端口} shell \
  "nc -L -p 15556 -s 192.168.168.11 nc {电视IP} 5555 >/dev/null 2>&1 &"

# 3. 电脑连中继
adb connect 192.168.168.11:15556

# 4. 验证
adb -s 192.168.168.11:15556 shell getprop ro.product.model
```

封装脚本：`scripts/tv_relay.sh start|status|stop`，支持 `PHONE_ADB_PORT` / `PHONE_ZT_IP` / `TV_IP` / `TV_ADB_PORT` / `RELAY_PORT` 环境变量覆盖。

## 端口与 IP 变化史（实测）

| 日期 | 手机 adb 端口 | 手机 wlan0 | 电视 |
|---|---|---|---|
| 12-19 | 41657 → 42453 | 192.168.10.5 | 192.168.10.6 |
| 12-20 | 37459 | 192.168.10.3 | 192.168.10.12 / .13（双 IP），.6 已关 |
| 12-21 | 34729 → 43897 | 192.168.10.5 | 192.168.10.6 |

结论：**每次都从手机截图读端口，从 adb 扫描确认电视 IP，禁止套旧值**。

## 断链排查顺序

1. 手机 `pidof nc` —— 中继进程丢失是最常见原因（手机重启/掉线后被清）。
2. 电脑 `ping 192.168.168.11` —— 间歇性不通可能是 ZT 抖动，等其恢复。
3. ZT 真实 CLI：`C:\ProgramData\ZeroTier\One\zerotier-one_x64.exe`（`zerotier-cli.bat` 是包装），`-q listnetworks` 看 status=OK、`-q listpeers` 看节点。ARP 表无 168.11 条目属正常（走虚拟网卡）。
4. 手机→电脑方向 ping 通但电脑→手机不通，是双向路由问题，不是 ZT 掉线。
5. 重建中继后 `adb disconnect 192.168.168.11:15556 && adb connect 192.168.168.11:15556`。

## 大文件送电视（HTTP 中继，比 adb push 快 10 倍）

电视 busybox wget 不支持 HTTPS，但能上网。手机同时通电脑 ZT 和电视局域网。

```bash
# 1. 电脑起 HTTP 服务
python -m http.server 18080 --bind 0.0.0.0

# 2. 手机开第二个 nc 中继（监听手机局域网 IP，转发到电脑 ZT）
adb -s {手机} shell "nc -L -p 18080 -s {手机局域网IP} nc 192.168.168.2 18080 >/dev/null 2>&1 &"

# 3. 电视侧下载（局域网段直连，~150KB/s）
adb -s 192.168.168.11:15556 shell "wget -O /sdcard/x.apk http://{手机局域网IP}:18080/x.apk"

# 4. 电视本地安装
adb -s 192.168.168.11:15556 shell "pm install -r /sdcard/x.apk"
```

坑：
- 用 `&` 在 adb shell 外起 wget，命令返回后进程被清理（只下到部分字节）；改用前台 adb shell + `run_in_background`。
- `adb push` 经中继只有 ~0.1MB/s（30MB 要 8 分钟），HTTP 中继 ~150KB/s 但走局域网段更快且稳定。实测差异看具体链路。
- 手机 `nc -z` 探测超时是 toybox 参数问题，不代表不通，直接开中继即可。
- 收尾：停 HTTP 服务、杀手机 18080 中继、保留主 15556 中继（杀进程时可能误伤，重连 `adb connect` 即可）。

## 扫端口踩坑

- toybox `xargs` 不支持 `-I{}`，改用 `for ... & wait` 并发。
- `host:version` 是发给电脑 adb server 的文本协议，别拿去测设备 adbd。

## Git Bash 路径转换

`adb pull /data/app/...` 会被 MSYS 转成 Windows 路径（报 `C:/Users/.../PortableGit/sdcard/...`），必须 `export MSYS_NO_PATHCONV=1`，或改用电视 shell 内操作绕开。
