# Legacy Dispancer Containerization

**Centralized deployment of an inherited Angular + Node.js + MySQL healthcare application using Docker Compose and Traefik.**

> This repository demonstrates the **infrastructure modernization layer** around an inherited legacy application. The original Angular frontend, Node.js API contract and MySQL schema were inherited; the modernization work focuses on containerization, centralized deployment, isolation and routing.

[Русское руководство по развёртыванию](docs/DEPLOYMENT.ru.md) · [Учебная лаборатория (упражнения)](docs/LEARNING_LAB.ru.md) · [Legacy limitations](docs/LEGACY_LIMITATIONS.md) · [Security notes](SECURITY.md) · [Publishing checklist](docs/PUBLISHING.md)

## Why this project exists

The legacy system was previously installed as separate copies for several departments. Each copy required its own Node.js runtime, database and local environment, which made deployment, updates and troubleshooting unnecessarily expensive.

### Before

```text
Department 1                 Department 2                 Department 3
┌─────────────────┐         ┌─────────────────┐         ┌─────────────────┐
│ Angular build   │         │ Angular build   │         │ Angular build   │
│ Node.js runtime │         │ Node.js runtime │         │ Node.js runtime │
│ MySQL           │         │ MySQL           │         │ MySQL           │
│ local config    │         │ local config    │         │ local config    │
└─────────────────┘         └─────────────────┘         └─────────────────┘
```

### After

```text
                         One Linux server
                               │
                          ┌────▼────┐
                          │ Traefik │
                          └────┬────┘
              ┌────────────────┼────────────────┐
              │                │                │
        filial1 stack     filial2 stack     filial7 stack
        ┌───────────┐     ┌───────────┐     ┌───────────┐
        │ Node API  │     │ Node API  │     │ Node API  │
        │ MySQL     │     │ MySQL     │     │ MySQL     │
        │ own volume│     │ own volume│     │ own volume│
        │ own net   │     │ own net   │     │ own net   │
        └───────────┘     └───────────┘     └───────────┘
```

The result is a **silo / tenant-per-stack deployment model**: every department keeps a separate application instance, MySQL database, persistent Docker volume and private network, while all HTTP traffic enters through one shared Traefik gateway.

The deployment model has been validated with **two filial stacks running simultaneously on the same Docker host**.

## Modernization scope

| Inherited legacy | Modernization layer |
|---|---|
| Pre-built Angular frontend | Container image and centralized hosting |
| Node.js/Express API | Container lifecycle, healthchecks and graceful shutdown |
| Existing MySQL schema | One isolated database + volume per filial |
| Existing business behavior | Preserved without a big-bang rewrite |
| Separate local installations | One Docker host with multiple Compose projects |
| Manual routing/ports | Host-based routing through shared Traefik |
| Local credentials/configuration | Per-filial generated secret files |
| Production database dumps | Kept outside Git; read-only mount, applied only to an empty volume |

Phase 1 intentionally solves the **operational problem first** instead of rewriting the legacy application.

## Architecture

```text
                           CLIENTS
                              │
                 filial1.dispancer.local
                 filial2.dispancer.local
                              │
                              ▼
                    ┌─────────────────┐
                    │     Traefik     │
                    │ shared gateway  │
                    │     :80         │
                    └────────┬────────┘
                             │
                      traefik-public
                   ┌─────────┴─────────┐
                   │                   │
             filial1-api         filial2-api
                   │                   │
           private internal     private internal
                   │                   │
             filial1-db          filial2-db
                   │                   │
             DB volume #1        DB volume #2
```

Important properties:

- Traefik is started **once per Docker host**.
- Every filial is a separate Docker Compose project (`-p filialN`).
- Every filial has its own private network and persistent MySQL volume.
- MySQL port `3306` is **not published** on the host.
- Only the API is connected to the shared `traefik-public` network.
- Real database dumps and generated passwords stay outside Git.

## Repository layout

```text
.
├── .github/workflows/ci.yml
├── db/
│   ├── init-demo.sql             # sanitized schema + synthetic demo data
│   └── 010-app-grants.sh         # first-init: least-privilege DB grants
├── docs/
│   ├── DEPLOYMENT.ru.md
│   ├── LEARNING_LAB.ru.md       # hands-on exercises: break → diagnose → fix
│   ├── LEGACY_LIMITATIONS.md
│   ├── MIGRATION_STORY.ru.md
│   ├── ProblemWithPorts.md
│   ├── PUBLISHING.md
│   └── textbook.md
├── psih/                         # inherited legacy workload
│   ├── index.js
│   ├── package.json
│   ├── package-lock.json         # pinned dependencies (npm ci)
│   └── public/                   # pre-built Angular frontend
├── secrets/
│   └── .gitkeep                  # real secret files are ignored
├── traefik-gateway/
│   └── docker-compose.yml
├── Dockerfile
├── docker-compose.yml
├── setup-host.sh                 # one-time host preparation
├── deploy.sh                     # deploy one isolated filial
└── backup.sh                     # verified, rotated DB dump of one filial
```

