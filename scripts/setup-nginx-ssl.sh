#!/usr/bin/env bash
# ==============================================================================
# Configure Nginx (+ optional Let's Encrypt HTTPS) on the public subnet EC2 host.
#
# Usage:
#   HTTP-only (no domain):
#     sudo ./scripts/setup-nginx-ssl.sh <APP_PRIVATE_IP>
#
#   HTTPS with custom domain OR free sslip.io / DuckDNS hostname:
#     sudo ./scripts/setup-nginx-ssl.sh <APP_PRIVATE_IP> <DOMAIN> <EMAIL>
#
# Example using Terraform's free sslip.io output (no domain purchase required):
#   sudo ./scripts/setup-nginx-ssl.sh 10.0.2.15 203-0-113-10.sslip.io you@example.com
# ==============================================================================
set -euo pipefail

if [[ $# -lt 1 ]]; then
  echo "Usage: sudo $0 <APP_PRIVATE_IP> [DOMAIN] [CERTBOT_EMAIL]" >&2
  exit 1
fi

APP_PRIVATE_IP="$1"
DOMAIN="${2:-}"
EMAIL="${3:-}"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TEMPLATE_FILE="${SCRIPT_DIR}/../nginx/ec2-https.conf"
SITE_AVAIL="/etc/nginx/sites-available/deploypilot"
SITE_ENABLED="/etc/nginx/sites-enabled/deploypilot"

apt-get update -y
apt-get install -y nginx

rm -f /etc/nginx/sites-enabled/default

if [[ -z "${DOMAIN}" ]]; then
  echo "[INFO] No domain supplied — configuring HTTP-only reverse proxy to ${APP_PRIVATE_IP}:3000"
  cat > "${SITE_AVAIL}" <<EOF
upstream deploypilot_private_app {
    server ${APP_PRIVATE_IP}:3000;
    keepalive 16;
}

server {
    listen 80;
    listen [::]:80;
    server_name _;
    server_tokens off;

    proxy_http_version 1.1;
    proxy_set_header Connection "";
    proxy_set_header Host \$host;
    proxy_set_header X-Real-IP \$remote_addr;
    proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
    proxy_set_header X-Forwarded-Proto \$scheme;
    proxy_set_header X-Nginx-Proxy "true";

    location / {
        proxy_pass http://deploypilot_private_app;
    }

    location /health {
        proxy_pass http://deploypilot_private_app/health;
        access_log off;
    }
}
EOF

  ln -sf "${SITE_AVAIL}" "${SITE_ENABLED}"
  nginx -t
  systemctl enable --now nginx
  systemctl reload nginx
  echo "[DONE] Nginx HTTP proxy ready on port 80 -> http://${APP_PRIVATE_IP}:3000"
  exit 0
fi

if [[ -z "${EMAIL}" ]]; then
  echo "[ERROR] CERTBOT_EMAIL is required when DOMAIN is set." >&2
  exit 1
fi

echo "[INFO] Installing Certbot and requesting Let's Encrypt certificate for ${DOMAIN}..."
apt-get install -y certbot python3-certbot-nginx
mkdir -p /var/www/certbot

# Temporary HTTP config for ACME HTTP-01 challenge
cat > "${SITE_AVAIL}" <<EOF
server {
    listen 80;
    listen [::]:80;
    server_name ${DOMAIN};

    location /.well-known/acme-challenge/ {
        root /var/www/certbot;
    }

    location / {
        return 200 'DeployPilot ACME bootstrap';
        add_header Content-Type text/plain;
    }
}
EOF

ln -sf "${SITE_AVAIL}" "${SITE_ENABLED}"
nginx -t
systemctl enable --now nginx
systemctl reload nginx

certbot certonly --webroot \
  -w /var/www/certbot \
  -d "${DOMAIN}" \
  --email "${EMAIL}" \
  --agree-tos \
  --non-interactive

# Render production HTTPS config from template
sed -e "s|__DOMAIN__|${DOMAIN}|g" \
    -e "s|__APP_PRIVATE_IP__|${APP_PRIVATE_IP}|g" \
    "${TEMPLATE_FILE}" > "${SITE_AVAIL}"

nginx -t
systemctl reload nginx
systemctl enable --now certbot.timer

echo "[DONE] HTTPS proxy live: https://${DOMAIN} -> http://${APP_PRIVATE_IP}:3000"
echo "[TIP]  Set HTTPS_ENABLED=true and NGINX_PROXY=true in .env on the private app server."
