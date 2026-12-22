#!/usr/bin/env bash
# 기본 과제: Nginx를 설치하고 사이트를 배포한다. 서버의 ~/app 에서 sudo로 실행한다.
set -euo pipefail
cd "$(dirname "$0")/.."

apt-get update -q
apt-get install -y -q nginx
mkdir -p /var/www/site
cp -r site/. /var/www/site/
chmod -R a+rX /var/www/site
rm -f /etc/nginx/sites-enabled/default
cp server/default.conf /etc/nginx/conf.d/web-deploy.conf
nginx -t
systemctl enable nginx
# reload는 새 설정이 적용되기 전에 끝날 수 있어서 바로 확인하면 이전 설정이 응답한다
systemctl restart nginx

echo "nginx: $(systemctl is-active nginx)"
curl -sS -o /dev/null -w 'localhost: %{http_code}\n' http://localhost/
curl -sS -w 'health: %{http_code}\n' http://localhost/health
