#!/bin/sh
# 把 /opt/daidai-local/init.sh 注入上游 entrypoint.sh 的首个 set -e 之后。
# 幂等：重复执行不会重复插入。
set -e
TARGET="${1:-/app/entrypoint.sh}"
# 必须用 . source 到 PID1 shell：若用 /bin/sh 子进程执行，ulimit -c 0 不会继承给面板与任务进程
MARK='[ -f /opt/daidai-local/init.sh ] && . /opt/daidai-local/init.sh'
grep -Fq "$MARK" "$TARGET" && exit 0
awk -v mark="$MARK" '
  !done && $0 == "set -e" {
    print
    print mark
    done = 1
    next
  }
  { print }
' "$TARGET" > "${TARGET}.patched"
cat "${TARGET}.patched" > "$TARGET"
rm -f "${TARGET}.patched"
chmod +x "$TARGET"
grep -Fq "$MARK" "$TARGET" || { echo "entrypoint patch failed" >&2; exit 1; }
