#!/usr/bin/env bash
# 用途：验证 scan_autostart.sh 的解析函数接缝（dumpsys 文本 → 结构化列表）
# 背景：TV 自启治理需要解析 dumpsys package 全机/单包输出。电视无 sort，解析放电脑侧。
# 接缝：3 个纯函数——extract_declared_packages / extract_boot_receivers / extract_disabled_components。
#       能抓到「权限声明与接收器混淆、action 串台、禁用组件漏提」；设备交互与守护测试不测（有副作用）。
# 运行：bash test_scan_autostart.sh

set -uo pipefail

SCRIPT="$(dirname "$0")/scan_autostart.sh"

pass=0
fail=0

# 断言：函数 stdout 等于期望多行文本
assert_eq() {
  local desc="$1" expected="$2" actual="$3"
  if [ "$actual" = "$expected" ]; then
    printf 'PASS  %s\n' "$desc"
    pass=$((pass + 1))
  else
    printf 'FAIL  %s\n' "$desc"
    printf '      期望: %s\n' "$expected"
    printf '      实际: %s\n' "$actual"
    fail=$((fail + 1))
  fi
}

# fixture：全机 dumpsys package 片段（3 个包，2 个声明自启权限，1 个没有）
FIXTURE_DECLARED=$(cat <<'EOF'
Verifiers:
  Required: null (uid=-1)
  Permission [android.permission.RECEIVE_BOOT_COMPLETED] (4365bd58):
    perm=Permission{43662898 android.permission.RECEIVE_BOOT_COMPLETED}

  Package [com.ktcp.video] (1234a5b):
    requested permissions:
      android.permission.INTERNET
      android.permission.RECEIVE_BOOT_COMPLETED
    grantedPermissions:
      android.permission.RECEIVE_BOOT_COMPLETED

  Package [com.cibn.tv] (6789c2d):
    requested permissions:
      android.permission.RECEIVE_BOOT_COMPLETED

  Package [com.dbappstore.lite] (abcd111):
    requested permissions:
      android.permission.INTERNET
EOF
)

# fixture：单包 dumpsys，BOOT_COMPLETED 段有 4 个接收器，另有 CONNECTIVITY_CHANGE 段干扰
FIXTURE_RECEIVERS=$(cat <<'EOF'
  Receiver Resolver Table:
    Non-Data Actions:
      android.intent.action.BOOT_COMPLETED:
        437df468 com.ktcp.video/com.ktcp.msg.lib.BootCompletedReceiver filter 437df590
        437df700 com.ktcp.video/com.tencent.qqlivetv.keeplive.receiver.BootReceiver filter 437df848
        437e02b0 com.ktcp.video/com.tencent.qqlivetv.android.recommendation.RecommendReceiver filter 437e0408
        437e0558 com.ktcp.video/.receiver.AutoBootReceiver filter 437e0688
      QQLIVETV.OPEN.INTENT.VOD.OPEN_VIDEO:
        437dec10 com.ktcp.video/com.tencent.qqlivetv.model.open.OpenBroadcastReceiver filter 437ded58

Registered ContentProviders:
  com.tcl.xian.StartandroidService/.MyContentProvider:
    Provider{436490e0 com.tcl.xian.StartandroidService.MyContentProvider}
EOF
)

# fixture：禁用组件段 + 已启用段
FIXTURE_DISABLED=$(cat <<'EOF'
    User 0:  installed=true stopped=false notLaunched=false enabled=0
      disabledComponents:
      com.ktcp.msg.lib.BootCompletedReceiver
      com.ktcp.video.receiver.AutoBootReceiver
      com.yunos.tv.yingshi.boutique.boot.TotalActionReceiver
    grantedPermissions:
      android.permission.READ_EXTERNAL_STORAGE

    enabledComponents:
      com.ktcp.video/com.ktcp.ui.MainActivity
EOF
)

run_tests() {
  if [ ! -f "$SCRIPT" ]; then
    printf 'FAIL  脚本存在 (找不到 %s)\n' "$SCRIPT"
    printf '\n结果: 0 通过, 1 失败\n'
    exit 1
  fi
  # shellcheck source=scan_autostart.sh
  source "$SCRIPT"

  local got
  got=$(printf '%s\n' "$FIXTURE_DECLARED" | extract_declared_packages)
  assert_eq '提取声明自启权限的包（跳过未声明的）' \
    'com.ktcp.video
com.cibn.tv' "$got"

  got=$(printf '%s\n' "$FIXTURE_RECEIVERS" | extract_boot_receivers)
  assert_eq '提取 BOOT_COMPLETED 接收器（排除 CONNECTIVITY_CHANGE）' \
    'com.ktcp.video/com.ktcp.msg.lib.BootCompletedReceiver
com.ktcp.video/com.tencent.qqlivetv.keeplive.receiver.BootReceiver
com.ktcp.video/com.tencent.qqlivetv.android.recommendation.RecommendReceiver
com.ktcp.video/.receiver.AutoBootReceiver' "$got"

  got=$(printf '%s\n' "$FIXTURE_DISABLED" | extract_disabled_components)
  assert_eq '提取禁用组件（相对类名，排除 enabledComponents）' \
    'com.ktcp.msg.lib.BootCompletedReceiver
com.ktcp.video.receiver.AutoBootReceiver
com.yunos.tv.yingshi.boutique.boot.TotalActionReceiver' "$got"

  # 全机 dumpsys 输出带 CRLF（单包查询没有），行尾 \r 不能破坏权限行匹配
  local crlf_fixture
  crlf_fixture=$(printf '  Package [com.ktcp.video] (123):\r\n      android.permission.RECEIVE_BOOT_COMPLETED\r\n')
  got=$(printf '%s\n' "$crlf_fixture" | extract_declared_packages)
  assert_eq 'CRLF 行尾仍能提取（全机输出带 \\r）' 'com.ktcp.video' "$got"

  # ps 行提取：toybox ps 列 USER PID PPID VSIZE RSS ...，PID 必须是第 2 列不是 PPID
  local ps_fixture
  ps_fixture='u0_a56    8945  807   1071744 122584 ffffffff 00000000 S com.cibn.tv'
  got=$(printf '%s\n' "$ps_fixture" | extract_ps_row com.cibn.tv)
  assert_eq 'ps 提取 PID 用第2列、RSS 用第5列' 'com.cibn.tv PID=8945 RSS=122584KB' "$got"

  got=$(printf '' | extract_declared_packages)
  assert_eq '空输入返回空结果' '' "$got"

  printf '\n结果: %d 通过, %d 失败\n' "$pass" "$fail"
  [ "$fail" -eq 0 ]
}

run_tests
