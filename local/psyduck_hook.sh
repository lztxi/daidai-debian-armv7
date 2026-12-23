#!/bin/bash
# psyduck 订阅拉取后钩子：恢复配置 + 装依赖 + impers armv7 补丁 + 解密 + 注入 cron/name 头（幂等）
SUB_DIR="${SUB_DIR:-/app/Dumb-Panel/scripts/qitoqito_psyduck}"
SCRIPTS_DIR="${SCRIPTS_DIR:-/app/Dumb-Panel/scripts}"
NODE=/opt/node/bin/node
cd "$SUB_DIR" || exit 1

# 0) 恢复拉取前备份的用户配置（若存在）
[ -d "$SCRIPTS_DIR/psyduck_config_bak" ] && cp -a "$SCRIPTS_DIR/psyduck_config_bak/." "$SUB_DIR/config/" 2>/dev/null
[ -d "$SCRIPTS_DIR/psyduck_cookie_bak" ] && cp -a "$SCRIPTS_DIR/psyduck_cookie_bak/." "$SUB_DIR/cookie/" 2>/dev/null

# 1) npm 依赖（幂等：按 package.json 内容哈希做标记，有变化才重装）
HASH=$(md5sum package.json 2>/dev/null | cut -d' ' -f1)
if [ -n "$HASH" ] && [ "$HASH" != "$(cat .deps_hash 2>/dev/null)" ]; then
  echo "[psyduck-hook] 安装 npm 依赖..."
  export npm_config_cache=/tmp/ddp-npm-cache
  npm install --registry=https://registry.npmmirror.com --no-audit --no-fund --loglevel=error && \
  npm install impers --registry=https://registry.npmmirror.com --no-audit --no-fund --loglevel=error && \
  { echo "$HASH" > .deps_hash; rm -rf /tmp/ddp-npm-cache; echo "[psyduck-hook] 依赖安装完成"; } || \
  { echo "[psyduck-hook] 依赖安装失败，下次拉取会重试"; }
fi

# 2) impers armv7 补丁（幂等，失败不阻断）
"$NODE" "$SCRIPTS_DIR/impers_armv7_patch.js" "$SUB_DIR" 2>&1 || echo "[psyduck-hook] impers 补丁未生效（不阻断）"

# 3) 解密（create.js 只解密，不动任务；幂等）
[ -f create.js ] && "$NODE" create.js 2>&1

# 4) 从 psyduck_cron_map.txt 注入 cron/name 头（格式: basename|cron|中文名；幂等）
MAP="$SCRIPTS_DIR/psyduck_cron_map.txt"
if [ -f "$MAP" ]; then
  while IFS='|' read -r name cron cname; do
    [ -z "$name" ] && continue
    f="$SUB_DIR/parse/jd/$name.js"
    [ -f "$f" ] || continue
    head -1 "$f" | grep -q '^// cron:' && continue
    sed -i "1i// cron: $cron\n// name: $cname" "$f"
  done < "$MAP"
fi

chmod -R a+rwX "$SUB_DIR/config" "$SUB_DIR/cookie" 2>/dev/null
echo "[psyduck-hook] done"
