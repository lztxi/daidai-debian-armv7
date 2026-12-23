#!/bin/bash
# 玩客云 (192.168.1.34) 上把呆呆面板容器更新到最新本地增强镜像。
# 数据全在 bind mount /root/daidai，重建容器不会丢任务/脚本/配置。
# 用法：bash update-on-device.sh [ghcr.io/lztxi/daidai-debian-armv7:latest]
set -euo pipefail

IMAGE="${1:-ghcr.io/lztxi/daidai-debian-armv7:latest}"
NAME="daidai-debian-test"
OLD="${NAME}-old"

echo "[1/5] 拉取新镜像: $IMAGE"
docker pull "$IMAGE"

echo "[2/5] 备份旧容器（改名保留，不删除，失败可回滚）"
docker rm -f "$OLD" >/dev/null 2>&1 || true
docker stop "$NAME" >/dev/null 2>&1 || true
docker rename "$NAME" "$OLD"

echo "[3/5] 按原网络/端口/挂载重建容器"
# 注意：macvlan 不支持端口映射，必须先以默认 bridge 启动带 -p，
# 再 network connect psyduck 指定静态 IP（否则 dockerd 拒绝激活端口映射）。
docker run -d --name "$NAME" \
  --restart unless-stopped \
  -p 5702:5700 \
  -v /root/daidai:/app/Dumb-Panel \
  "$IMAGE"

docker network connect psyduck --ip 192.168.1.41 "$NAME"
for net in sign_net yybnet; do
  docker network connect "$net" "$NAME" 2>/dev/null || true
done

echo "[4/5] 等待 healthy（最多 120s）"
for i in $(seq 1 24); do
  STATUS=$(docker inspect --format '{{.State.Health.Status}}' "$NAME" 2>/dev/null || echo starting)
  [ "$STATUS" = "healthy" ] && break
  sleep 5
done
docker ps --filter "name=$NAME" --format 'table {{.Names}}\t{{.Status}}\t{{.Image}}'

if [ "$STATUS" != "healthy" ]; then
  echo "新容器未 healthy！执行回滚..." >&2
  docker rm -f "$NAME"
  docker rename "$OLD" "$NAME"
  docker start "$NAME"
  exit 1
fi

echo "[5/5] 完成。旧容器保留为 $OLD，确认无问题后执行：docker rm -f $OLD"
docker stats --no-stream --format '{{.Name}} {{.CPUPerc}} {{.MemUsage}}' "$NAME"
