#!/usr/bin/env bash
# 보너스 1: Let's Encrypt 인증서를 발급받아 컨테이너에 HTTPS를 적용한다.
# setup-docker.sh를 먼저 실행해야 한다. 사용법: sudo bash server/setup-https.sh <도메인> [certbot 추가 옵션]
set -euo pipefail
cd "$(dirname "$0")/.."
DOMAIN=${1:-}
[[ "$DOMAIN" =~ ^[a-z0-9-]+(\.[a-z0-9-]+)+$ ]] || { echo "사용법: sudo bash server/setup-https.sh <도메인>"; exit 1; }
CONF=/etc/web-deploy/conf.d
mkdir -p "$CONF" /var/www/certbot

start_web() {
  docker rm -f web 2>/dev/null || true
  docker run -d --name web --restart unless-stopped -p 80:80 -p 443:443 \
    -v "$CONF":/etc/nginx/conf.d:ro \
    -v /var/www/certbot:/var/www/certbot:ro \
    -v /etc/letsencrypt:/etc/letsencrypt:ro \
    web-deploy:1.0
  sleep 2
}

apt-get update -q
apt-get install -y -q certbot
cp server/default.conf "$CONF/default.conf"
render() { sed "s/__DOMAIN__/$DOMAIN/g" server/https.conf.template; }

# 인증서가 아직 없으면 443 블록에서 Nginx가 시작되지 않으므로 80 블록만 먼저 적용한다
if [ ! -e "/etc/letsencrypt/live/$DOMAIN/fullchain.pem" ]; then
  render | sed '/^server {/{x;s/^/x/;/^xx/{x;Q};x}' > "$CONF/https.conf"
  start_web
  certbot certonly --webroot -w /var/www/certbot -d "$DOMAIN" \
    --register-unsafely-without-email --deploy-hook 'docker exec web nginx -s reload' "${@:2}"
fi
render > "$CONF/https.conf"
start_web

docker ps
curl -sS -w 'https health: %{http_code}\n' "https://$DOMAIN/health"
certbot renew --dry-run
