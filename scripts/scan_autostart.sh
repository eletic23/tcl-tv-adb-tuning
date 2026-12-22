#!/usr/bin/env bash
# 用途：一键扫描 Android 电视的自启组件，输出「声明权限 → 注册接收器 → 禁用状态 → RSS」报告
# 背景：TCL rtd299x_tv030 / Android 4.2.1，无 sort/md5sum，解析放电脑侧。
#       原先靠手敲 dumpsys + grep 逐包查，本脚本把流程封装，并保留守护复活测试入口。
# 环境：Windows Git Bash + adb；设备地址用位置参数或 DEVICE 环境变量覆盖。
# 用法：
#   bash scan_autostart.sh [设备地址]           # 扫描并输出报告
#   bash scan_autostart.sh [设备地址] --revival # 附加守护复活测试（force-stop 后观察，有副作用）
#   DEVICE=192.168.168.10:5555 bash scan_autostart.sh
# 作为库：source 后可直接调用 extract_declared_packages / extract_boot_receivers / extract_disabled_components。
# 注意：守护测试会 force-stop 应用，用户正在看片时不要跑。

set -uo pipefail

# ---------- 纯解析函数（接缝，stdin → stdout） ----------

# 全机 dumpsys package 文本 → 声明 RECEIVE_BOOT_COMPLETED 权限的包名（保序去重）
extract_declared_packages() {
  awk '
    { sub(/\r$/, "") }
    /^[[:space:]]*Package \[/ {
      match($0, /Package \[[^]]+\]/)
      pkg = substr($0, RSTART + 9, RLENGTH - 10)
    }
    /^[[:space:]]+android\.permission\.RECEIVE_BOOT_COMPLETED$/ && pkg != "" && !seen[pkg]++ { print pkg }
  '
}

