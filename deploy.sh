#!/usr/bin/env bash
set -Eeuo pipefail

usage() {
  cat <<'USAGE'
Usage: ./deploy.sh <filial-number> [--tools]

Examples:
  ./deploy.sh 1
  ./deploy.sh 7 --tools

Environment overrides:
  SECRETS_DIR=/secure/path
  INIT_SQL_FILE=/secure/path/filial7.sql
USAGE
}

if [[ $# -lt 1 || $# -gt 2 ]]; then
  usage
  exit 2
fi

FILIAL_NUMBER="$1"
if [[ ! "$FILIAL_NUMBER" =~ ^[0-9]+$ ]]; then
  echo "Error: filial number must contain digits only." >&2
  exit 2
fi

TOOLS=false
if [[ ${2:-} == "--tools" ]]; then
  TOOLS=true
elif [[ $# -eq 2 ]]; then
  usage
  exit 2
fi

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"

FILIAL_ID="filial${FILIAL_NUMBER}"
SECRETS_DIR="${SECRETS_DIR:-${SCRIPT_DIR}/secrets}"
INIT_SQL_FILE="${INIT_SQL_FILE:-${SCRIPT_DIR}/db/init-demo.sql}"
ENV_FILE="${SCRIPT_DIR}/.env.${FILIAL_ID}"

ROOT_PASS_FILE="${SECRETS_DIR}/${FILIAL_ID}_db_root_password.txt"
USER_PASS_FILE="${SECRETS_DIR}/${FILIAL_ID}_db_password.txt"

require_command() {
  command -v "$1" >/dev/null 2>&1 || {
    echo "Error: required command '$1' was not found." >&2
    exit 1
  }
}

require_command docker
require_command openssl

if ! docker compose version >/dev/null 2>&1; then
  echo "Error: Docker Compose plugin ('docker compose') is required." >&2
  exit 1
fi

if [[ ! -f "$INIT_SQL_FILE" ]]; then
  echo "Error: initialization SQL file not found: $INIT_SQL_FILE" >&2
  echo "For production, keep the real dump outside Git and pass INIT_SQL_FILE=/secure/path/file.sql." >&2
  exit 1
fi

if ! docker network inspect traefik-public >/dev/null 2>&1; then
  echo "Error: Docker network 'traefik-public' does not exist." >&2
  echo "Run ./setup-host.sh once before deploying the first filial." >&2
  echo "If Docker requires elevated permissions: sudo ./setup-host.sh" >&2
  exit 1
fi

mkdir -p "$SECRETS_DIR"
# Directory traversal is restricted to the owner. Secret files are 0644 because
# local Docker Compose file-backed secrets are bind-mounted and must remain
# readable by the non-root 'node' user inside the API container.
chmod 700 "$SECRETS_DIR"

generate_password() {
  openssl rand -hex 16 | tr -d '\r\n'
}

normalize_secret_file() {
  local file="$1"
  local normalized
  normalized="$(tr -d '\r\n' < "$file")"
  printf '%s' "$normalized" > "$file"
  chmod 644 "$file"
}

if [[ ! -f "$ROOT_PASS_FILE" ]]; then
  echo "Generating DB root password for $FILIAL_ID..."
  generate_password > "$ROOT_PASS_FILE"
fi
normalize_secret_file "$ROOT_PASS_FILE"

if [[ ! -f "$USER_PASS_FILE" ]]; then
  echo "Generating DB application password for $FILIAL_ID..."
  generate_password > "$USER_PASS_FILE"
fi
normalize_secret_file "$USER_PASS_FILE"

cat > "$ENV_FILE" <<ENV
FILIAL_ID=${FILIAL_ID}
SECRETS_DIR=${SECRETS_DIR}
INIT_SQL_FILE=${INIT_SQL_FILE}
MYSQL_DATABASE=psihdispbaza
DB_HOST=db
DB_USER=appuser
DB_NAME=psihdispbaza
ENV
chmod 600 "$ENV_FILE"

COMPOSE=(docker compose --env-file "$ENV_FILE" -p "$FILIAL_ID")

# Fail before deployment if interpolation or paths are invalid.
"${COMPOSE[@]}" config --quiet

if [[ "$TOOLS" == true ]]; then
  "${COMPOSE[@]}" --profile tools up -d --build
else
  "${COMPOSE[@]}" up -d --build
fi

API_ID="$("${COMPOSE[@]}" ps -q api)"
if [[ -z "$API_ID" ]]; then
  echo "Error: API container was not created." >&2
  "${COMPOSE[@]}" ps
  exit 1
fi

echo "Waiting for API healthcheck..."
for _ in {1..18}; do
  status="$(docker inspect --format '{{if .State.Health}}{{.State.Health.Status}}{{else}}{{.State.Status}}{{end}}' "$API_ID" 2>/dev/null || true)"
  case "$status" in
    healthy)
      echo "$FILIAL_ID is healthy."
      echo "Application: http://${FILIAL_ID}.dispancer.local/"
      if [[ "$TOOLS" == true ]]; then
        echo "Adminer:     http://${FILIAL_ID}-adminer.dispancer.local/"
      fi
      exit 0
      ;;
    unhealthy|exited|dead)
      echo "Error: API entered state '$status'." >&2
      "${COMPOSE[@]}" logs --tail=100 api db >&2 || true
      exit 1
      ;;
  esac
  sleep 5
done

echo "Error: API did not become healthy in time." >&2
"${COMPOSE[@]}" ps >&2 || true
"${COMPOSE[@]}" logs --tail=100 api db >&2 || true
exit 1
