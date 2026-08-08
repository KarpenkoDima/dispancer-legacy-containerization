# Publishing the sanitized GitHub repository

This directory is designed to start a **new public Git history**. Do not add the old `.git` directory from the inherited/private repository.

## 0. Before publishing

Mandatory gates:

1. Revoke/rotate any runner token or DB credentials that were ever copied into shared archives.
2. Confirm you are allowed to publish the inherited Node/Angular source and bundled frontend assets.
3. Confirm the repository contains synthetic data only.

Useful check:

```bash
find . -type f \
  \( -name 'psihDispBaza*.json' \
     -o -name 'backup_*.sql' \
     -o -path './secrets/*.txt' \
     -o -name '.env' \) -print
```

Expected output: empty.

## 1. Regenerate the dependency lock

The inherited lock file did not match `package.json`, so it was deliberately removed from the sanitized snapshot.

On a machine with normal access to the npm registry:

```bash
cd psih
npm install
npm run check
cd ..
```

After validating the application, commit the generated `psih/package-lock.json` and change the Dockerfile dependency step to:

```dockerfile
COPY ./psih/package*.json ./
RUN npm ci --omit=dev --no-audit --no-fund \
    && npm cache clean --force
```

## 2. Smoke-test Docker locally

```bash
docker compose -f traefik-gateway/docker-compose.yml up -d
./deploy.sh 1
```

Add the test hostname to your hosts file and verify:

```bash
curl -f http://filial1.dispancer.local/health/live
curl -f http://filial1.dispancer.local/health/ready
```

Then clean the demo stack:

```bash
docker compose --env-file .env.filial1 -p filial1 down -v
```

## 3. Start a new Git history

```bash
rm -rf .git
git init -b main
git add .
git commit -m "feat: publish sanitized legacy containerization case study"
```

Do not connect this public repository to the old GitLab history if that history contained real medical exports or credentials.

## 4. GitHub metadata

Recommended repository name:

```text
DispancerToContainer
```

Recommended description:

```text
Containerization and centralized deployment of an inherited Angular/Node.js/MySQL application using Docker Compose and Traefik with isolated per-department stacks.
```

Recommended topics:

```text
docker
docker-compose
traefik
legacy-modernization
nodejs
mysql
devops
strangler-fig
self-hosted
```

## Suggested portfolio classification

**Tier B+ — Engineering / Legacy Modernization project.**

It can become a Tier A candidate if the repository is fully sanitized, the deployment is verified, and the real operational story can be described without exposing sensitive organizational or patient information.
