#!/bin/sh
# 由 Dockerfile 注入到 /app/entrypoint.sh（set -e 之后立即执行，仍在降权前、以 root 身份）
# 本镜像相对上游原版的本地增强，全部幂等、不覆盖用户已有文件。

# 1) 禁止生成 core dump（armv7 上 chromium 崩溃曾写出 326MB core 撑爆 6.9G 磁盘）
#    在 PID 1 设置，所有面板与任务子进程继承。
ulimit -c 0 2>/dev/null || true

# 2) 首次启动时把本地增强脚本种到 scripts 目录（已存在则原样保留，绝不覆盖用户改动）
DATA_DIR="${DATA_DIR:-/app/Dumb-Panel}"
SCRIPTS_DIR="${SCRIPTS_DIR:-${DATA_DIR}/scripts}"
mkdir -p "$SCRIPTS_DIR"
for f in impers_armv7_patch.js psyduck_hook.sh psyduck_cron_map.txt; do
  if [ -f "/opt/daidai-local/$f" ] && [ ! -e "$SCRIPTS_DIR/$f" ]; then
    cp "/opt/daidai-local/$f" "$SCRIPTS_DIR/$f"
    chmod +x "$SCRIPTS_DIR/$f"
    printf '%s [daidai-local] seeded %s\n' "$(date '+%Y/%m/%d %H:%M:%S')" "$f"
  fi
done
