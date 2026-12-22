#!/usr/bin/env bash
# 보너스 2: 같은 사이트를 Docker 컨테이너로 바꿔서 배포한다. sudo로 실행한다.
set -euo pipefail
cd "$(dirname "$0")/.."

apt-get update -q
apt-get install -y -q docker.io
docker build -t web-deploy:1.0 -f server/Dockerfile .

# 80번 포트는 한 프로그램만 쓸 수 있으므로 서버에 직접 설치한 Nginx를 끈다
systemctl disable --now nginx
docker rm -f web 2>/dev/null || true
docker run -d --name web --restart unless-stopped -p 80:80 web-deploy:1.0
sleep 2

docker ps
curl -sS -o /dev/null -w 'localhost: %{http_code}\n' http://localhost/
curl -sS -w 'health: %{http_code}\n' http://localhost/health
