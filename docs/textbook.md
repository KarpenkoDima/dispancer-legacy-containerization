# От XAMPP до продакшена

> **Исторические учебные заметки.** Кодовые фрагменты ниже показывают этапы эволюции проекта и намеренно сохраняют некоторые старые варианты конфигурации. Для актуального запуска используйте файлы в корне репозитория и [`DEPLOYMENT.ru.md`](DEPLOYMENT.ru.md).
## Практический учебник по контейнеризации legacy-систем

### Для middle-разработчиков, которые хотят делать правильно

---

> Эта книга написана на основе реального рабочего диалога.
> Все ошибки, исправления и тупики — настоящие.
> Именно поэтому она полезнее любого туториала «из чистого листа».

---

## Предисловие

Большинство учебников по Docker показывают идеальный путь: написал Dockerfile,
запустил — работает. В реальности всё иначе. Контейнеры не поднимаются.
Пароли не совпадают. MySQL падает с непонятной ошибкой. Порты конфликтуют.

Эта книга прошла другой путь — через реальный legacy-проект с legacy-кодом,
несколькими филиалами и требованием безопасного хранения паролей.
Каждая глава отвечает на вопрос, который реально возник в процессе работы.

**Кому будет полезна книга:**
- Middle-разработчику, который пишет код, но ещё не занимался DevOps
- Backend-разработчику, которому поручили «завернуть старое приложение в Docker»
- Любому, кто хочет понять разницу между «работает» и «сделано правильно»

**Что вы умеете в конце книги:**
- Контейнеризировать любое legacy Node.js + MySQL приложение
- Разворачивать N изолированных копий одного приложения на одном сервере
- Безопасно хранить пароли без `.env` в git
- Диагностировать и чинить ошибки Docker по логам
- Объяснить коллеге разницу между Docker Secrets и переменными окружения

---

## Содержание

- Глава 1. С чего всё началось: Strangler Fig и зачем контейнеризировать legacy
- Глава 2. Первый Dockerfile: от «работает локально» до образа
- Глава 3. Docker Compose: оркестрация связки Node.js + MySQL
- Глава 4. Мультитенантность: один сервер, много филиалов
- Глава 5. Безопасность: почему .env — это не секреты
- Глава 6. Автоматизация: скрипт деплоя, который делает всё сам
- Глава 7. Диагностика: читаем логи и чиним ошибки
- Глава 8. Безопасный код: SQL-инъекции в legacy-приложении
- Глава 9. Архитектура данных: healthcheck, depends_on и порядок старта
- Глава 10. Что дальше: Strangler Fig на практике

---

## Глава 1. С чего всё началось

### 1.1 Реальная задача

Мне достался compiled Angular frontend
        +
Node.js / Express application server
        +
MySQL.

Несколько отделений использовали отдельные
экземпляры системы.

Node являлся runtime приложения:
- раздавал compiled Angular;
- обслуживал API;
- работал с MySQL.

Поэтому очередная копия означала
очередное runtime-окружение.

