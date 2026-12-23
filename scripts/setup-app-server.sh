#!/usr/bin/env bash
# ==============================================================================
# Bootstrap Node.js 22 + PM2 on the private subnet DeployPilot EC2 instance.
#
# Usage:
#   ./scripts/setup-app-server.sh [REPO_URL] [APP_DIR]
# ==============================================================================
set -euo pipefail

REPO_URL="${1:-}"
APP_DIR="${2:-/home/ubuntu/CloudOps}"

echo "[INFO] Installing Node.js 22 and PM2..."
curl -fsSL https://deb.nodesource.com/setup_22.x | sudo -E bash -
sudo apt-get install -y nodejs git
sudo npm install -g pm2

if [[ ! -d "${APP_DIR}" ]]; then
  if [[ -z "${REPO_URL}" ]]; then
    echo "[ERROR] ${APP_DIR} does not exist. Pass REPO_URL as the first argument." >&2
    exit 1
  fi
  git clone "${REPO_URL}" "${APP_DIR}"
fi

cd "${APP_DIR}"
npm ci --omit=dev

if [[ ! -f .env ]]; then
  cp .env.example .env
  echo "[INFO] Created .env from .env.example — review PORT, ALLOWED_ORIGINS, HTTPS_ENABLED, NGINX_PROXY."
fi

pm2 describe deploypilot >/dev/null 2>&1 \
  && pm2 restart deploypilot \
  || pm2 start src/server.js --name deploypilot

pm2 save
echo "[DONE] DeployPilot running via PM2 on port 3000 inside the private subnet."
