#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
cd "${PROJECT_DIR}"

FORCE_CERTS=false
if [[ "${1:-}" == "--force" ]]; then
  FORCE_CERTS=true
fi

mkdir -p nginx-conf/certs

KEY_FILE="nginx-conf/maksym-ivantsiv.key"
CRT_FILE="nginx-conf/maksym-ivantsiv.crt"

if [[ "${FORCE_CERTS}" == true || ! -f "${KEY_FILE}" || ! -f "${CRT_FILE}" ]]; then
  echo "[1/4] Generating OpenSSL private key and self-signed certificate..."
  openssl genrsa -out "${KEY_FILE}" 2048
  openssl req -new -x509 -key "${KEY_FILE}" -out "${CRT_FILE}" -days 365 \
    -subj "/C=UA/ST=Lviv/L=Lviv/O=LPNU/OU=CAD/CN=Maksym Ivantsiv/emailAddress=maksym.ivantsiv.pp.2025@lpnu.ua" \
    -addext "subjectAltName=DNS:maksym-ivantsiv.local,DNS:www.maksym-ivantsiv.local,IP:127.0.0.1"
  chmod 600 "${KEY_FILE}"
else
  echo "[1/4] SSL certificate already exists (${CRT_FILE}). Use --force to regenerate."
fi

if [[ ! -f ".env" ]]; then
  if [[ -f ".env.example" ]]; then
    cp .env.example .env
    echo "[2/4] WARNING: .env was missing; created from .env.example. Change default passwords!"
  else
    echo "[2/4] ERROR: .env and .env.example not found." >&2
    exit 1
  fi
else
  echo "[2/4] Found .env configuration."
fi

echo "[3/4] Checking /etc/hosts for maksym-ivantsiv.local..."
if ! grep -q "maksym-ivantsiv.local" /etc/hosts; then
  echo "  NOTE: 'maksym-ivantsiv.local' not found in /etc/hosts."
  echo "  Add it with: echo '127.0.0.1 maksym-ivantsiv.local www.maksym-ivantsiv.local' | sudo tee -a /etc/hosts"
else
  echo "  Host entry found in /etc/hosts."
fi

echo "[4/4] Starting containers with Docker Compose..."
docker compose up -d
docker compose ps
