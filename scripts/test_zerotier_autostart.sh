#!/usr/bin/env bash
# 用途：验证 install-recovery.sh（电视 ZeroTier 开机自启脚本）的静态契约
# 背景：TCL rtd299x_tv030 / Android 4.2.1，实测约束——无 nohup、busybox setsid 不支持 -f、
#       /dev/net/tun 重启后消失需重建、内核 tun 主次设备号 10:200、/system/bin/sh 是唯一 shell。
# 接缝：脚本文件的静态内容契约。能抓到「漏写 tun 重建 / 用了电视不支持的命令 / home 目录写错」；
#       漏掉「运行时权限、init 时序」——需重启电视实机验证。
# 运行：bash test_zerotier_autostart.sh [脚本路径]
#       默认路径为同目录 install-recovery.sh

set -uo pipefail

SCRIPT="${1:-$(dirname "$0")/install-recovery.sh}"

pass=0
fail=0

assert_contains() {
  local desc="$1" needle="$2"
  if grep -qF -- "$needle" "$SCRIPT" 2>/dev/null; then
    printf 'PASS  %s\n' "$desc"
    pass=$((pass + 1))
  else
    printf 'FAIL  %s  (缺少: %s)\n' "$desc" "$needle"
    fail=$((fail + 1))
  fi
}

assert_not_contains() {
  local desc="$1" needle="$2"
  # 只看非注释行：注释里提及命令名不该触发断言
  if grep -vE '^[[:space:]]*#' "$SCRIPT" 2>/dev/null | grep -qF -- "$needle"; then
    printf 'FAIL  %s  (不该出现: %s)\n' "$desc" "$needle"
    fail=$((fail + 1))
  else
    printf 'PASS  %s\n' "$desc"
    pass=$((pass + 1))
  fi
}

run_tests() {
  if [ ! -f "$SCRIPT" ]; then
    printf 'FAIL  脚本存在  (找不到 %s)\n' "$SCRIPT"
    fail=$((fail + 1))
    return
  fi
  printf 'PASS  脚本存在\n'
  pass=$((pass + 1))

  if bash -n "$SCRIPT" 2>/dev/null; then
    printf 'PASS  bash 语法检查\n'
    pass=$((pass + 1))
  else
    printf 'FAIL  bash 语法检查\n'
    fail=$((fail + 1))
  fi

  assert_contains 'shebang 用 Android shell' '#!/system/bin/sh'
  assert_contains '重建 tun 节点' 'mknod /dev/net/tun c 10 200'
  assert_contains 'tun 幂等检查' '/dev/net/tun'
  assert_contains '用 setsid 脱离终端' 'setsid'
  assert_contains '指定 home 目录' '/data/local/zerotier'
  assert_contains '日志重定向' 'ztd.log'
  assert_not_contains '不用 nohup（电视无此命令）' 'nohup'
  assert_not_contains '不用 setsid -f（busybox 不支持）' 'setsid -f'
}

run_tests

printf '\n结果: %d 通过, %d 失败\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
