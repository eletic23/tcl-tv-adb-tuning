#!/system/bin/sh
# 用途：电视开机自启 ZeroTier daemon（通过 Android 4.2 的 flash_recovery init 钩子）
# 背景：TCL rtd299x_tv030 / Android 4.2.1。/init.rc 有 service flash_recovery
#       /system/etc/install-recovery.sh，开机自动执行。ZeroTier 用官方 armhf 静态二进制
#       （/data/local/zerotier/zerotier-one），非 APK，无桌面图标、默认不自启。
#       重启后 /dev/net/tun 节点消失，需重建；daemon 必须 setsid 脱离终端，否则被 SIGHUP 杀掉。
# 环境：Android 4.2.1 / busybox setsid（不支持 -f）/ 无 nohup / root 执行。
# 部署：root 下 remount /system，cp 到 /system/etc/install-recovery.sh，chmod 755，验证后重启。
# 回滚：删除 /system/etc/install-recovery.sh，重启。
# 注意：以 root 身份被 init 执行，无需 tclsu。daemon 加入的网络在 /data/local/zerotier/networks.d/。

ZT_HOME=/data/local/zerotier
ZT_BIN="$ZT_HOME/zerotier-one"

# 等 /data 挂载完成（init 早期执行，/data 可能还没就绪）
sleep 15

# 二进制不存在则退出，避免死循环重启
if [ ! -x "$ZT_BIN" ]; then
    echo "zerotier-one not found, skip" > "$ZT_HOME/ztd.log"
    exit 0
fi

# 重建 tun 节点（内核已注册 200 tun，重启后节点丢失）
mkdir -p /dev/net
if [ ! -e /dev/net/tun ]; then
    mknod /dev/net/tun c 10 200
    chmod 666 /dev/net/tun
fi

# setsid 脱离终端启动，避免 init 会话结束时被 SIGHUP 杀掉
setsid "$ZT_BIN" "$ZT_HOME" > "$ZT_HOME/ztd.log" 2>&1 < /dev/null

exit 0
