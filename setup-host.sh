#!/usr/bin/env bash
set -Eeuo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
GATEWAY_COMPOSE_FILE="${SCRIPT_DIR}/traefik-gateway/docker-compose.yml"
SHARED_NETWORK="traefik-public"
GATEWAY_CONTAINER="traefik-gateway"

fail() {
  echo "Error: $*" >&2
  exit 1
}

require_command() {
  command -v "$1" >/dev/null 2>&1 || fail "required command '$1' was not found."
}

require_command docker

if ! docker info >/dev/null 2>&1; then
  echo "Error: cannot access the Docker daemon." >&2
  if [[ ${EUID:-$(id -u)} -ne 0 ]]; then
    echo "Run this script with Docker permissions, for example:" >&2
    echo "  sudo ./setup-host.sh" >&2
    echo "or add your user to the docker group and log in again." >&2
  else
    echo "Check that the Docker service is running." >&2
  fi
  exit 1
fi

if ! docker compose version >/dev/null 2>&1; then
  fail "Docker Compose plugin ('docker compose') is required."
fi

[[ -f "$GATEWAY_COMPOSE_FILE" ]] || \
  fail "Traefik compose file not found: $GATEWAY_COMPOSE_FILE"

echo "==> Preparing shared Docker network: ${SHARED_NETWORK}"
if docker network inspect "$SHARED_NETWORK" >/dev/null 2>&1; then
  echo "    Network already exists."
else
  docker network create --driver bridge "$SHARED_NETWORK" >/dev/null
  echo "    Network created."
fi

echo "==> Validating Traefik Compose configuration"
docker compose -f "$GATEWAY_COMPOSE_FILE" config --quiet

echo "==> Starting shared Traefik gateway"
docker compose -f "$GATEWAY_COMPOSE_FILE" up -d

GATEWAY_ID="$(docker compose -f "$GATEWAY_COMPOSE_FILE" ps -q traefik)"
[[ -n "$GATEWAY_ID" ]] || fail "Traefik container was not created."

STATE="$(docker inspect --format '{{.State.Status}}' "$GATEWAY_ID")"
if [[ "$STATE" != "running" ]]; then
  echo "Traefik container state: $STATE" >&2
  docker compose -f "$GATEWAY_COMPOSE_FILE" logs --tail=100 traefik >&2 || true
  exit 1
fi

NETWORK_MEMBERS="$(docker network inspect "$SHARED_NETWORK" \
  --format '{{range .Containers}}{{println .Name}}{{end}}')"
if ! grep -Fxq "$GATEWAY_CONTAINER" <<<"$NETWORK_MEMBERS"; then
  fail "Traefik is running but is not attached to '$SHARED_NETWORK'."
fi

cat <<EOF2

Host setup completed successfully.

Shared gateway:  ${GATEWAY_CONTAINER}
Shared network:  ${SHARED_NETWORK}
HTTP entrypoint: port 80

Next step, deploy a filial, for example:
  ./deploy.sh 1

With a production SQL dump:
  INIT_SQL_FILE=/srv/dispancer-data/filial1/init_disp.sql ./deploy.sh 1

If Docker on this host requires elevated permissions, use:
  sudo env INIT_SQL_FILE=/srv/dispancer-data/filial1/init_disp.sql ./deploy.sh 1
EOF2