Задача: привести всё это к единому виду, развернуть централизованно и подготовить
инфраструктуру для постепенной замены legacy-кода на современный стек (C# + Clean Architecture).

Это типичная задача модернизации legacy-системы. И именно с неё начинается эта книга.

### 1.2 Паттерн Strangler Fig

Когда перед вами стоит legacy-система, первый инстинкт — «переписать всё с нуля».
Это почти всегда плохая идея. Вот почему:

```
Big Bang подход (плохо):
Старая система → [выключить] → [2 года переписывать] → Новая система
                                                          ↑
                                               пользователи ждут 2 года
                                               половина функций сломана
                                               бизнес в панике
```

```
Strangler Fig (хорошо):
Старая система работает → новые части добавляются рядом
                        → роутер переключает трафик по частям
                        → старый код «задушивается» постепенно
                        → бизнес не замечает переход
```

Паттерн назван в честь фигового дерева-душителя: оно оплетает старое дерево снаружи,
и постепенно старое дерево полностью заменяется новым.

**Этапы для нашего проекта:**

```
Этап 1: Контейнеризация legacy (эта книга)
  └─ Node.js + MySQL в Docker
  └─ Один docker-compose.yml на N филиалов
  └─ Traefik как роутер

Этап 2: Новый API рядом (следующий проект)
  └─ C# + Clean Architecture + Dapper
  └─ Контейнер поднимается рядом со старым
  └─ Traefik переключает /api/patients → новый сервис

Этап 3: Выключение legacy
  └─ Когда все эндпоинты переписаны — старый контейнер удаляется
  └─ Пользователи ничего не замечают
```

### 1.3 Почему Docker, а не «просто перенести на сервер»

Вопрос правильный. Давайте ответим честно:

| | XAMPP / прямая установка | Docker |
|---|---|---|
| Воспроизводимость | «У меня работает» | Работает везде одинаково |
| Изоляция филиалов | Ручная, сложная | Встроенная |
| Обновление Node.js | Риск сломать всё | Меняешь строку в Dockerfile |
| Развёртывание нового филиала | Часы | `./deploy.sh 42` |
| Откат | Ручной | `docker compose down && git checkout` |

Docker не серебряная пуля. Но для задачи «N одинаковых изолированных окружений
на одном сервере» — это идеальный инструмент.

---

## Глава 2. Первый Dockerfile

### 2.1 Что такое Dockerfile

Dockerfile — это рецепт приготовления образа. Образ — это снимок файловой системы
с вашим кодом и всеми зависимостями. Контейнер — это запущенный образ.

Аналогия: образ = ISO-файл дистрибутива, контейнер = установленная система.

### 2.2 Наш первый Dockerfile

Вот с чего начал реальный проект:

```dockerfile
FROM node:18-alpine
WORKDIR /usr/src/app
COPY package*.json ./
RUN npm install
COPY . .
EXPOSE 3000
CMD [ "npm", "start" ]
```

Разберём каждую строку:

**`FROM node:18-alpine`**
Базовый образ. `alpine` — урезанный Linux (~5 МБ вместо ~900 МБ).
Правило: всегда указывайте конкретную версию (`18`), а не `latest`.
`latest` сегодня и `latest` через месяц — разные вещи.

**`WORKDIR /usr/src/app`**
Устанавливаем рабочую директорию. Все последующие команды выполняются здесь.
Без этого файлы копируются в корень `/` — хаос.

**`COPY package*.json ./`**
Копируем ТОЛЬКО package.json ПЕРЕД остальным кодом. Зачем?
Docker кэширует слои. Если зависимости не изменились — `npm install`
не запустится повторно при пересборке. Это экономит минуты при каждом деплое.

```
Без разделения:          С разделением:
COPY . .                 COPY package*.json ./   ← кэшируется
RUN npm install          RUN npm install         ← кэшируется если package.json не менялся
                         COPY . .                ← пересобирается только код
```

**`RUN npm install`**

В реальном проекте мы заменили на `npm ci` — это «чистая установка» строго по
`package-lock.json`. Для продакшена правильнее, потому что гарантирует
воспроизводимость: на сервере будут ровно те версии пакетов, что и у вас локально.

```bash
# Разница:
npm install   # обновляет версии в рамках semver (^ ~), изменяет lock-файл
npm ci        # строго по lock-файлу, не изменяет его, падает если lock-файла нет
```

**Первая реальная ошибка проекта:**

`npm ci` упал с ошибкой:
```
npm error: can only install with an existing package-lock.json
```

`package-lock.json` существовал, но лежал в `./psih/public/` — там был
Angular-фронтенд. Dockerfile искал его в `./psih/`.

```
Было (неправильно):        Стало (правильно):
psih/                      psih/
  package.json               package.json
  public/                    package-lock.json  ← сюда
    package-lock.json         public/
                               ...
```

Урок: структура папок имеет значение. Dockerfile знает только то,
что вы явно прописали. «Само подхватится» — не работает.

### 2.3 Безопасность: пользователь node

Первая версия Dockerfile запускала приложение от `root`. Это проблема:
если через уязвимость атакующий получит доступ к процессу внутри контейнера —
он получит root-права.

```dockerfile
# Неправильно (запуск от root):
CMD [ "npm", "start" ]

# Правильно:
RUN chown -R node:node .   # ← точка = текущий WORKDIR (не /app!)
USER node
CMD [ "npm", "start" ]
```

**Вторая реальная ошибка проекта:**

```dockerfile
# Было:
RUN chown -R node:node /app  # ← /app не существует! WORKDIR = /usr/src/app

# Стало:
RUN chown -R node:node .     # ← точка всегда означает текущий WORKDIR
```

### 2.4 Финальный Dockerfile с комментариями

```dockerfile
# Базовый образ: Node.js 18 на Alpine Linux (~50 МБ)
FROM node:18-alpine

WORKDIR /usr/src/app

# Шаг 1: только зависимости (кэшируются отдельно от кода)
COPY ./psih/package*.json ./

# npm ci — строго по lock-файлу, --omit=dev убирает devDependencies
RUN npm ci --omit=dev

# Шаг 2: код приложения (пересобирается при каждом изменении)
COPY ./psih/ ./

# Меняем владельца ПЕРЕД сменой пользователя
RUN chown -R node:node .

# Переключаемся на непривилегированного пользователя
USER node

EXPOSE 3000
CMD [ "npm", "start" ]
```

---

## Глава 3. Docker Compose: первая связка

### 3.1 Зачем Compose

Dockerfile описывает один контейнер. Но наше приложение — это два контейнера:
Node.js API и MySQL. Им нужно:
- знать друг о друге (сетевое взаимодействие)
- запускаться в правильном порядке
- иметь общую конфигурацию

Для этого существует Docker Compose.

### 3.2 Первая версия (из Gemini-диалога)

```yaml
version: '3.8'
services:
  db:
    image: mysql:8.0
    container_name: legacy_mysql
    restart: always
    environment:
      MYSQL_DATABASE: psihdispbaza
      MYSQL_ROOT_PASSWORD: my_secure_password  # ← ПРОБЛЕМА
    ports:
      - "3306:3306"                             # ← ПРОБЛЕМА
  api:
    build: .
    ports:
      - "3000:3000"
    environment:
      DB_HOST: db
      DB_USER: root
      DB_PASSWORD: my_secure_password           # ← ПРОБЛЕМА
      DB_NAME: psihdispbaza
    depends_on:
      - db                                      # ← ПРОБЛЕМА
```

Четыре проблемы в одном файле. Разберём каждую.

### 3.3 Проблема 1: пароль в файле

`MYSQL_ROOT_PASSWORD: my_secure_password` — этот файл обычно попадает в git.
Пароль утекает в историю коммитов навсегда.

**Первое решение — `.env` файл:**

```env
# .env (добавить в .gitignore!)
MYSQL_ROOT_PASSWORD=super_secure_password
DB_PASSWORD=super_secure_password
```

```yaml
# docker-compose.yml
environment:
  MYSQL_ROOT_PASSWORD: ${MYSQL_ROOT_PASSWORD}
  DB_PASSWORD: ${DB_PASSWORD}
```

Compose автоматически читает `.env` и подставляет значения.
Это лучше, чем захардкоженные значения. Но всё ещё не идеально — об этом в главе 5.

### 3.4 Проблема 2: порт 3306 открыт наружу

```yaml
ports:
  - "3306:3306"  # локальный_порт:порт_контейнера
```

Это пробрасывает MySQL на все сетевые интерфейсы хоста. База данных доступна
снаружи. Для многофилиальной системы — катастрофа: все филиалы попытаются занять
порт 3306 на одном сервере → конфликт.

**Правило:** базы данных никогда не должны иметь `ports:`.
Контейнеры в одной сети Docker видят друг друга по имени сервиса без прокидывания портов.

```yaml
# API обращается к БД так:
DB_HOST: db   # "db" = имя сервиса в docker-compose.yml
              # Docker сам разрезолвит в IP контейнера
```

### 3.5 Проблема 3: depends_on не означает «готов»

```yaml
depends_on:
  - db
```

Это означает: «запусти api только после того, как запустится контейнер db».
Не после того, как MySQL будет готов принимать соединения.

MySQL после старта контейнера ещё несколько секунд (или минут, если грузится
тяжёлый дамп) инициализируется. API запустится раньше и упадёт:

```
api    | Error: connect ECONNREFUSED 172.20.0.2:3306
```

**Решение — healthcheck:**

```yaml
db:
  healthcheck:
    test: ["CMD", "mysqladmin", "ping", "-h", "localhost", "--silent"]
    interval: 5s      # проверять каждые 5 сек
    timeout: 3s       # ждать ответа 3 сек
    retries: 12       # до 12 попыток = 1 минута
    start_period: 10s # не считать неудачи первые 10 сек

api:
  depends_on:
    db:
      condition: service_healthy  # ← ждём готовности, а не просто старта
```

Теперь API стартует только когда MySQL реально готов принимать соединения.

### 3.6 Правильная версия docker-compose.yml

```yaml
services:
  db:
    image: mysql:8.0
    restart: always
    environment:
      MYSQL_DATABASE: ${MYSQL_DATABASE}
      MYSQL_ROOT_PASSWORD_FILE: /run/secrets/db_root_password  # секреты (см. гл. 5)
      MYSQL_USER: ${DB_USER}
      MYSQL_PASSWORD_FILE: /run/secrets/db_password
    volumes:
      - legacy_db_data:/var/lib/mysql
      - ./${INIT}:/docker-entrypoint-initdb.d/init.sql       # SQL-дамп при старте
    networks:
      - internal                                              # только внутренняя сеть
    healthcheck:
      test: ["CMD", "mysqladmin", "ping", "-h", "localhost", "--silent"]
      interval: 5s
      timeout: 3s
      retries: 12
      start_period: 10s
    secrets:
      - db_root_password
      - db_password

  api:
    build: .
    restart: always
    environment:
      DB_HOST: ${DB_HOST}
      DB_USER: ${DB_USER}
      DB_NAME: ${DB_NAME}
      DB_PASSWORD_FILE: /run/secrets/db_password              # путь к файлу, не пароль
    depends_on:
      db:
        condition: service_healthy
    networks:
      - internal
      - traefik-public
    secrets:
      - db_password

volumes:
  legacy_db_data:

networks:
  internal:               # изолированная сеть для db ↔ api
  traefik-public:
    external: true        # общая сеть с Traefik

secrets:
  db_root_password:
    file: ./secrets/${FILIAL_ID}_db_root_password.txt
  db_password:
    file: ./secrets/${FILIAL_ID}_db_password.txt
```

---

## Глава 4. Мультитенантность: один сервер, много филиалов

### 4.1 Проблема: как запустить 50 копий одного приложения

Когда нужен один филиал — всё просто: `docker compose up`. Но когда нужно 50?
Каждый со своей БД, своим URL, своими данными?

Наивный подход — 50 разных `docker-compose.yml`. Это 50 файлов, которые надо
синхронно обновлять при каждом изменении. Ужас.

### 4.2 Решение: переменные + проекты

В Docker Compose есть два ключевых механизма:

**Переменные окружения в файле:**
```yaml
# Вместо:
traefik.http.routers.filial7.rule=Host(`filial7.dispancer.local`)

# Пишем:
traefik.http.routers.${FILIAL_ID}.rule=Host(`${FILIAL_ID}.dispancer.local`)
```

Значение `FILIAL_ID` подставляется из `.env` или переменной окружения шелла.

**Флаг `-p` (project):**
```bash
docker compose -p filial7 up -d
docker compose -p filial8 up -d
```

Каждый проект — изолированная «вселенная» с уникальными именами контейнеров,
томов и сетей. `filial7-db-1` и `filial8-db-1` — разные контейнеры с разными данными.

### 4.3 Схема именования ресурсов

```
Проект: filial7

Контейнеры:    filial7-db-1
               filial7-api-1
               filial7-adminer-1

Тома:          filial7_legacy_db_data

Сети:          filial7_internal      ← изолированная сеть этого филиала
               traefik-public        ← общая для всех филиалов
```

Это значит: базы данных filial7 и filial8 физически изолированы.
Даже если получить доступ к контейнеру api filial7 — добраться до БД filial8 нельзя.

### 4.4 Traefik: динамический роутинг по доменам

```
Запрос → filial7.dispancer.local
            ↓
         Traefik читает labels всех контейнеров
            ↓
         Находит контейнер с label:
         traefik.http.routers.filial7.rule=Host(`filial7.dispancer.local`)
            ↓
         Проксирует запрос на порт 3000 этого контейнера
```

Конфигурация в labels контейнера:
```yaml
labels:
  - "traefik.enable=true"
  - "traefik.http.routers.${FILIAL_ID}.rule=Host(`${FILIAL_ID}.dispancer.local`)"
  - "traefik.http.services.${FILIAL_ID}.loadbalancer.server.port=3000"
```

Traefik смотрит на Docker API, видит новые контейнеры, читает их labels
и автоматически обновляет маршруты. Не нужно перезапускать Traefik
при каждом новом филиале — он обнаруживает их сам.

---

## Глава 5. Безопасность: почему .env — это не секреты

### 5.1 Чем плох .env

Вернёмся к вопросу хранения паролей. `.env` лучше, чем хардкод в `docker-compose.yml`,
но всё ещё имеет серьёзные проблемы.

**Способ 1: переменная окружения в контейнере**

```yaml
environment:
  DB_PASSWORD: supersecret
```

Что происходит:
```bash
# Атакующий получил доступ к контейнеру api
cat /proc/1/environ | tr '\0' '\n' | grep DB_PASSWORD
# DB_PASSWORD=supersecret ← пароль виден

docker inspect filial7-api-1
# "Env": ["DB_PASSWORD=supersecret", ...] ← виден без доступа к контейнеру!
```

`docker inspect` — команда без особых привилегий. Любой, кто может запускать
Docker-команды, видит все переменные окружения всех контейнеров.

### 5.2 Docker Secrets: как правильно

Docker Secrets монтируют файл с паролем в контейнер как tmpfs (в памяти).

```
Хост:
  ./secrets/filial7_db_password.txt ← файл с паролем на диске хоста

Docker монтирует:
  /run/secrets/db_password ← внутри контейнера, только в памяти

Приложение читает:
  fs.readFileSync('/run/secrets/db_password', 'utf8').trim()
```

Что получает атакующий при `docker inspect`:
```json
"Env": [
  "DB_HOST=db",
  "DB_USER=appuser",
  "DB_PASSWORD_FILE=/run/secrets/db_password"  ← только путь к файлу
]
```

Пароля нет. Есть только путь. Файл доступен только изнутри работающего контейнера.

### 5.3 MySQL поддерживает _FILE нативно

MySQL официально поддерживает суффикс `_FILE` для переменных окружения:

```yaml
environment:
  MYSQL_ROOT_PASSWORD_FILE: /run/secrets/db_root_password
  MYSQL_PASSWORD_FILE: /run/secrets/db_password
```

MySQL сам откроет эти файлы и возьмёт пароли. Никакого дополнительного кода не нужно.

### 5.4 Почему важен tr -d '\r\n'

Это нюанс, который стоил нескольких часов отладки в реальном проекте.

```
Сценарий (Windows-разработчик, Linux-сервер):

1. openssl rand -hex 16 на Windows
   → пишет в файл: "a3f8c291...\r\n"
                                ^^ Windows-перенос строки

2. MySQL читает файл при инициализации
   → сохраняет пароль: "a3f8c291...\r"
                                    ^ символ \r как часть пароля

3. Node.js читает файл
   → fs.readFileSync().trim() убирает \n
   → получает: "a3f8c291...\r"
   → wait, \r остался!... или нет?

4. Нет, .trim() убирает и \r и \n
   → Node.js получает: "a3f8c291..."

5. Пароли не совпадают → Access Denied
```

На самом деле поведение зависит от того, где запускается openssl и как именно
читается файл. Решение универсальное — просто убирать все концы строк:

```bash
openssl rand -hex 16 | tr -d '\r\n' > password.txt
```

`tr -d '\r\n'` удаляет оба символа из потока. Файл всегда чистый.

### 5.5 Сравнение подходов

```
                  Хардкод   .env   env var   Docker Secrets
─────────────────────────────────────────────────────────
В git?            Да        Нет    Нет        Нет
docker inspect?   Да        Да     Да         Нет
/proc/environ?    Да        Да     Да         Нет
Нужен код?        Нет       Нет    Нет        Да (readFileSync)
MySQL _FILE?      -         -      -          Да, нативно
```

Docker Secrets выигрывает по всем пунктам безопасности.
Цена — несколько строк кода и файл на диске.

---

## Глава 6. Автоматизация: скрипт деплоя

### 6.1 Зачем скрипт

Для одного филиала можно всё делать вручную. Для 50 — нет.
Скрипт должен сам:

1. Создавать пароли (уникальные для каждого филиала)
2. Создавать `.env` с правильными значениями
3. Запускать контейнеры с правильным именем проекта

### 6.2 Эволюция скрипта

**Версия 1.0 (начало проекта):**

```bash
#!/bin/bash
export FILIAL_ID="filial$1"

SECRETS_DIR="./secrets"
mkdir -p "$SECRETS_DIR"

ROOT_PASS_FILE="${SECRETS_DIR}/${FILIAL_ID}_db_root_pass.txt"    # ← имя 1
USER_PASS_FILE="${SECRETS_DIR}/${FILIAL_ID}_db_user_pass.txt"    # ← имя 2

openssl rand -hex 16 > "$ROOT_PASS_FILE"
openssl rand -hex 16 > "$USER_PASS_FILE"

docker compose -p $FILIAL_ID up -d --build
```

Три проблемы этой версии, которые обнаружились сразу:

**Проблема A:** имена файлов (`_root_pass`, `_user_pass`) не совпадали
с тем, что искал `docker-compose.yml` (`_root_password`, `_password`).
Docker падал с «secret file not found».

**Проблема B:** скрипт не создавал `.env` файл. Compose не знал `FILIAL_ID`
и подставлял пустую строку в роутеры и имена секретов.

**Проблема C:** `openssl rand` на Windows записывал `\r\n`.
После первого же деплоя с Windows — `Access Denied` у всех новых филиалов.

**Версия 2.0 (финальная):**

```bash
#!/bin/bash

if [ -z "$1" ]; then
  echo "Использование: ./deploy.sh <номер>"
  exit 1
fi

export FILIAL_ID="filial$1"

# ─── Функции ────────────────────────────────────────────

# Генерирует чистый пароль без \r\n
generate_password() {
  openssl rand -hex 16 | tr -d '\r\n'
}

# Исправляет файл если в нём Windows-переносы
fix_if_crlf() {
  local file="$1"
  if grep -qP '\r' "$file" 2>/dev/null; then
    echo "⚠️  Исправляем Windows-переносы в $file"
    local content
    content=$(tr -d '\r\n' < "$file")
    echo -n "$content" > "$file"
  fi
}

# ─── Блок 1: Секреты ─────────────────────────────────────

SECRETS_DIR="./secrets"
mkdir -p "$SECRETS_DIR"

# Имена совпадают с docker-compose.yml secrets: file:
ROOT_PASS_FILE="${SECRETS_DIR}/${FILIAL_ID}_db_root_password.txt"
USER_PASS_FILE="${SECRETS_DIR}/${FILIAL_ID}_db_password.txt"

if [ ! -f "$ROOT_PASS_FILE" ]; then
  generate_password > "$ROOT_PASS_FILE"
else
  fix_if_crlf "$ROOT_PASS_FILE"
fi

if [ ! -f "$USER_PASS_FILE" ]; then
  generate_password > "$USER_PASS_FILE"
else
  fix_if_crlf "$USER_PASS_FILE"
fi

chmod 700 "$SECRETS_DIR"
chmod 600 "$ROOT_PASS_FILE" "$USER_PASS_FILE"

# ─── Блок 2: .env ────────────────────────────────────────

ENV_FILE=".env"

if [ ! -f "$ENV_FILE" ]; then
  cat > "$ENV_FILE" <<EOF
FILIAL_ID=${FILIAL_ID}
MYSQL_DATABASE=psihdispbaza
DB_HOST=db
DB_USER=appuser
DB_NAME=psihdispbaza
INIT=init.sql
EOF
else
  sed -i "s/^FILIAL_ID=.*/FILIAL_ID=${FILIAL_ID}/" "$ENV_FILE"
fi

# ─── Блок 3: Запуск ──────────────────────────────────────

docker compose -p "$FILIAL_ID" up -d --build
```

### 6.3 Принципы написания деплой-скриптов

**Идемпотентность:** скрипт можно запускать несколько раз — результат тот же.
Если файл уже существует — не перезаписывать. Если контейнер запущен — обновить.

```bash
if [ ! -f "$PASS_FILE" ]; then
  generate_password > "$PASS_FILE"
# не else { generate_password > "$PASS_FILE" }
fi
```

**Явная проверка входных данных:**
```bash
if [ -z "$1" ]; then
  echo "Ошибка: укажите номер филиала"
  exit 1
fi
```

**Единый источник истины для имён:**
Имена файлов секретов в `deploy.sh` и `docker-compose.yml` должны совпадать.
Один шаблон: `${FILIAL_ID}_db_XXX_password.txt` — и нигде больше.

---

## Глава 7. Диагностика: читаем логи и чиним ошибки

### 7.1 Методология диагностики

Когда контейнеры не поднимаются, первый вопрос: **на каком этапе упало?**

```
Этап 1: парсинг docker-compose.yml
  └─ docker compose config    ← видим итоговый конфиг
  └─ симптом: пустые переменные, "variable not set"

Этап 2: сборка образа (Dockerfile)
  └─ docker compose build     ← видим ошибки сборки
  └─ симптом: npm error, COPY не нашёл файл

Этап 3: запуск контейнера
  └─ docker compose up --no-d ← видим ошибки без фонового режима
  └─ симптом: контейнер падает сразу, healthcheck fails

Этап 4: работа приложения
  └─ docker compose logs api  ← логи после старта
  └─ симптом: Access Denied, Connection Refused
```

### 7.2 Реальные ошибки этого проекта и их диагностика

---

**Ошибка 1: `FILIAL_ID variable is not set`**

```
level=warning msg="The "FILIAL_ID" variable is not set. Defaulting to a blank string."
```

Диагноз: запущен `docker compose up` напрямую, без `deploy.sh`.
Переменная `FILIAL_ID` не установлена → пути к секретам: `./secrets/_db_password.txt`.

Решение: всегда через `./deploy.sh N`. Или вручную:
```bash
export FILIAL_ID=filial7
docker compose -p filial7 up -d
```

---

**Ошибка 2: `unknown variable 'mysql-native-password=ON'`**

```
[ERROR] unknown variable 'mysql-native-password=ON'.
[ERROR] Aborting
```

Диагноз: в `docker-compose.yml` в секции `command:` прописан флаг,
который не поддерживается MySQL 8.0.45.

```yaml
# Было (устарело в 8.0.34+):
command: --mysql-native-password=ON

# Стало (убрать совсем):
# command: ...
```

Почему это вообще было? Исторически Node.js-драйверы не поддерживали
`caching_sha2_password` (новый плагин аутентификации MySQL 8).
Флаг заставлял MySQL использовать старый `mysql_native_password`.
Драйвер `mysql2 >= 3.x` давно поддерживает новый плагин. Флаг не нужен.

---

**Ошибка 3: `MYSQL_USER="root" cannot be used for root user`**

```
[ERROR]: MYSQL_USER="root", MYSQL_USER and MYSQL_PASSWORD are for configuring
a regular user and cannot be used for the root user
```

Диагноз: в `.env` стоит `DB_USER=root`. Это значение подставилось в `MYSQL_USER`.
MySQL запрещает создавать обычного пользователя с именем root через эту переменную —
root уже существует.

Решение: использовать отдельного пользователя для приложения:
```env
DB_USER=appuser  # ← не root
```

Это ещё и правильно с точки зрения безопасности: приложение не должно
подключаться к БД от root.

---

**Ошибка 4: `Access denied for user 'appuser'` (после правильного пароля)**

```
Ошибка БД (/users): Access denied for user 'appuser'@'172.20.0.3' (using password: YES)
```

Симптом обманчив: пароль «правильный», но не принимается.

Диагностика:
```bash
# Смотрим на файл через xxd
xxd ./secrets/filial7_db_password.txt
# ...3166 6130 3064 0d0a    ← 0d = \r, 0a = \n !
```

Диагноз: файл создан на Windows, содержит `\r\n`.
MySQL записал пароль с `\r`, Node.js прочитал без него (или наоборот).

Решение:
```bash
# Удалить старые файлы (MySQL уже использовал их при инициализации тома)
rm ./secrets/filial7_db_password.txt ./secrets/filial7_db_root_password.txt

# Пересоздать контейнеры ВМЕСТЕ С ТОМОМ
docker compose -p filial7 down -v   # -v удаляет volume с данными БД

./deploy.sh 7  # скрипт создаст чистые файлы
```

Почему нужен `-v`? MySQL инициализирует БД при первом старте, если том пустой.
Если том уже существует — `init.sql` не запускается, пользователи не пересоздаются.
Старый пароль «с \r» навсегда в базе, пока не удалить том.

---

**Ошибка 5: `/bin/sh: RUN: not found` в Dockerfile**

```
#9 0.248 /bin/sh: RUN: not found
```

Диагноз: `RUN RUN npm install` — два слова `RUN`.

```dockerfile
# Было:
RUN RUN npm install --omit=dev  # ← опечатка при ручном редактировании

# Стало:
RUN npm install --omit=dev
```

Урок: ошибки в Dockerfile бывают просто опечатками. Читайте сообщение
буквально: `RUN: not found` = shell пытается выполнить команду с именем `RUN`.

### 7.3 Команды для диагностики

```bash
# Итоговый конфиг после подстановки переменных
docker compose -p filial7 config

# Статус контейнеров
docker compose -p filial7 ps -a

# Логи конкретного сервиса
docker compose -p filial7 logs db
docker compose -p filial7 logs api

# Следить за логами в реальном времени
docker compose -p filial7 logs -f api

# Зайти внутрь контейнера
docker compose -p filial7 exec api sh

# Проверить переменные окружения внутри контейнера
docker compose -p filial7 exec api env | grep DB
```

---

## Глава 8. Безопасный код: SQL-инъекции в legacy

### 8.1 Что было в оригинальном коде

```javascript
// Оригинальный код (legacy)
app.post('/add', function(req, res){
  let query = [req.body];
  let keys = [], values = [];

  for (let [key, value] of Object.entries(query[0])){
    keys.push(key);
    values.push(`'${value}'`);  // ← УЯЗВИМОСТЬ
  }

  let sql = `INSERT INTO users (${keys}) VALUES (${values})`;  // ← УЯЗВИМОСТЬ
  connection.query(sql, function(err, result) { ... });
});
```

### 8.2 Как выглядит атака

Допустим, пользователь отправляет POST /add с таким телом:
```json
{
  "name": "Вася',1); DROP TABLE users; --"
}
```

Итоговый SQL:
```sql
INSERT INTO users (name) VALUES ('Вася',1); DROP TABLE users; --')
```

MySQL выполнит `INSERT`, затем `DROP TABLE users`. База потеряна.

### 8.3 Параметризованные запросы

Решение — не вставлять значения в строку запроса, а передавать их отдельно:

```javascript
// Было (уязвимо):
const sql = `INSERT INTO users (${keys}) VALUES (${values})`;
connection.query(sql, callback);

// Стало (безопасно):
const sql = 'INSERT INTO users SET ?';
connection.query(sql, [req.body], callback);
// mysql2 экранирует все значения автоматически
```

`mysql2` при передаче `?`-плейсхолдеров:
1. Экранирует одинарные кавычки
2. Экранирует спецсимволы
3. Проверяет типы данных

Атака с `DROP TABLE` превратится в безвредную строку `'Вася\',1); DROP TABLE users; --'`.

### 8.4 Особый случай: имена таблиц

Имена таблиц нельзя передать через `?`-плейсхолдер. `mysql2` параметризует только значения.

```javascript
// Нельзя:
const sql = 'SELECT * FROM ?';
connection.query(sql, ['users'], callback);  // ← не работает

// Нужно валидировать вручную:
const { location } = req.query;

if (!/^[a-zA-Z0-9_]+$/.test(location)) {
  return res.status(400).json({ error: "Недопустимое имя таблицы" });
}

// После валидации — безопасно вставлять в строку через backtick
const sql = `SELECT * FROM \`${location}\``;
```

Regex `^[a-zA-Z0-9_]+$` разрешает только буквы, цифры и подчёркивание.
Никаких пробелов, кавычек, точек с запятой — SQL-инъекция невозможна.

### 8.5 Исправленные маршруты

```javascript
// POST /add — добавление записи
app.post('/add', (req, res) => {
  const data = req.body;
  connection.query('INSERT INTO users SET ?', [data], (err) => {
    if (err) return res.status(500).json({ success: false });
    res.json({ success: true });
  });
});

// PATCH /add?location=users&id=5 — обновление записи
app.patch('/add', (req, res) => {
  const { location, id } = url.parse(req.url, true).query;

  // Валидируем имя таблицы
  if (!location || !/^[a-zA-Z0-9_]+$/.test(location)) {
    return res.status(400).json({ error: "Недопустимое имя таблицы" });
  }
  if (!id || isNaN(Number(id))) {
    return res.status(400).json({ error: "Недопустимый id" });
  }

  // Строим SET через плейсхолдеры
  const fields = Object.keys(req.body).map(k => `\`${k}\` = ?`).join(', ');
  const values = [...Object.values(req.body), Number(id)];

  connection.query(
    `UPDATE \`${location}\` SET ${fields} WHERE id = ?`,
    values,
    (err) => {
      if (err) return res.status(500).json({ success: false });
      res.json({ success: true });
    }
  );
});
```

---

## Глава 9. Архитектура данных и Node.js

### 9.1 Connection Pool vs единственное соединение

В оригинальном коде было:
```javascript
const connection = mysql.createConnection({ ... });
connection.connect();
```

`createConnection` — одно соединение. Если оно падает (timeout, перезапуск MySQL)
— приложение перестаёт работать до рестарта.

```javascript
// Правильно: пул соединений
const connection = mysql.createPool({
  host: ...,
  user: ...,
  password: ...,
  waitForConnections: true,   // ждать соединения если все заняты
  connectionLimit: 10,        // максимум 10 одновременных соединений
  queueLimit: 0               // очередь не ограничена
});
```

Пул:
- Переиспользует соединения (не создаёт новое на каждый запрос)
- Автоматически переподключается при разрыве
- Ограничивает нагрузку на MySQL (`connectionLimit`)

### 9.2 Порядок объявлений в index.js

В оригинальном коде маршруты были объявлены ДО создания пула соединений.
JavaScript это позволяет (функции в замыкании), но это плохой стиль
и потенциальный источник ошибок.

```javascript
// Правильный порядок:

// 1. Подключение к БД (сначала)
const connection = mysql.createPool({ ... });

// 2. Middleware
app.use(cors());
app.use(express.json());

// 3. API маршруты
app.get('/users', ...);
app.post('/add', ...);

// 4. Статика (ПОСЛЕ API-маршрутов!)
app.use(express.static(path.join(__dirname, 'public')));
app.get('*', (req, res) => res.sendFile(...));  // ← wildcard ВСЕГДА последним

// 5. Запуск сервера
app.listen(port, ...);
```

Почему статика — последней? Маршрут `app.get('*', ...)` перехватывает ВСЕ GET-запросы.
Если поставить его до `/users` — запрос `GET /users` вернёт `index.html` Angular-приложения.

### 9.3 Обработка ошибок: fail fast

```javascript
// Было: тихая ошибка
const getDbPassword = () => {
  if (process.env.DB_PASSWORD_FILE) {
    return fs.readFileSync(process.env.DB_PASSWORD_FILE, 'utf8').trim();
  }
  // если переменной нет — возвращает undefined
  // приложение запускается, но каждый запрос к БД падает
}

// Стало: явная ошибка при старте
const getDbPassword = () => {
  const passwordFile = process.env.DB_PASSWORD_FILE;

  if (!passwordFile) {
    console.error("❌ DB_PASSWORD_FILE не задан");
    process.exit(1);  // ← сразу останавливаемся с понятным сообщением
  }

  try {
    return fs.readFileSync(passwordFile, 'utf8').trim();
  } catch (err) {
    console.error(`❌ Не удалось прочитать файл: ${passwordFile}`);
    console.error(err.message);
    process.exit(1);
  }
};
```

Принцип: **Fail Fast**. Если приложение не может запуститься в правильном состоянии
— лучше упасть сразу с понятным сообщением, чем работать в поломанном состоянии.

---

## Глава 10. Что дальше: Strangler Fig на практике

### 10.1 Что мы построили

```
Итоговая архитектура:

Хост-сервер
├── Traefik (один, общий)
│   └── Слушает :80
│   └── Маршрутизирует по Host: заголовку
│
├── filial1 (docker compose проект)
│   ├── api (Node.js, порт 3000)
│   ├── db  (MySQL, внутри сети)
│   └── adminer (веб-интерфейс к БД)
│
├── filial7 (docker compose проект)
│   ├── api
│   ├── db
│   └── adminer
│
└── filial42 (docker compose проект)
    └── ...
```

Развернуть новый филиал: `./deploy.sh 43` — 30 секунд.

### 10.2 Следующий этап: новый API рядом

По паттерну Strangler Fig, теперь можно начать писать новый API (C# или что угодно)
и постепенно переключать на него маршруты через Traefik:

```yaml
# Traefik конфигурация для переключения /api/patients
# на новый C# сервис:
labels:
  - "traefik.http.routers.patients-new.rule=Host(`filial7.dispancer.local`) && PathPrefix(`/api`)"
  - "traefik.http.routers.patients-new.priority=10"  # приоритет выше
```

Старый Node.js продолжает обрабатывать остальные маршруты.
Новый C# — только `/api/*`. Пользователи ничего не замечают.

### 10.3 Чек-лист «сделано правильно»

```
Безопасность:
☑ Пароли в Docker Secrets, не в env
☑ БД не имеет открытых портов наружу
☑ Приложение работает от непривилегированного пользователя
☑ SQL-запросы параметризованы
☑ Имена таблиц валидируются regex
☑ devDependencies не в production-образе

Надёжность:
☑ healthcheck + condition: service_healthy
☑ Connection Pool вместо одиночного соединения
☑ Fail Fast при отсутствии конфигурации
☑ restart: always на всех сервисах

Автоматизация:
☑ Один скрипт деплоя для всех филиалов
☑ Идемпотентный скрипт (можно запускать повторно)
☑ Автогенерация уникальных паролей
☑ Автосоздание .env

Изоляция:
☑ Каждый филиал — отдельный docker compose проект (-p)
☑ Изолированная сеть internal для db ↔ api
☑ БД разных филиалов физически изолированы
```

---

## Приложение А: Полная структура файлов

```
J:.
│
├── deploy.sh              ← единственный файл для запуска
├── docker-compose.yml     ← шаблон (одинаков для всех филиалов)
├── Dockerfile             ← сборка Node.js образа
├── init.sql               ← SQL-дамп структуры БД
├── .env                   ← создаётся deploy.sh, в .gitignore
├── .gitignore
│   └── содержит: .env, secrets/, *.sql, node_modules/
│
├── psih/                  ← исходный код
│   ├── index.js
│   ├── package.json
│   ├── package-lock.json  ← должен быть здесь (не в public/)
│   └── public/            ← Angular-сборка (статика)
│
└── secrets/               ← только в .gitignore, никогда в git
    ├── filial1_db_root_password.txt
    ├── filial1_db_password.txt
    └── filialN_...
```

## Приложение Б: Справочник команд

```bash
# Запустить/обновить филиал
./deploy.sh 7

# Остановить (данные сохранить)
docker compose -p filial7 down

# Удалить вместе с данными БД
docker compose -p filial7 down -v

# Статус контейнеров
docker compose -p filial7 ps

# Логи
docker compose -p filial7 logs db
docker compose -p filial7 logs api
docker compose -p filial7 logs -f api   # следить в реальном времени

# Итоговый конфиг (для диагностики)
docker compose -p filial7 config

# Зайти внутрь контейнера
docker compose -p filial7 exec api sh

# Дамп базы
docker compose -p filial7 exec db mysqldump \
  -u root -p"$(cat ./secrets/filial7_db_root_password.txt)" \
  psihdispbaza > backup.sql

# Восстановить из дампа
docker compose -p filial7 exec -T db \
  mysql -u root -p"$(cat ./secrets/filial7_db_root_password.txt)" \
  psihdispbaza < backup.sql

# Зашифровать папку secrets
tar -czf - ./secrets/ | openssl enc -aes-256-cbc -pbkdf2 \
  -out secrets_backup.tar.gz.enc

# Список всех запущенных филиалов
docker ps --format "table {{.Names}}\t{{.Status}}" | grep filial
```

## Приложение В: Типичные ошибки — шпаргалка

| Сообщение | Причина | Решение |
|-----------|---------|---------|
| `variable is not set` | Нет FILIAL_ID в окружении | Запускать через `./deploy.sh N` |
| `unknown variable 'mysql-native-password'` | Устаревший флаг command: | Удалить строку command: из db |
| `MYSQL_USER="root" cannot be used` | DB_USER=root в .env | Заменить на appuser |
| `Access denied` (пароль верный) | `\r\n` в файле пароля | `rm secrets/filialN_*.txt && down -v && deploy.sh N` |
| `npm ci` требует lock-файл | lock-файл не там | Переместить в `psih/package-lock.json` |
| `RUN: not found` | `RUN RUN ...` в Dockerfile | Убрать лишнее `RUN` |
| `chown: /app: No such file` | Неверный путь в chown | Заменить `/app` на `.` |
| Контейнеры пустые в `ps` | Ошибка парсинга compose | `docker compose config` для диагностики |
| `Connection refused` при старте API | API стартовал раньше MySQL | healthcheck + condition: service_healthy |

---

*Книга написана на основе реального проекта контейнеризации legacy-системы.*
*Все ошибки, диалоги и решения — настоящие.*
