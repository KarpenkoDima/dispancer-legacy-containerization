#!/usr/bin/env bash
set -Eeuo pipefail

usage() {
  cat <<'USAGE'
Usage: ./backup.sh <filial-number>

Creates a consistent gzip-compressed logical dump of one filial database:
  ${BACKUP_DIR}/filialN/filialN_YYYYmmdd-HHMMSS.sql.gz

Environment overrides:
  BACKUP_DIR=/var/backups/dispancer   where dumps are stored (outside Git!)
  BACKUP_KEEP_DAYS=14                 delete this filial's dumps older than N days
                                      (0 disables cleanup)

Example (cron, every night at 02:30):
  30 2 * * * /opt/DispancerToContainer/backup.sh 1 >>/var/log/dispancer-backup.log 2>&1
USAGE
}

if [[ $# -ne 1 ]]; then
  usage
  exit 2
fi

FILIAL_NUMBER="$1"
if [[ ! "$FILIAL_NUMBER" =~ ^[0-9]+$ ]]; then
  echo "Error: filial number must contain digits only." >&2
  exit 2
fi

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"

FILIAL_ID="filial${FILIAL_NUMBER}"
ENV_FILE="${SCRIPT_DIR}/.env.${FILIAL_ID}"
BACKUP_DIR="${BACKUP_DIR:-/var/backups/dispancer}"
BACKUP_KEEP_DAYS="${BACKUP_KEEP_DAYS:-14}"
TARGET_DIR="${BACKUP_DIR}/${FILIAL_ID}"

if [[ ! "$BACKUP_KEEP_DAYS" =~ ^[0-9]+$ ]]; then
  echo "Error: BACKUP_KEEP_DAYS must be a non-negative integer." >&2
  exit 2
fi

if [[ ! -f "$ENV_FILE" ]]; then
  echo "Error: $ENV_FILE not found. Has ${FILIAL_ID} been deployed with ./deploy.sh ${FILIAL_NUMBER}?" >&2
  exit 1
fi

COMPOSE=(docker compose --env-file "$ENV_FILE" -p "$FILIAL_ID")

if [[ -z "$("${COMPOSE[@]}" ps -q --status running db)" ]]; then
  echo "Error: database container of ${FILIAL_ID} is not running." >&2
  exit 1
fi

umask 077
mkdir -p "$TARGET_DIR"

STAMP="$(date +%Y%m%d-%H%M%S)"
FINAL="${TARGET_DIR}/${FILIAL_ID}_${STAMP}.sql.gz"
PARTIAL="${FINAL}.partial"
trap 'rm -f "$PARTIAL"' EXIT

echo "==> Dumping ${FILIAL_ID} to ${FINAL}"
# The root password is read inside the container and passed through a temporary
# defaults file, so it never appears in a process list or on the host.
# --single-transaction gives a consistent InnoDB snapshot without locking the API.
# shellcheck disable=SC2016  # expanded inside the container, not here
"${COMPOSE[@]}" exec -T db bash -c '
  exec mysqldump \
    --defaults-extra-file=<(printf "[client]\nuser=root\npassword=%s\n" "$(cat /run/secrets/db_root_password)") \
    --single-transaction --routines --triggers --events \
    --no-tablespaces --set-gtid-purged=OFF \
    --default-character-set=utf8mb4 \
    --databases "$MYSQL_DATABASE"
' | gzip -9 > "$PARTIAL"

# Verify: valid gzip and mysqldump reached its normal end.
gzip -t "$PARTIAL"
LAST_LINE="$(gzip -dc "$PARTIAL" | tail -n 1)"
if [[ "$LAST_LINE" != "-- Dump completed"* ]]; then
  echo "Error: dump looks incomplete; keeping nothing." >&2
  exit 1
fi

mv "$PARTIAL" "$FINAL"
trap - EXIT
echo "    OK: $(du -h "$FINAL" | cut -f1)"

if [[ "$BACKUP_KEEP_DAYS" -gt 0 ]]; then
  find "$TARGET_DIR" -maxdepth 1 -type f -name "${FILIAL_ID}_*.sql.gz" \
    -mtime "+${BACKUP_KEEP_DAYS}" -print -delete \
    | sed 's/^/    removed old backup: /'
fi
