#!/bin/bash
# =====================================================================
# bin/test-narrow-path.sh
# 回滚类脚本的「缺命令」负向测试（复盘 009 的教训固化）
#
# 要证明的事：在命令找不到的环境里，这些脚本必须
#   1) 退出码 78       预检失败用专用码，与「执行了但失败(1)」区分开
#   2) 写清缺了哪个命令，以及「什么都没做」
#   3) 绝不打印成功字样
#   4) 真的没有副作用（抽查一个系统参数）
#
# 做法：unshare -m 建私有 mount namespace，把 /usr/sbin 绑成空目录
#       （sysctl / ss / iptables / ipset 都在这里），脚本眼里的世界
#       就变成「这些命令不存在」。namespace 随进程退出消失。
#       不用 mv：mv 是全局的，会连正在跑的服务一起骗到。
#
# 退出码：0 全部通过 / 1 有失败 / 77 环境不支持（没测到，不能算通过）
# =====================================================================
set -uo pipefail
export PATH="/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin:${PATH:-}"

REPO="/root/ops-lab"
PASS=0
FAIL=0
TMP=$(mktemp -d)
cleanup() { rm -rf "$TMP"; }
trap cleanup EXIT

ok()  { PASS=$((PASS + 1)); echo "  ✅ $1"; }
bad() { FAIL=$((FAIL + 1)); echo "  ❌ $1"; }

# 在「看不见 /usr/sbin」的命名空间里跑一个脚本，输出落到 $2
run_blind() {
  local script="$1" out="$2" empty rc
  empty=$(mktemp -d) || return 9
  cat > "$TMP/inner.sh" <<INNER
#!/bin/bash
mount --make-rprivate / 2>/dev/null
mount --bind "$empty" /usr/sbin || exit 9
"$script"
rc=\$?
echo "__EXIT__=\$rc"
exit 0
INNER
  unshare -m --propagation private bash "$TMP/inner.sh" > "$out" 2>&1
  rc=$?
  rmdir "$empty" 2>/dev/null
  return $rc
}

case_deadman() {
  echo "[1/2] deadman-revert.sh（输出写 logs/deadman.log）"
  local log="$REPO/logs/deadman.log" out="$TMP/deadman.out"
  local before new rp_before rp_after
  before=0
  [ -f "$log" ] && before=$(wc -c < "$log")
  rp_before=$(sysctl -n net.ipv4.conf.all.rp_filter 2>/dev/null || echo "?")
  if ! run_blind "$REPO/bin/deadman-revert.sh" "$out"; then
    bad "建 mount namespace 失败（内核或权限不允许），本项未测"
    return
  fi
  new=""
  [ -f "$log" ] && new=$(tail -c +$((before + 1)) "$log" 2>/dev/null)
  rp_after=$(sysctl -n net.ipv4.conf.all.rp_filter 2>/dev/null || echo "?")

  grep -q "__EXIT__=78" "$out" \
    && ok "退出码 78" \
    || bad "退出码不是 78（实际 $(grep "__EXIT__=" "$out" | tail -1)）"
  printf "%s" "$new" | grep -q "缺少命令: sysctl" \
    && ok "日志点名缺 sysctl（而不是笼统说失败）" \
    || bad "日志里没有「缺少命令: sysctl」"
  printf "%s" "$new" | grep -q "未执行任何恢复动作" \
    && ok "日志写明「未执行任何恢复动作」" \
    || bad "日志没写明什么都没做"
  if printf "%s" "$new" | grep -q "已恢复原始参数（6 项全部成功）"; then
    bad "日志里仍出现「已恢复原始参数」= 假成功"
  else
    ok "没有成功字样"
  fi
  if [ "$rp_before" = "$rp_after" ]; then
    ok "无副作用（rp_filter 仍为 $rp_after）"
  else
    bad "有副作用！rp_filter $rp_before → $rp_after"
  fi
}

case_f2b() {
  echo "[2/2] fail2ban-rollback.sh（输出到 stdout）"
  local out="$TMP/f2b.out"
  if ! run_blind "$REPO/bin/fail2ban-rollback.sh" "$out"; then
    bad "建 mount namespace 失败，本项未测"
    return
  fi
  grep -q "__EXIT__=78" "$out" \
    && ok "退出码 78" \
    || bad "退出码不是 78（实际 $(grep "__EXIT__=" "$out" | tail -1)）"
  grep -q "缺少命令" "$out" \
    && ok "点名缺少的命令" \
    || bad "没点名缺什么命令"
  grep -q "已中止" "$out" \
    && ok "明确说自己中止了" \
    || bad "没说已中止"
  if grep -q "✅ 回滚完成" "$out"; then
    bad "仍打印「✅ 回滚完成」= 假成功"
  else
    ok "没有成功字样"
  fi
}

# ── 前置检查：测不了就不要假装测过 ──
if [ "$(id -u)" -ne 0 ]; then
  echo "需要 root 权限（unshare -m）"; exit 77
fi
if ! command -v unshare >/dev/null 2>&1; then
  echo "缺少 unshare，无法造出「缺命令」环境"; exit 77
fi
if ! unshare -m true 2>/dev/null; then
  echo "unshare -m 不可用（容器或 LSM 限制），无法测试"; exit 77
fi
if [ ! -d "$REPO/bin" ]; then
  echo "找不到 $REPO/bin"; exit 77
fi

echo "== 负向测试：把 /usr/sbin 藏起来，看脚本会不会胡说 =="
case_deadman
case_f2b
echo
echo "---- 通过 $PASS 项，失败 $FAIL 项 ----"
if [ "$FAIL" -eq 0 ]; then exit 0; else exit 1; fi

