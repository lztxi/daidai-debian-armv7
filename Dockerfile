# daidai-panel v4.0.10 armv7 Debian/glibc runtime
# Built on amd64 runner via buildx + QEMU. All armv7 assets are prepared by the workflow.
FROM debian:bookworm-slim

RUN apt-get update \
 && apt-get install -y --no-install-recommends \
      ca-certificates tzdata bash xz-utils curl nginx libatomic1 \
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
 && python3 -m venv /tmp/pyv && /tmp/pyv/bin/python -c 'import sys;print(sys.version)' && rm -rf /tmp/pyv

RUN mkdir -p /app/Dumb-Panel/scripts /app/Dumb-Panel/logs /app/Dumb-Panel/backups /run/nginx /tmp \
 && chmod 1777 /tmp

WORKDIR /app
COPY assets/rel/daidai-server /app/daidai-server
COPY assets/rel/config.yaml /app/config.yaml
COPY assets/rel/web /app/web
COPY docker/nginx.conf /etc/nginx/conf.d/default.conf
COPY docker/entrypoint.sh /app/entrypoint.sh
COPY docker/healthcheck.sh /app/healthcheck.sh
RUN chmod +x /app/entrypoint.sh /app/healthcheck.sh /app/daidai-server \
 && sed -i 's/\r$//' /app/entrypoint.sh /app/healthcheck.sh

ENV TZ=Asia/Shanghai \
    LANG=C.UTF-8 \
    LC_ALL=C.UTF-8 \
    PANEL_PORT=5700 \
    NGINX_DEFAULT_CONF=/etc/nginx/conf.d/default.conf \
    DAIDAI_PYTHON_RUNTIME_MODE=single \
    DAIDAI_PYTHON_VERSION=3.12 \
    DAIDAI_PYTHON_RUNTIME_ROOT=/opt/daidai-python

EXPOSE ${PANEL_PORT}
VOLUME ["/app/Dumb-Panel"]
HEALTHCHECK --interval=30s --timeout=5s --start-period=20s --retries=3 CMD /app/healthcheck.sh || exit 1
ENTRYPOINT ["/app/entrypoint.sh"]