# Deployment example — Dispancer 1

The example below shows the normal first deployment of one real filial.

Assume:

```text
Docker server IP: 192.168.1.10
Filial number:    1
Public name:      filial1.dispancer.local
SQL dump:         /srv/dispancer-data/filial1/init_disp.sql
```

## 1. Clone the repository

```bash
git clone <repository-url> DispancerToContainer
cd DispancerToContainer
```

## 2. Prepare the Docker host — once

Run this only once on the server:

```bash
sudo ./setup-host.sh
```

The script:

1. checks Docker and Docker Compose;
2. creates the shared Docker network `traefik-public` if necessary;
3. starts the shared `traefik-gateway` container;
4. verifies that Traefik is connected to the shared network.

Check:

```bash
sudo docker ps --filter name=traefik-gateway
sudo docker network inspect traefik-public
```

Expected infrastructure:

```text
traefik-gateway
      │
      └── traefik-public
```

You do **not** run `setup-host.sh` again for every filial.

## 3. Keep the real database dump outside Git

Example:

```text
/srv/dispancer-data/filial1/init_disp.sql
```

Recommended layout:

```text
/srv/dispancer-data/
├── filial1/
│   └── init_disp.sql
├── filial2/
│   └── init_disp.sql
└── filial7/
    └── init_disp.sql
```

The public repository contains only `db/init-demo.sql` with synthetic demo data.

## 4. Deploy Dispancer 1

If Docker requires root permissions:

```bash
sudo env \
  INIT_SQL_FILE=/srv/dispancer-data/filial1/init_disp.sql \
  ./deploy.sh 1
```

If the current user has access to the Docker daemon:

```bash
INIT_SQL_FILE=/srv/dispancer-data/filial1/init_disp.sql \
./deploy.sh 1
```

`deploy.sh` will automatically:

1. create the filial ID `filial1`;
2. generate separate root and application DB passwords;
3. create `.env.filial1`;
4. validate the Compose configuration;
5. create the `filial1` Compose project;
6. initialize MySQL from the supplied SQL file on the first database start;
7. wait until MySQL is healthy;
8. start the Node.js API;
9. wait for the API readiness healthcheck.

## 5. Passwords

Passwords are generated automatically on the first deployment:

```text
secrets/
├── filial1_db_root_password.txt
└── filial1_db_password.txt
```

Meaning:

```text
filial1_db_root_password.txt  -> MySQL root password
filial1_db_password.txt       -> appuser password used by the Node.js API
```

You normally do **not** need to enter these passwords manually.

To view the application DB password for maintenance:

```bash
sudo cat secrets/filial1_db_password.txt
```

The files under `secrets/` and generated `.env.filial1` are ignored by Git.

## 6. Configure the client name

Traefik routes by the HTTP hostname:

```text
filial1.dispancer.local
```

For a quick test, add this on the client PC:

```text
192.168.1.10    filial1.dispancer.local
```

Windows hosts file:

```text
C:\Windows\System32\drivers\etc\hosts
```

Linux hosts file:

```text
/etc/hosts
```

For normal LAN operation, prefer a local DNS record instead of editing every workstation:

```text
filial1.dispancer.local -> 192.168.1.10
filial2.dispancer.local -> 192.168.1.10
filial7.dispancer.local -> 192.168.1.10
```

All names point to the **same server IP**. Traefik selects the correct filial stack from the `Host` header.

## 7. Open Dispancer 1

```text
http://filial1.dispancer.local
```

No Node.js, MySQL or application runtime is required on the client workstation. The client only needs a browser and network access to the Docker server.

## 8. Verify the filial

```bash
sudo docker compose \
  --env-file .env.filial1 \
  -p filial1 \
  ps
```

Typical result:

```text
filial1-db-1     db    running (healthy)
filial1-api-1    api   running (healthy)
```

Health endpoints through Traefik:

```bash
curl -f http://filial1.dispancer.local/health/live
curl -f http://filial1.dispancer.local/health/ready
```

Both should return HTTP `200`.

## 9. Optional Adminer

Adminer is deliberately not started during a normal deployment.

Start the maintenance profile when needed:

```bash
sudo env \
  INIT_SQL_FILE=/srv/dispancer-data/filial1/init_disp.sql \
  ./deploy.sh 1 --tools
```

Add a DNS/hosts entry:

```text
192.168.1.10    filial1-adminer.dispancer.local
```

Open:

