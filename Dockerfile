# daidai-panel armv7 Debian/glibc runtime (本地增强版)
# Built on amd64 runner via buildx + QEMU. All armv7 assets are prepared by the workflow.
# 相对上游原版的本地增强：
#   1. apt 源换清华源（Deb822 格式）+ 预装 git
#   2. npm / pip 镜像源默认走国内镜像
#   3. 内置 requests 基础 Python 依赖作为兜底
#   4. PID 1 层 ulimit -c 0，杜绝 chromium 崩溃 core dump 撑爆磁盘
#   5. 内置 impers armv7 补丁、psyduck 订阅后 hook、cron 映射表（首次启动自动种入，不覆盖已有文件）
FROM debian:bookworm-slim

# 先用基础镜像默认源装 ca-certificates（bookworm-slim 不带 CA 证书，
# 直接换 HTTPS 清华源会报 "No system certificates available"），再换清华源（Deb822 格式）
RUN apt-get update \
 && apt-get install -y --no-install-recommends ca-certificates \
 && printf '%s\n' \
      'Types: deb' \
      'URIs: https://mirrors.tuna.tsinghua.edu.cn/debian' \
      'Suites: bookworm bookworm-updates' \
      'Components: main' \
      'Signed-By: /usr/share/keyrings/debian-archive-keyring.gpg' \
      '' \
      'Types: deb' \
      'URIs: https://mirrors.tuna.tsinghua.edu.cn/debian-security' \
      'Suites: bookworm-security' \
      'Components: main' \
      'Signed-By: /usr/share/keyrings/debian-archive-keyring.gpg' \
      > /etc/apt/sources.list.d/debian.sources \
 && rm -f /etc/apt/sources.list \
 && apt-get update \
 && apt-get install -y --no-install-recommends \
      tzdata bash xz-utils curl nginx libatomic1 git \
 && rm -rf /var/lib/apt/lists/* \
 && rm -f /etc/nginx/sites-enabled/default

# glibc Node 22 armv7l (Vite/runtime compatible)
COPY assets/node-v22.14.0-linux-armv7l.tar.xz /tmp/node.tar.xz
RUN mkdir -p /opt/node \
 && tar -xJf /tmp/node.tar.xz -C /opt/node --strip-components=1 \
 && rm -f /tmp/node.tar.xz
ENV PATH=/opt/node/bin:$PATH

# standalone CPython 3.12 armv7 (glibc)
COPY assets/cpython-3.12.13+20260602-armv7-unknown-linux-gnueabihf-install_only.tar.gz /tmp/python.tar.gz
RUN mkdir -p /opt/daidai-python /tmp/pys \
 && tar -xzf /tmp/python.tar.gz -C /tmp/pys \
 && mv /tmp/pys/python /opt/daidai-python/3.12 \
 && rm -rf /tmp/pys /tmp/python.tar.gz \
 && ln -sf /opt/daidai-python/3.12/bin/python3.12 /usr/local/bin/python3 \
 && ln -sf /opt/daidai-python/3.12/bin/python3.12 /usr/local/bin/python3.12 \
 && ln -sf /opt/daidai-python/3.12/bin/pip3.12 /usr/local/bin/pip3 \
 && python3 -V && pip3 --version \
 && python3 -m venv /tmp/pyv && /tmp/pyv/bin/python -c 'import sys;print(sys.version)' && rm -rf /tmp/pyv \
 && pip3 install --no-cache-dir -i https://pypi.tuna.tsinghua.edu.cn/simple requests

RUN mkdir -p /app/Dumb-Panel/scripts /app/Dumb-Panel/logs /app/Dumb-Panel/backups /run/nginx /tmp \
 && chmod 1777 /tmp

WORKDIR /app
COPY assets/rel/daidai-server /app/daidai-server
COPY assets/rel/config.yaml /app/config.yaml
COPY assets/rel/web /app/web
COPY docker/nginx.conf /etc/nginx/conf.d/default.conf
COPY docker/entrypoint.sh /app/entrypoint.sh
COPY docker/healthcheck.sh /app/healthcheck.sh
COPY docker/patch-entrypoint.sh /tmp/patch-entrypoint.sh
COPY local/ /opt/daidai-local/
RUN chmod +x /app/entrypoint.sh /app/healthcheck.sh /app/daidai-server /opt/daidai-local/init.sh \
 && sed -i 's/\r$//' /app/entrypoint.sh /app/healthcheck.sh \
 && sh /tmp/patch-entrypoint.sh /app/entrypoint.sh \
 && rm -f /tmp/patch-entrypoint.sh

ENV TZ=Asia/Shanghai \
    LANG=C.UTF-8 \
    LC_ALL=C.UTF-8 \
    PANEL_PORT=5700 \
    NGINX_DEFAULT_CONF=/etc/nginx/conf.d/default.conf \
    DAIDAI_PYTHON_RUNTIME_MODE=single \
    DAIDAI_PYTHON_VERSION=3.12 \
    DAIDAI_PYTHON_RUNTIME_ROOT=/opt/daidai-python \
    npm_config_registry=https://registry.npmmirror.com \
    PIP_INDEX_URL=https://pypi.tuna.tsinghua.edu.cn/simple

EXPOSE ${PANEL_PORT}
VOLUME ["/app/Dumb-Panel"]
HEALTHCHECK --interval=30s --timeout=5s --start-period=20s --retries=3 CMD /app/healthcheck.sh || exit 1
ENTRYPOINT ["/app/entrypoint.sh"]
