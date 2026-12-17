# Legacy Dispancer — подробное руководство по развёртыванию

## Содержание

1. [Что делает этот проект](#1-что-делает-этот-проект)
2. [Архитектура](#2-архитектура)
3. [Структура проекта](#3-структура-проекта)
4. [Требования](#4-требования)
5. [Быстрый старт](#5-быстрый-старт)
6. [Как устроены секреты](#6-как-устроены-секреты)
7. [Как работает деплой](#7-как-работает-деплой)
8. [Управление филиалами](#8-управление-филиалами)
9. [Работа с базой данных](#9-работа-с-базой-данных)
10. [Частые ошибки и решения](#10-частые-ошибки-и-решения)
11. [Безопасность](#11-безопасность)
12. [Что не делать](#12-что-не-делать)

---

## 1. Что делает этот проект

> **Граница ответственности:** Angular frontend, Node.js API-контракт и исходная схема БД — унаследованный legacy. Этот проект демонстрирует контейнеризацию, изоляцию экземпляров, маршрутизацию и автоматизацию развёртывания.

Проект контейнеризирует legacy Node.js + MySQL приложение (диспансер) и разворачивает
его отдельно для каждого филиала. Каждый филиал получает:

- свою базу данных MySQL (изолированную, с отдельным паролем)
- свой API-контейнер (Node.js)
- свой URL: `http://filialN.dispancer.local`
- опциональный веб-интерфейс к БД (profile `tools`): `http://filialN-adminer.dispancer.local`

Все филиалы работают на одном сервере и делят общий Traefik (роутер).

---

## 2. Архитектура

```
Интернет / Локальная сеть
         │
         ▼
   ┌──────────────┐
   │   Traefik    │  ← единый вход, слушает :80
   │  (роутер)    │  ← читает Docker labels с контейнеров
   └──────┬───────┘
          │ смотрит на Host: заголовок
    ┌─────┴──────┐
    │            │
filial1.*    filial7.*   ...
    │            │
┌───┴───┐    ┌───┴───┐
│  API  │    │  API  │   ← Node.js, порт 3000
│  db   │    │  db   │   ← MySQL, порт 3306 (только внутри)
│adminer│    │adminer│   ← веб-интерфейс к БД
└───────┘    └───────┘

Каждый блок = отдельный Docker Compose project (`-p filialN`)
Каждый project = собственные контейнеры, named volume и private network. Это silo / tenant-per-stack deployment, а не tenant-aware application.
```

**Сети:**
- `internal` — создаётся отдельно для каждого филиала и помечена `internal: true`. БД подключена только к ней; API подключён также к общей сети Traefik.
- `traefik-public` — общая сеть edge-router. API подключён всегда; Adminer — только при запуске profile `tools`. БД в эту сеть не подключается.

---

## 3. Структура проекта

```text
.
├── setup-host.sh              ← один раз готовит host: shared network + Traefik
├── deploy.sh                  ← разворачивает один filial stack
├── backup.sh                  ← дамп БД одного филиала (gzip, ротация)
├── docker-compose.yml         ← один шаблон для всех филиалов
├── Dockerfile                 ← образ inherited Node.js workload
├── .env.example               ← пример несекретной конфигурации
├── .gitattributes             ← единые LF/CRLF правила
├── .dockerignore              ← исключает secrets/docs/dumps из image context
├── db/
│   ├── init-demo.sql          ← только synthetic demo data
│   └── 010-app-grants.sh      ← при первой инициализации сужает права appuser до DML
├── psih/                      ← inherited legacy application
│   ├── index.js
│   ├── package.json
│   ├── package-lock.json      ← зафиксированные версии зависимостей (npm ci)
│   └── public/                ← sanitized Angular build
├── secrets/
│   └── .gitkeep               ← реальные пароли никогда не коммитятся
└── traefik-gateway/
    └── docker-compose.yml     ← общий edge router
```

### Важные правила

- Production SQL dump хранится **вне Git** и передаётся через `INIT_SQL_FILE=/secure/path/file.sql`.
- Public repository содержит только `db/init-demo.sql` с синтетическими записями.
- `.env.filialN` и `secrets/*.txt` создаются локально и игнорируются Git.
- Унаследованный `package-lock.json` был рассинхронизирован с `package.json`, поэтому он заменён свежесгенерированным `psih/package-lock.json`; образ собирается через `npm ci --omit=dev` строго по зафиксированным версиям.

---

## 4. Требования

На сервере должны быть установлены:

- Docker Engine 24+
- Docker Compose Plugin (не отдельный `docker-compose`, а `docker compose`)
- `setup-host.sh` запускается один раз: создаёт общую сеть `traefik-public` и поднимает Traefik gateway
- `openssl` (для генерации паролей)

На клиентских машинах (для доступа по `.local` доменам):

В файл `hosts` добавить строку:
```
# Windows: C:\Windows\System32\drivers\etc\hosts
# Linux/Mac: /etc/hosts
192.168.X.X    filial1.dispancer.local filial1-adminer.dispancer.local
192.168.X.X    filial7.dispancer.local filial7-adminer.dispancer.local
```
Где `192.168.X.X` — IP сервера.

---

## 5. Быстрый старт

```bash
# Клонируем репозиторий
git clone <url> dispancer
cd dispancer

# Один раз готовим Docker-host: создаём traefik-public и запускаем Traefik
./setup-host.sh

# Если Docker доступен только через sudo:
# sudo ./setup-host.sh

# Запускаем филиалы
./deploy.sh 1
./deploy.sh 7

# Если для филиала используется внешний production dump и нужен sudo:
# sudo env INIT_SQL_FILE=/srv/dispancer-data/filial1/init_disp.sql ./deploy.sh 1
```

После запуска:
- Приложение: `http://filial7.dispancer.local`
- Adminer по умолчанию не запускается. Для maintenance: `./deploy.sh 7 --tools`.

---

## 6. Как устроены секреты

### Проблема с .env

Если передавать пароль через переменную окружения:
```yaml
environment:
  DB_PASSWORD: supersecret   # ← ПЛОХО
```

Пароль будет виден:
- в выводе `docker inspect <контейнер>`
- в файле `/proc/1/environ` внутри контейнера (любой процесс может прочитать)
- в логах, если приложение случайно напечатает `process.env`

### Как работают Docker Secrets

```yaml
# docker-compose.yml
services:
  api:
    environment:
      DB_PASSWORD_FILE: /run/secrets/db_password   # передаём только ПУТЬ к файлу
    secrets:
      - db_password                                 # монтируем сам файл

secrets:
  db_password:
    file: ./secrets/filial7_db_password.txt         # читаем с диска хоста
```

Docker монтирует файл внутрь контейнера как `/run/secrets/db_password`.
Файл виден только процессам этого контейнера. В `docker inspect` — не отображается.

Node.js сам читает файл:
```js
const password = fs.readFileSync(process.env.DB_PASSWORD_FILE, 'utf8').trim();
```

MySQL тоже поддерживает суффикс `_FILE` нативно:
```yaml
MYSQL_ROOT_PASSWORD_FILE: /run/secrets/db_root_password
MYSQL_PASSWORD_FILE: /run/secrets/db_password
```
MySQL сам откроет файл и возьмёт пароль из него — никакого дополнительного кода не нужно.

### Именование файлов секретов

Шаблон: `secrets/{FILIAL_ID}_db_{тип}_password.txt`

```
secrets/filial7_db_root_password.txt   ← пароль root для MySQL
secrets/filial7_db_password.txt        ← пароль пользователя appuser
```

Имена в `deploy.sh` и `docker-compose.yml` должны совпадать. Если они разные —
Docker не найдёт файл и контейнер не запустится.

### Почему важно не иметь \r\n в файлах паролей

На Windows `openssl rand` записывает в файл пароль с `\r\n` в конце.
MySQL записывает пароль с `\r` (как часть строки).
Node.js `.trim()` удаляет завершающие пробельные символы, включая `\r` и `\n`. Тем не менее deployment script нормализует secret-файлы заранее, чтобы одинаково работать после переноса между Windows и Linux.

Решение в `deploy.sh`:
```bash
openssl rand -hex 16 | tr -d '\r\n' > "$PASS_FILE"
```
`tr -d '\r\n'` удаляет оба символа — файл всегда чистый.

---

## 7. Как работает деплой

`setup-host.sh` выполняется **один раз на сервере** до первого filial deployment:

1. проверяет доступ к Docker daemon и наличие Compose plugin;
2. создаёт общую external network `traefik-public`, если её ещё нет;
3. валидирует `traefik-gateway/docker-compose.yml`;
4. запускает единый `traefik-gateway`;
5. проверяет, что gateway работает и подключён к `traefik-public`.

После этого каждый filial можно добавлять независимо через `deploy.sh`.

`./deploy.sh 7` делает следующее по порядку:

**Шаг 1 — Устанавливает переменную:**
```bash
export FILIAL_ID="filial7"
```
Эта переменная подставляется в `docker-compose.yml` везде где написано `${FILIAL_ID}`.

**Шаг 2 — Создаёт файлы паролей** (если их ещё нет):
```
secrets/filial7_db_root_password.txt  ← 32 случайных hex-символа
secrets/filial7_db_password.txt       ← 32 случайных hex-символа
```
Если файлы уже есть — проверяет их на Windows-переносы строк и исправляет.
Права: каталог `700`; secret-файлы `644`, потому что file-backed Compose secret монтируется read-only и должен читаться непривилегированным `node` внутри контейнера. Каталог `700` не даёт другим host-пользователям пройти к файлам.

**Шаг 3 — Создаёт отдельный `.env.filialN`:**
```env
FILIAL_ID=filial7
MYSQL_DATABASE=psihdispbaza
DB_HOST=db
DB_USER=appuser
DB_NAME=psihdispbaza
INIT_SQL_FILE=./db/init-demo.sql
```
Каждый филиал получает отдельный env-файл, поэтому управление несколькими Compose projects не зависит от последнего запущенного филиала.

**Шаг 4 — Запускает контейнеры:**
```bash
docker compose --env-file .env.filial7 -p filial7 up -d --build
```
Флаг `-p filial7` создаёт изолированный проект. Каждый филиал — отдельный проект
со своими контейнерами, томами и сетями, даже при одном `docker-compose.yml`.

### Порядок старта контейнеров

```
db запускается → healthcheck проверяет mysqladmin ping каждые 5 сек
                → через ~15-30 сек MySQL готов
                → только тогда стартует api
                → adminer не стартует без profile `tools`
```

Без `healthcheck` + `condition: service_healthy` API запускался раньше БД
и падал с `Connection refused` на первых запросах.

---

## 8. Управление филиалами

### Запустить новый филиал
```bash
./deploy.sh 3
```

### Остановить филиал (данные сохраняются)
```bash
docker compose --env-file .env.filial7 -p filial7 down
```

### Удалить филиал вместе с данными БД
```bash
docker compose --env-file .env.filial7 -p filial7 down -v
# -v удаляет Docker volumes (данные MySQL)
# Файлы паролей в secrets/ остаются — удалите вручную если нужно
```

### Перезапустить после изменения кода
```bash
./deploy.sh 7
# --build в скрипте пересобирает образ автоматически
```

### Посмотреть статус всех контейнеров филиала
```bash
docker compose --env-file .env.filial7 -p filial7 ps
```

### Посмотреть логи
```bash
docker compose --env-file .env.filial7 -p filial7 logs db      # логи MySQL
docker compose --env-file .env.filial7 -p filial7 logs api     # логи Node.js
docker compose --env-file .env.filial7 -p filial7 logs -f api  # следить в реальном времени
```

### Список всех запущенных филиалов
```bash
docker ps --format "table {{.Names}}\t{{.Status}}" | grep filial
```

---

## 9. Работа с базой данных

### Веб-интерфейс (Adminer)

Сначала запустить tools profile: `./deploy.sh 7 --tools`, затем открыть `http://filial7-adminer.dispancer.local`.

Данные для входа:
- Система: MySQL
- Сервер: `db`
- Логин: `appuser`
- Пароль: содержимое файла `secrets/filial7_db_password.txt`
- База данных: `psihdispbaza`

Вход под `root` через Adminer невозможен намеренно: `root` существует только как `root@localhost` (`MYSQL_ROOT_HOST=localhost`).

### Права пользователя БД

| Учётная запись | Откуда | Права |
|---|---|---|
| `appuser@%` | API, Adminer | только `SELECT, INSERT, UPDATE, DELETE` на `psihdispbaza` |
| `root@localhost` | только изнутри контейнера `db` | полные (бэкап, восстановление, миграции) |

Для **новых** volume это настраивается автоматически (`MYSQL_ROOT_HOST` и `db/010-app-grants.sh`). Init-скрипты MySQL выполняются только на пустом volume, поэтому на **уже развёрнутых** филиалах права нужно один раз сузить вручную:

```bash
docker compose --env-file .env.filial7 -p filial7 exec -T db bash -c \
  'mysql --defaults-extra-file=<(printf "[client]\nuser=root\npassword=%s\n" "$(cat /run/secrets/db_root_password)")' <<'SQL'
REVOKE ALL PRIVILEGES ON `psihdispbaza`.* FROM 'appuser'@'%';
GRANT SELECT, INSERT, UPDATE, DELETE ON `psihdispbaza`.* TO 'appuser'@'%';
DROP USER IF EXISTS 'root'@'%';
FLUSH PRIVILEGES;
SQL
```

Команда идемпотентна и не требует перезапуска API.

### Подключение через терминал
```bash
docker compose --env-file .env.filial7 -p filial7 exec db \
  mysql -u appuser -p"$(cat ./secrets/filial7_db_password.txt)" psihdispbaza
```

### Резервное копирование: `backup.sh`

```bash
sudo ./backup.sh 7
# ==> Dumping filial7 to /var/backups/dispancer/filial7/filial7_20261217-023000.sql.gz
#     OK: 1.2M
```

Скрипт:
- делает консистентный дамп (`--single-transaction`) без остановки API;
- читает пароль root внутри контейнера, пароль не попадает в `ps` и историю shell;
- сжимает дамп, проверяет gzip и маркер `-- Dump completed`, и только потом переименовывает файл из `.partial`;
- создаёт каталоги и файлы с правами `700`/`600`;
- удаляет дампы этого филиала старше `BACKUP_KEEP_DAYS` (по умолчанию 14; `0` отключает удаление).

Каталог задаётся через `BACKUP_DIR` (по умолчанию `/var/backups/dispancer`). Храните бэкапы **вне репозитория** и копируйте их на другой носитель: бэкап на том же диске не спасает от потери сервера.

Ежедневно по cron (`sudo crontab -e`):

```cron
30 2 * * * /opt/DispancerToContainer/backup.sh 1 >>/var/log/dispancer-backup.log 2>&1
35 2 * * * /opt/DispancerToContainer/backup.sh 2 >>/var/log/dispancer-backup.log 2>&1
```

### Восстановить из бэкапа

Дамп содержит `CREATE DATABASE`/`USE`, поэтому имя БД указывать не нужно. Восстановление перезаписывает таблицы `users` и `archive`; перед ним сделайте свежий `./backup.sh 7`.

```bash
gunzip -c /var/backups/dispancer/filial7/filial7_20261217-023000.sql.gz \
  | docker compose --env-file .env.filial7 -p filial7 exec -T db bash -c \
    'mysql --defaults-extra-file=<(printf "[client]\nuser=root\npassword=%s\n" "$(cat /run/secrets/db_root_password)")'
```

`-T` обязателен: без него Docker выделяет TTY и портит поток данных.

### Сохранить пароли в зашифрованный архив
```bash
# Зашифровать (запросит пароль от архива)
tar -czf - ./secrets/ | openssl enc -aes-256-cbc -pbkdf2 \
  -out secrets_backup_$(date +%Y%m%d).tar.gz.enc

# Расшифровать
openssl enc -d -aes-256-cbc -pbkdf2 \
  -in secrets_backup_20260419.tar.gz.enc | tar -xzf -
```

---

## 10. Частые ошибки и решения

### `The "FILIAL_ID" variable is not set`
```
level=warning msg="The "FILIAL_ID" variable is not set."
```
Причина: запускаете `docker compose up` напрямую, без `deploy.sh`.
Решение: всегда запускайте через `./deploy.sh <номер>`.
Или вручную: `docker compose --env-file .env.filial7 -p filial7 up -d`.

---

### `unknown variable 'mysql-native-password=ON'`
Причина: в `docker-compose.yml` в секции `command:` прописан этот флаг.
MySQL 8.0.34+ его не поддерживает.
Решение: удалить строку `command:` из сервиса `db` полностью.
Драйвер `mysql2 >= 3.x` работает с `caching_sha2_password` без всяких флагов.

---

### `MYSQL_USER="root" ... cannot be used for the root user`
Причина: в `.env.filialN` прописано `DB_USER=root`, и это значение подставилось в
`MYSQL_USER: ${DB_USER}`. MySQL запрещает создавать обычного пользователя с именем `root`.
Решение: в `.env.filialN` установить `DB_USER=appuser`.
После этого: `docker compose --env-file .env.filialN -p filialN down -v && ./deploy.sh N`

---

### `Access denied for user 'appuser'` (пароль правильный)
Причина: Windows-переносы строк `\r\n` в файле пароля.
При CRLF один из компонентов может интерпретировать завершающий `\r` как часть пароля, а Node.js `.trim()` его уберёт → значения перестанут совпадать.
Решение:
```bash
rm ./secrets/filialN_db_password.txt ./secrets/filialN_db_root_password.txt
docker compose --env-file .env.filialN -p filialN down -v
./deploy.sh N
```
Скрипт создаст новые файлы без `\r` через `tr -d '\r\n'`.

---

### Обновление зависимостей и `package-lock.json`
Образ собирается через `npm ci`, поэтому версии берутся строго из `psih/package-lock.json`. Чтобы осознанно обновить зависимости:
```bash
cd ./psih
npm install --package-lock-only
npm run check
cd ..
```

После проверки (`./deploy.sh N`, `curl -f http://filialN.dispancer.local/health/ready`) закоммитьте обновлённый `package-lock.json`. Не переносите старый lock из legacy snapshot.

### API в состоянии `unhealthy`, в логах `PUBLIC_KEY_RETRIEVAL_NOT_ALLOWED`
MySQL 8 использует `caching_sha2_password`. Без TLS драйвер `mysql2` 3.x должен запросить RSA-ключ сервера, а по умолчанию это запрещено. В `psih/index.js` пул создаётся с `allowPublicKeyRetrieval: true`; это допустимо, потому что БД доступна только из приватной сети `internal` филиала. Не удаляйте эту опцию без перехода на TLS-подключение к БД.

---

### `RUN RUN npm install` — двойной RUN в Dockerfile
Причина: опечатка при ручном редактировании Dockerfile.
Ошибка в логах: `/bin/sh: RUN: not found`
Решение: в Dockerfile строка должна быть `RUN npm install`, без второго `RUN`.

---

### Контейнеры не создаются, `docker compose ps` пустой
Причина: ошибка при разборе `docker-compose.yml` (переменные, синтаксис).
Диагностика:
```bash
docker compose --env-file .env.filialN -p filialN config   # итоговый конфиг после подстановки
docker compose --env-file .env.filialN -p filialN up       # без -d, чтобы видеть ошибки
```

---

### `chown: /app: No such file or directory` в Dockerfile
Причина: `WORKDIR /usr/src/app`, но `chown` написан для `/app`.
Решение: использовать `.` вместо абсолютного пути:
```dockerfile
RUN chown -R node:node .   # . = текущий WORKDIR
```

---

## 11. Безопасность

> Public GitHub version не содержит production SQL/JSON exports или реальных медицинских записей. Старую Git-историю с такими файлами нельзя зеркалировать в публичный репозиторий.

### Что сделано правильно

- Пароли хранятся в файлах (`secrets/`), а не в `.env` или образе
- БД не пробрасывает порты наружу — доступна только внутри сети `internal`
- API запускается от непривилегированного пользователя `node` (не root)
- Приложение подключается к БД от `appuser`, у которого есть только `SELECT/INSERT/UPDATE/DELETE`
- `root` доступен только как `root@localhost` изнутри контейнера БД
- API работает с `NODE_ENV=production` и общим обработчиком ошибок: stack trace не уходит клиенту
- значения полей принимаются только скалярные (строка/число/boolean/null), лишние поля отклоняются
- PATCH/DELETE несуществующей записи возвращают `404`, а не ложный успех
- зависимости зафиксированы `package-lock.json` и ставятся через `npm ci`
- есть `backup.sh` с проверкой целостности и ротацией; CI проверяет, что дамп создаётся
- значения SQL-запросов параметризованы
- dynamic table names ограничены allowlist `users/archive`
- writable columns ограничены allowlist
- `devDependencies` не попадают в production-образ (`--omit=dev`)

### Что хранить где

| Данные | Где хранить | Почему |
|--------|-------------|--------|
| Пароли БД | `secrets/*.txt` | Не попадают в env, образ, логи |
| Конфигурация | `.env.filialN` | Локальная runtime-конфигурация, не в git |
| Исходный код | git | Без паролей и секретов |
| Дампы БД | `BACKUP_DIR` вне репозитория + копия на другом носителе | Содержат чувствительные данные |
| Бекап секретов | Password manager или зашифрованный архив | На случай потери сервера |

### .gitignore — обязательные строки
```
.env*
!.env.example
secrets/
*.sql
node_modules/
```

---

## 12. Что не делать

**Не запускать `docker compose up` напрямую** — без `deploy.sh` переменная
`FILIAL_ID` не установлена, секреты не будут найдены.

**Не добавлять `secrets/` в git** — пароли утекут в историю коммитов навсегда.

**Не прописывать пароль в `environment:`** — он будет виден в `docker inspect`.

**Не использовать одни и те же пароли для разных филиалов** — скрипт генерирует
уникальные пароли автоматически, не подменяйте их вручную.

**Не коммитить рассинхронизированный lock-файл.** `package-lock.json` должен соответствовать `package.json`, иначе `npm ci` при сборке образа завершится ошибкой. Обновляйте lock только вместе с проверкой приложения.

**Не открывать порт 3306 наружу** — секция `ports:` у сервиса `db` должна
отсутствовать. БД должна быть доступна только внутри сети `internal`.

**Не запускать контейнеры от root** — в Dockerfile обязательно `USER node`
после `RUN chown -R node:node .`
