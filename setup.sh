#!/usr/bin/env bash
set -euo pipefail

# Generate a ready-to-run .env file with fresh cryptographic secrets.
#
# Usage:
#   ./setup.sh
#   ./setup.sh --server-url https://server.example.com --web-url https://app.example.com
#   ./setup.sh --force

ROOT="$(cd "$(dirname "$0")" && pwd)"
ENV_FILE="$ROOT/.env"
EXAMPLE_FILE="$ROOT/.env.example"

FORCE=0
SERVER_URL="http://localhost:8081"
WEB_URL="http://localhost:8080"
SERVER_NAME="Soft-Machine Server"

while [ $# -gt 0 ]; do
  case "$1" in
    --force)
      FORCE=1
      shift
      ;;
    --server-url)
      SERVER_URL="${2:?missing value for --server-url}"
      shift 2
      ;;
    --web-url)
      WEB_URL="${2:?missing value for --web-url}"
      shift 2
      ;;
    --name)
      SERVER_NAME="${2:?missing value for --name}"
      shift 2
      ;;
    -h|--help)
      sed -n '3,10p' "$0"
      exit 0
      ;;
    *)
      echo "Unknown option: $1" >&2
      exit 1
      ;;
  esac
done

if [ -f "$ENV_FILE" ] && [ "$FORCE" -ne 1 ]; then
  echo ".env already exists at $ENV_FILE (use --force to regenerate; warning: rotating SOFTMAC_VAULT_MASTER_KEY invalidates saved integration tokens)."
  exit 0
fi

gen_hex() {
  if command -v openssl >/dev/null 2>&1; then
    openssl rand -hex 32
  elif command -v python3 >/dev/null 2>&1; then
    python3 -c 'import secrets; print(secrets.token_hex(32))'
  else
    od -An -tx1 -N32 /dev/urandom | tr -d ' \n'
  fi
}

SERVER_URL="${SERVER_URL%/}"
WEB_URL="${WEB_URL%/}"

case "$SERVER_URL" in
  https://*) WS_URL="wss://${SERVER_URL#https://}" ;;
  http://*)  WS_URL="ws://${SERVER_URL#http://}" ;;
  *)         WS_URL="$SERVER_URL" ;;
esac

if [ "$WEB_URL" = "http://localhost:8080" ]; then
  CORS_ORIGINS="http://localhost:8080,http://127.0.0.1:8080,http://localhost:*,http://127.0.0.1:*"
else
  CORS_ORIGINS="${WEB_URL}"
fi

PG_PASS="$(gen_hex)"
SERVER_SECRET="$(gen_hex)"
VAULT_KEY="$(gen_hex)"

cp "$EXAMPLE_FILE" "$ENV_FILE"
chmod 600 "$ENV_FILE"

set_kv() {
  local key="$1"
  local val="$2"
  local tmp
  tmp="$(mktemp)"
  awk -v k="$key" -v v="$val" '
    index($0, k "=") == 1 { print k "=" v; found = 1; next }
    { print }
    END { if (!found) print k "=" v }
  ' "$ENV_FILE" > "$tmp"
  mv "$tmp" "$ENV_FILE"
}

set_kv "POSTGRES_PASSWORD" "$PG_PASS"
set_kv "SOFTMAC_SERVER_SECRET" "$SERVER_SECRET"
set_kv "SOFTMAC_VAULT_MASTER_KEY" "$VAULT_KEY"
set_kv "SOFTMAC_SERVER_NAME" "$SERVER_NAME"
set_kv "SOFTMAC_SERVER_PUBLIC_URL" "$SERVER_URL"
set_kv "SOFTMAC_SERVER_PUBLIC_WS_URL" "$WS_URL"
set_kv "SOFTMAC_WEB_BASE_URL" "$WEB_URL"
set_kv "DEFAULT_SERVER_URL" "$SERVER_URL"
set_kv "SOFTMAC_SERVER_CORS_ORIGINS" "$CORS_ORIGINS"

echo "Generated $ENV_FILE (mode 600):"
echo "  Server URL: $SERVER_URL ($WS_URL)"
echo "  Web URL:    $WEB_URL"
echo ""
echo "Next:"
echo "  docker compose up -d"
echo "  curl -fsS http://localhost:8081/healthz"
echo "  Open http://localhost:8080/app"
