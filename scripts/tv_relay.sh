#!/usr/bin/env bash
# ============================================================================
# tv_relay.sh — 经手机 ZeroTier 中继，让电脑 adb 连上局域网 TCL 电视
# ----------------------------------------------------------------------------
# 用途：电脑(192.168.31.x / ZT .2) 跨网段连电视(192.168.10.6:5555)。
#       电脑直连不通电视，手机(ZT .11 / wlan 192.168.10.5) 同时在两个网段，
#       用手机上的 toybox nc 把电视 5555 桥接到 ZT 地址的 15555，电脑再连。
# 背景：2026-12-19 实测打通。手机无 root，靠 nc -L 用户态中继，可回滚。
# 运行环境：Windows + Git Bash；adb=C:/tools/platform-tools/adb.exe (1.0.41)
# 用法：
#   bash tv_relay.sh start   # 建中继 + 连手机 + 连电视 + 验证
#   bash tv_relay.sh status  # 查看手机/电视/中继状态
#   bash tv_relay.sh stop    # 断电视 + 断手机 + 停中继
# 配置（环境变量覆盖，手机重启后无线调试端口会变）：
#   PHONE_ADB_PORT=42453 bash tv_relay.sh start   # 端口从手机"无线调试"页读取
#   还可覆盖 PHONE_ZT_IP / TV_IP / TV_ADB_PORT / RELAY_PORT
# 注意：中继随手机 nc 进程存活，手机重启/断线后需重跑 start。
# ============================================================================

set -u

ADB="${ADB:-C:/tools/platform-tools/adb.exe}"
PHONE_ZT_IP="${PHONE_ZT_IP:-192.168.168.11}"
# 端口默认 41657；手机重启/重开无线调试端口会变，用环境变量覆盖：
#   PHONE_ADB_PORT=42453 bash tv_relay.sh start
PHONE_ADB_PORT="${PHONE_ADB_PORT:-41657}"
TV_IP="${TV_IP:-192.168.10.6}"
TV_ADB_PORT="${TV_ADB_PORT:-5555}"
RELAY_PORT="${RELAY_PORT:-15555}"

# ---------- 接缝1：命令生成（纯函数，可测） ----------
phone_addr() { echo "${PHONE_ZT_IP}:${PHONE_ADB_PORT}"; }
tv_connect_target() { echo "${PHONE_ZT_IP}:${RELAY_PORT}"; }
relay_cmd() {
  echo "nc -L -p ${RELAY_PORT} -s ${PHONE_ZT_IP} nc ${TV_IP} ${TV_ADB_PORT}"
}

# ---------- 接缝2：状态判定（纯函数，可测） ----------
# 参数: $1=期望地址, $2=adb devices 的一行输出
# 仅当该行形如 "<addr>\tdevice" 且地址匹配 $1 时返回0
is_device_connected() {
  local want="$1" line="${2:-}"
  case "$line" in
    "${want}"$'\t'"device"|"${want} device") return 0 ;;
    *) return 1 ;;
  esac
}

# 被 source 时不执行主逻辑（测试需要）
if [[ "${BASH_SOURCE[0]}" != "$0" ]]; then
  return 0 2>/dev/null || exit 0
fi

# 主逻辑才启用严格模式（避免 source 时 set -e 误伤测试断言）
set -eo pipefail

PHONE_ADDR="$(phone_addr)"
TV_TARGET="$(tv_connect_target)"

# ---------- 粘合逻辑：真实设备操作 ----------
cmd_start() {
  echo "[1/4] 连接手机 ${PHONE_ADDR}"
  "$ADB" connect "$PHONE_ADDR" || { echo "连手机失败"; return 1; }
  echo "[2/4] 启动手机中继 ${RELAY_PORT} -> ${TV_IP}:${TV_ADB_PORT}"
  "$ADB" -s "$PHONE_ADDR" shell "$(relay_cmd) >/dev/null 2>&1 & echo relay_pid=\$!"
  sleep 1
  echo "[3/4] 电脑连接电视 ${TV_TARGET}"
  "$ADB" connect "$TV_TARGET" || { echo "连电视失败"; return 1; }
  echo "[4/4] 验证设备身份"
  "$ADB" -s "$TV_TARGET" shell "getprop ro.product.model; getprop ro.build.version.release"
  echo "完成：电视地址 ${TV_TARGET}"
}

cmd_status() {
  echo "=== 手机 ${PHONE_ADDR} ==="
  "$ADB" devices | grep -F "$PHONE_ADDR" || echo "  未连接"
  echo "=== 电视 ${TV_TARGET} ==="
  "$ADB" devices | grep -F "$TV_TARGET" || echo "  未连接"
  echo "=== 中继进程 (nc pids) ==="
  "$ADB" -s "$PHONE_ADDR" shell "pidof nc 2>/dev/null || echo none"
}

cmd_stop() {
  echo "[1/3] 断开电视 ${TV_TARGET}"
  "$ADB" disconnect "$TV_TARGET"
  echo "[2/3] 停止手机中继"
  "$ADB" -s "$PHONE_ADDR" shell "pkill -f 'nc -L -p ${RELAY_PORT}' 2>/dev/null; echo stopped" 2>/dev/null || echo "  无中继进程"
  echo "[3/3] 断开手机 ${PHONE_ADDR}"
  "$ADB" disconnect "$PHONE_ADDR"
  echo "完成"
}

case "${1:-}" in
  start)   cmd_start ;;
  status)  cmd_status ;;
  stop)    cmd_stop ;;
  *) echo "用法: bash $0 {start|status|stop}"; exit 2 ;;
esac
