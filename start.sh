#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"

if ! command -v docker >/dev/null 2>&1; then
  echo "Error: 'docker' is not installed or not in PATH." >&2
  exit 1
fi

if ! docker compose version >/dev/null 2>&1; then
  echo "Error: 'docker compose' plugin is not available." >&2
  exit 1
fi

detect_lan_ip() {
  local ip=""
  if command -v ip >/dev/null 2>&1; then
    ip="$(ip route get 1.1.1.1 2>/dev/null | awk '{for(i=1;i<=NF;i++) if($i=="src") {print $(i+1); exit}}')"
  fi
  if [[ -z "$ip" ]] && command -v hostname >/dev/null 2>&1; then
    ip="$(hostname -I 2>/dev/null | awk '{print $1}')"
  fi
  echo "${ip:-127.0.0.1}"
}

LAN_IP="${LAN_IP:-$(detect_lan_ip)}"
export LAN_IP

# Pre-create bind-mount directories so they are owned by the current user
mkdir -p ./actual-data ./caddy-data ./caddy-config

echo "Starting Actual Budget + Caddy stack (LAN_IP=${LAN_IP})..."
docker compose up -d

echo ""
echo "Actual Budget is running:"
echo "  LAN HTTPS URL:   https://${LAN_IP}:8443"
echo "  Local HTTPS URL: https://localhost:8443"
echo ""
echo "Note: For Android/LAN browsers (SharedArrayBuffer requires trusted HTTPS),"
echo "install Caddy's local root CA certificate from:"
echo "  ${SCRIPT_DIR}/caddy-data/caddy/pki/authorities/local/root.crt"