# 单包 dumpsys 文本 → BOOT_COMPLETED action 下注册的组件全名（排除其他 action）
extract_boot_receivers() {
  awk '
    { sub(/\r$/, "") }
    /BOOT_COMPLETED:/ { inb = 1; next }
    # 空行或缩进回退到节标题级别（≤6 空格）视为 block 结束
    inb && /^[[:space:]]*$/ { inb = 0; next }
    inb && /^[[:space:]]{1,6}[^[:space:]]/ { inb = 0 }
    inb {
      # 真实行格式：436318e8 com.pkg/.Receiver filter xxxx —— 取含 / 的字段
      n = split($0, a, /[[:space:]]+/)
      for (i = 1; i <= n; i++) {
        if (a[i] ~ /\//) { print a[i]; break }
      }
    }
  '
}

# 单包 dumpsys 文本 → disabledComponents 段组件（排除 enabledComponents）
extract_disabled_components() {
  awk '
    { sub(/\r$/, "") }
    /disabledComponents:/ { inb = 1; next }
    # 节标题以 : 结尾（disabledComponents 本身已 next 跳过），结束 block
    inb && /^[[:space:]]*[^[:space:]].*:$/ { inb = 0; next }
    inb && /^[[:space:]]+[^[:space:]]/ {
      line = $0
      gsub(/^[[:space:]]+/, "", line)
      split(line, a, /[[:space:]]+/)
      # 真实 disabled 段用相对类名（无斜杠），且排除 android.permission.*
      if (a[1] ~ /^[a-z][a-zA-Z0-9_.]*\.[A-Za-z0-9_]+$/ && a[1] !~ /^android\./) print a[1]
    }
  '
}

# ---------- 设备交互 ----------

adb_target() {
  printf '%s' "${1:-${DEVICE:-}}"
}

adb_shell() {
  local dev="$1"; shift
  if [ -n "$dev" ]; then
    adb -s "$dev" shell "$@"
  else
    adb shell "$@"
  fi
}

# 从 ps 行提取某包的 PID/RSS（toybox ps: USER PID PPID VSIZE RSS WCHAN PC STATE NAME）
extract_ps_row() {
  local pkg="$1"
  awk -v pkg="$pkg" '
    # toybox ps: PID=$2, RSS=$5
    index($0, pkg) { printf "%s PID=%s RSS=%sKB\n", pkg, $2, $5 }
  '
}

# 抓 RSS：ps 输出按包名过滤
report_rss() {
  local dev="$1"; shift
  local pkgs="$*"
  [ -n "$pkgs" ] || return 0
  printf '\n=== 进程 RSS ===\n'
  local ps_out
  ps_out=$(adb_shell "$dev" 'ps')
  for p in $pkgs; do
    printf '%s\n' "$ps_out" | extract_ps_row "$p" | sort -u
  done
}

# 守护复活测试：force-stop 后 sleep 观察是否复活（有副作用，用户看片时勿用）
revival_test() {
  local dev="$1"; shift
  printf '\n=== 守护复活测试（force-stop 后观察）===\n'
  for p in "$@"; do
    adb_shell "$dev" "am force-stop $p"
    sleep 8
    local alive
    alive=$(adb_shell "$dev" "pidof $p 2>/dev/null")
    if [ -n "$alive" ]; then
      printf '  %-45s 复活 PID=%s  ← 有守护\n' "$p" "$alive"
    else
      printf '  %-45s GONE  ← 无守护\n' "$p"
    fi
  done
}

main() {
  local dev="" revival=0 packages=()
  for arg in "$@"; do
    case "$arg" in
      --revival) revival=1 ;;
      -h|--help)
        printf '用法: bash %s [设备地址] [--revival]\n' "$0"
        return 0 ;;
      *) [ -z "$dev" ] && dev="$arg" ;;
    esac
  done
  dev=$(adb_target "$dev")

  printf '=== 自启扫描报告 ===\n'
  printf '设备: %s\n' "${dev:-默认设备}"
  printf '时间: %s\n' "$(date '+%Y-%m-%d %H:%M:%S')"

  if [ -z "$dev" ]; then
    printf '\n未指定设备。用法: bash %s [设备地址] [--revival]\n' "$0"
    return 1
  fi

  local all declared
  all=$(adb_shell "$dev" 'dumpsys package 2>/dev/null')
  declared=$(printf '%s\n' "$all" | extract_declared_packages)

  printf '\n=== 声明 BOOT_COMPLETED 权限的包 ===\n'
  if [ -z "$declared" ]; then
    printf '  (无)\n'
  else
    printf '%s\n' "$declared" | while IFS= read -r p; do
      printf '  %s\n' "$p"
    done
  fi

  printf '\n=== 注册接收器 / 禁用状态 ===\n'
  local pkg_dump receivers disabled
  for p in $declared; do
    pkg_dump=$(adb_shell "$dev" "dumpsys package $p 2>/dev/null")
    receivers=$(printf '%s\n' "$pkg_dump" | extract_boot_receivers)
    disabled=$(printf '%s\n' "$pkg_dump" | extract_disabled_components)
    if [ -z "$receivers" ]; then
      printf '  %-40s 声明权限但未注册接收器\n' "$p"
      continue
    fi
    while IFS= read -r comp; do
      [ -z "$comp" ] && continue
      # 真实 disabledComponents 用相对名（去掉包/），且个别 ROM 把 / 写成 . —— 归一化后比对
      local short="${comp#*/}"
      local dotted="${comp//\//.}"
      if printf '%s\n' "$disabled" | grep -qF -e "$short" -e "$dotted" -e "$comp"; then
        printf '  %-70s [DISABLED]\n' "$comp"
      else
        printf '  %-70s [ENABLED]\n' "$comp"
        packages+=("$p")
      fi
    done <<< "$receivers"
  done

  report_rss "$dev" $(printf '%s\n' "${packages[@]}" | sort -u)

  if [ "$revival" -eq 1 ]; then
    revival_test "$dev" $(printf '%s\n' "${packages[@]}" | sort -u)
  else
    printf '\n（守护复活测试需加 --revival，会 force-stop 应用，看片时勿用）\n'
  fi
}

# source 守卫：被 source 时不执行主流程
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  main "$@"
fi
