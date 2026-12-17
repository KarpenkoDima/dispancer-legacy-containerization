#!/usr/bin/env bash
# shellcheck shell=bash
# Sourced by the official MySQL entrypoint after 001-init.sql, only when the data
# volume is initialized for the first time. The entrypoint has already created
# MYSQL_USER with ALL PRIVILEGES on MYSQL_DATABASE; the legacy API only needs DML,
# so narrow the grant to least privilege.
#
# For volumes created before this script existed, see docs/DEPLOYMENT.ru.md
# ("Права пользователя БД").

if [[ ! "${MYSQL_DATABASE:-}" =~ ^[A-Za-z0-9_]+$ || ! "${MYSQL_USER:-}" =~ ^[A-Za-z0-9_]+$ ]]; then
  echo "010-app-grants.sh: MYSQL_DATABASE/MYSQL_USER missing or contain unexpected characters" >&2
  exit 1
fi

mysql_note "Restricting '${MYSQL_USER}' to SELECT, INSERT, UPDATE, DELETE on '${MYSQL_DATABASE}'"
docker_process_sql --database=mysql <<SQL
REVOKE ALL PRIVILEGES ON \`${MYSQL_DATABASE}\`.* FROM '${MYSQL_USER}'@'%';
GRANT SELECT, INSERT, UPDATE, DELETE ON \`${MYSQL_DATABASE}\`.* TO '${MYSQL_USER}'@'%';
FLUSH PRIVILEGES;
SQL
