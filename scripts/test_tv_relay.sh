#!/usr/bin/env bash
# test_tv_relay.sh — tv_relay.sh 的接缝测试（TDD 红-绿）
# 接缝1: 命令生成函数 relay_cmd / tv_connect_target / phone_addr
# 接缝2: 状态判定函数 is_device_connected
# 测试 source 被测脚本，断言纯函数输出与退出码，不碰真实设备。

set -u
SRC="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/tv_relay.sh"

assert_eq() {
  local name="$1" expected="$2" actual="$3"
  if [ "$expected" = "$actual" ]; then
    echo "PASS: $name"
  else
    echo "FAIL: $name | expected=[$expected] actual=[$actual]"
    FAILURES=$((FAILURES + 1))
  fi
}

FAILURES=0
[ -f "$SRC" ] || { echo "FAIL: 被测脚本不存在 $SRC"; exit 1; }
source "$SRC"

# --- 接缝1: 命令生成 ---
assert_eq "relay_cmd 指向正确 nc 命令" \
  "nc -L -p 15555 -s 192.168.168.11 nc 192.168.10.6 5555" \
  "$(relay_cmd)"

assert_eq "tv_connect_target 用手机 ZT 地址+中继端口" \
  "192.168.168.11:15555" \
  "$(tv_connect_target)"

assert_eq "phone_addr 为原始 adb 连接地址（默认端口）" \
  "192.168.168.11:41657" \
  "$(phone_addr)"

# 端口默认值来自脚本内 PHONE_ADB_PORT 变量；环境变量覆盖属于脚本启动契约，
# 用子进程 source 模拟"脚本启动时带环境变量"，避免 bash 前缀赋值对函数的假象。
assert_eq "端口可被环境变量覆盖（手机重启换端口 42453）" \
  "192.168.168.11:42453" \
  "$(PHONE_ADB_PORT=42453 bash -c "source \"$SRC\"; phone_addr")"

# --- 接缝2: 状态判定 ---
assert_eq "is_device_connected: device 行返回0" "0" \
  "$(is_device_connected '192.168.168.11:15555' $'192.168.168.11:15555\tdevice' >/dev/null 2>&1; echo $?)"

assert_eq "is_device_connected: offline 行返回1" "1" \
  "$(is_device_connected '192.168.168.11:15555' $'192.168.168.11:15555\toffline' >/dev/null 2>&1; echo $?)"

assert_eq "is_device_connected: 其它设备行返回1" "1" \
  "$(is_device_connected '192.168.168.11:15555' $'192.168.168.11:41657\tdevice' >/dev/null 2>&1; echo $?)"

assert_eq "is_device_connected: 空输入返回1" "1" \
  "$(is_device_connected '192.168.168.11:15555' '' >/dev/null 2>&1; echo $?)"

if [ "$FAILURES" -eq 0 ]; then
  echo "ALL PASS"
  exit 0
else
  echo "$FAILURES FAILED"
  exit 1
fi
