> **Историческая заметка:** этот файл сохраняет одну из проблем, найденных во время миграции. Актуальная конфигурация находится в корневом `docker-compose.yml`.

## Проблема — конфликт портов у MySQL

Ошибка `EAI_AGAIN db` означает что `api` не может найти контейнер `db` — то есть **db не запустился**. Причина: у всех трёх филиалов в compose прописано:

```yaml
ports:
  - "3306:3306"
```

Порт `3306` на хосте может занять только **один** контейнер. Второй и третий MySQL падают при старте, поэтому их `api` и не может подключиться к `db`.

## Решение — убери проброс порта у db

MySQL нужен только внутри проекта (api обращается к нему по имени `db` через internal-сеть). Наружу его пробрасывать не нужно:

```yaml
services:
  db:
    image: mysql:8.0
    restart: always
    command: --default-authentication-plugin=mysql_native_password
    environment:
      MYSQL_DATABASE: ${MYSQL_DATABASE}
      MYSQL_ROOT_PASSWORD: ${MYSQL_ROOT_PASSWORD}
    # ports:          ← убираем полностью
    #   - "3306:3306" ← каждый филиал пытался занять один и тот же порт
    volumes:
      - legacy_db_data:/var/lib/mysql
      - ./${INIT}:/docker-entrypoint-initdb.d/init.sql
    networks:
      - internal
```

Если всё же нужен доступ к MySQL с хоста (например для отладки), используй динамический порт:

```yaml
ports:
  - "3306"  # Docker сам выберет свободный порт на хосте
```

После правки:

```powershell
./deploy.sh 1
./deploy.sh 2
./deploy.sh 3
```