```text
http://filial1-adminer.dispancer.local
```

Connection parameters:

```text
System:   MySQL
Server:   db
User:     appuser
Password: contents of secrets/filial1_db_password.txt
Database: psihdispbaza
```

Adminer should be enabled only for controlled maintenance. `appuser` can only read and modify rows (`SELECT/INSERT/UPDATE/DELETE`); MySQL `root` exists only as `root@localhost` inside the DB container, so it cannot log in through Adminer.

> Filials deployed before this hardening keep their old grants, because MySQL init scripts only run on an empty volume. Apply the one-time SQL from [DEPLOYMENT.ru.md → «Права пользователя БД»](docs/DEPLOYMENT.ru.md#права-пользователя-бд).

## 10. Backups

```bash
sudo ./backup.sh 1
# -> /var/backups/dispancer/filial1/filial1_YYYYmmdd-HHMMSS.sql.gz
```

The dump is consistent (`--single-transaction`), verified before it is kept, stored with `600` permissions and rotated after `BACKUP_KEEP_DAYS` (default 14). Override the location with `BACKUP_DIR=/path`. Schedule it with cron and copy the files to another machine. Restore instructions: [DEPLOYMENT.ru.md](docs/DEPLOYMENT.ru.md#восстановить-из-бэкапа).

# Deploying the second filial

The shared Traefik gateway is already running, so only the new filial stack is created.

Prepare its SQL file:

```text
/srv/dispancer-data/filial2/init_disp.sql
```

Deploy:

```bash
sudo env \
  INIT_SQL_FILE=/srv/dispancer-data/filial2/init_disp.sql \
  ./deploy.sh 2
```

Add DNS/hosts:

```text
192.168.1.10    filial2.dispancer.local
```

Open:

```text
http://filial2.dispancer.local
```

Now both isolated stacks run through the same Traefik gateway:

```text
                         traefik-gateway
                               │
                        traefik-public
                    ┌──────────┴──────────┐
                    │                     │
              filial1-api           filial2-api
                    │                     │
           filial1 private net    filial2 private net
                    │                     │
              filial1-db            filial2-db
                    │                     │
               volume #1             volume #2
```

The databases are independent.

# Demo deployment

For a demonstration without a production dump, simply run:

```bash
sudo ./setup-host.sh
sudo ./deploy.sh 1
```

`deploy.sh` will use:

```text
db/init-demo.sql
```

which contains synthetic data only.

# Important operational notes

## SQL initialization runs only for an empty MySQL volume

The file passed through `INIT_SQL_FILE` is used by MySQL's initialization process only when the database data directory is empty.

Changing `INIT_SQL_FILE` later does **not** automatically overwrite an existing database volume.

## Do not use `down -v` casually

This command deletes the filial's persistent database volume:

```bash
docker compose --env-file .env.filial1 -p filial1 down -v
```

Use it only when you intentionally want to destroy that database instance and have a verified backup if the data matters.

A normal stop that preserves the database is:

```bash
docker compose --env-file .env.filial1 -p filial1 down
```

## Production data must stay outside Git

Do not commit:

```text
production SQL dumps
medical exports
.env.filial*
secrets/*.txt
backup archives
```

The public repository should contain only code, configuration templates and synthetic demo data.

## Security boundary

This repository improves deployment and isolation, but it does not claim that the inherited application itself is a modern secure healthcare backend.

Known legacy limitations include:

- no modern application-level authentication/authorization (the UI password prompt is client-side only);
- legacy list endpoints return complete tables rather than paginated data;
- the sample gateway currently uses HTTP;
- Adminer is intended only for controlled maintenance;
- Traefik's Docker socket is a privileged infrastructure boundary.

See [SECURITY.md](SECURITY.md) and [docs/LEGACY_LIMITATIONS.md](docs/LEGACY_LIMITATIONS.md).

# Strangler Fig roadmap

Phase 1 stabilizes the inherited workload:

```text
legacy installations
        ↓
Docker
        ↓
tenant-per-stack
        ↓
Traefik
        ↓
centralized operations
```

A later phase can introduce ASP.NET Core next to the legacy Node API and migrate endpoints gradually:

```text
                         Traefik
                            │
                ┌───────────┴───────────┐
                │                       │
          legacy Node API        ASP.NET Core API
                │                       │
                └───────────┬───────────┘
                            │
                          MySQL
```

This avoids a risky big-bang rewrite while preserving the operational improvements already achieved.

## Repository history note

The public GitHub version should start from a **new sanitized Git history**. Do not mirror an old repository that previously contained production dumps, credentials or medical exports.

## License / publishing rights

The application code is inherited legacy software. Before publishing a public fork or derivative, verify that you are authorized to publish the inherited source and bundled frontend assets.
