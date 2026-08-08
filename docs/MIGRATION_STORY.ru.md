# DispancerToContainer
## История перевода унаследованного медицинского приложения в Docker

## 1. Что мне досталось

Мне досталось уже существующее приложение для работы с базой пациентов диспансера.

Я не проектировал исходную систему и не выбирал её технологический стек. Несколько отделений уже использовали отдельные копии этого приложения.

Технически приложение состояло из:

```text
Angular frontend
       +
Node.js / Express
       +
MySQL
```

Но здесь есть важная особенность.

Исходников нормального Angular-проекта у меня фактически уже не было. Мне достался **скомпилированный Angular build**.

В каталоге `public/` находились готовые файлы:

```text
public/
├── index.html
├── main.073f0270aecfd3eaabea.js
├── runtime.a7776e3340e8bff19888.js
├── polyfills.703317bff01a80b2dc1d.js
├── styles.525b7b888461df636339.css
├── assets/
├── fonts
└── изображения
```

То есть это уже результат примерно такого процесса:

```text
Angular source
      ↓
ng build
      ↓
HTML + CSS + JavaScript bundles
```

Но исходного Angular workspace:

```text
src/
angular.json
tsconfig.json
components/
services/
modules/
```

у меня не было.

Я получил именно готовый legacy artifact.

---

# 2. Зачем тогда был нужен Node.js

Здесь есть важное техническое уточнение.

Сам скомпилированный Angular не требует Node.js на компьютере пользователя.

Браузер умеет выполнять:

```text
HTML
CSS
JavaScript
```

самостоятельно.

Проблема была в другом.

В существующем приложении **Node.js являлся частью runtime системы**.

Express:

1. отдавал скомпилированный Angular;
2. предоставлял API;
3. обращался к MySQL.

Архитектура выглядела примерно так:

```text
Browser
   │
   │ HTTP
   ▼
Node.js / Express
   │
   ├───────────────┐
   │               │
   ▼               ▼
Angular static     API
public/*           /users
                  /archive
                  /add
                  ...
                    │
                    ▼
                   MySQL
```

В коде это видно по двум частям.

Express обслуживает API:

```javascript
app.get('/users', ...);
app.get('/archive', ...);
app.post('/add', ...);
app.patch('/add', ...);
app.delete('/users', ...);
```

А затем тот же процесс Express раздаёт frontend:

```javascript
app.use(express.static(path.join(__dirname, 'public')));

app.get('*', (req, res) => {
    res.sendFile(
        path.join(__dirname, 'public', 'index.html')
    );
});
```

Поэтому Node.js здесь был не development-инструментом для Angular.

Он был **application server**.

---

# 3. Как система эксплуатировалась до контейнеризации

Несколько отделений использовали отдельные копии приложения.

Практически это означало:

```text
Отделение №1
│
├── legacy application
├── Node.js
├── MySQL / база
└── конфигурация


Отделение №2
│
├── ещё одна копия приложения
├── ещё один Node.js
├── своя база
└── своя конфигурация


Отделение №3
│
├── ещё одна копия приложения
├── Node.js
├── своя база
└── конфигурация
```

В зависимости от конкретного старого способа установки могли присутствовать и другие элементы web/database environment. Точный старый deployment Apache из переданного архива установить нельзя, поэтому принципиально важными здесь являются подтверждённые зависимости:

```text
Node.js
MySQL
compiled Angular application
```

Главная проблема была в том, что **одна логическая программа размножалась вместе со всем своим runtime-окружением**.

Новое отделение означало новую установку.

---

# 4. В чём была настоящая проблема

Проблемой для меня был даже не старый JavaScript.

Проблема была эксплуатационная.

Если существует одна программа и несколько отделений, не хочется получать:

```text
1 филиал
    =
1 Node runtime
+
1 установка приложения
+
1 database environment


2 филиала
    =
2 Node runtime
+
2 установки приложения
+
2 database environment


5 филиалов
    =
5 отдельных окружений
```

Это создаёт множество точек обслуживания.

Нужно следить:

- установлен ли Node.js;
- какая версия Node;
- установлены ли npm dependencies;
- запущен ли Express;
- работает ли MySQL;
- где находится база;
- какая конфигурация используется;
- как запускается приложение после перезагрузки;
- какой экземпляр относится к какому отделению;
- как обновлять несколько одинаковых копий.

Получается классическая проблема:

> приложение работает, но способ его эксплуатации плохо масштабируется.

---

# 5. Что было нужно пользователю

Пользователю не нужен Node.js.

Пользователь не должен думать:

```text
запущен ли npm?
какая версия Node?
работает ли Express?
где MySQL?
```

Пользователь хочет:

```text
открыть программу
        ↓
работать с пациентами
```

То есть на рабочем месте в идеале должен остаться только:

```text
Browser
```

Вся инфраструктура должна находиться где-то централизованно.

Так появилась первая основная цель проекта:

> убрать runtime legacy-системы с рабочих мест и перенести исполнение нескольких экземпляров на один управляемый сервер.

---

# 6. Почему я не стал сразу переписывать приложение

Можно было сказать:

```text
Node.js старый
Angular исходников нет
API плохой
MySQL legacy

→ перепишем всё
```

Например:

```text
Node.js
   ↓
ASP.NET Core

Angular build
   ↓
React / Blazor / новый Angular

MySQL
   ↓
новая схема БД
```

Но это был бы совершенно другой проект.

Система уже использовалась.

В ней была существующая бизнес-логика и реальные данные.

Полная перепись сразу создавала бы огромный риск:

```text
legacy поведение
       ↓
надо полностью понять
       ↓
воспроизвести
       ↓
протестировать
       ↓
мигрировать данные
       ↓
перевести пользователей
```

И всё это ради решения проблемы, которая первоначально звучала гораздо проще:

> мне неудобно обслуживать несколько одинаковых установок.

Поэтому я выбрал более прагматичный путь.

---

# 7. Первый архитектурный принцип

Не менять сначала бизнес-логику.

Изменить **способ доставки и эксплуатации приложения**.

Получилась последовательность:

```text
Legacy application
       ↓
не переписываем
       ↓
фиксируем runtime
       ↓
контейнеризируем
       ↓
централизуем
       ↓
автоматизируем
```

То есть сначала:

> сделать legacy управляемым.

И только потом:

> решать, стоит ли его переписывать.

Это был первый этап legacy modernization.

---

# 8. Почему для этого подошёл Docker

До Docker фактически существовало требование:

```text
машина должна быть подготовлена под приложение
```

Нужно поставить:

```text
Node.js
npm packages
database
configuration
```

Docker позволяет развернуть зависимость в другую сторону:

```text
application image
       │
       ├── нужный Node runtime
       ├── приложение
       └── зависимости
```

То есть теперь не сервер подстраивается под Node-приложение.

Само приложение приносит свой runtime.

---

# 9. Первый Dockerfile

Появился Dockerfile для Node.js приложения.

Логика примерно следующая:

```dockerfile
FROM node:22-alpine

WORKDIR /usr/src/app

COPY ./psih/package*.json ./

RUN npm install --omit=dev

COPY ./psih/ ./

USER node

EXPOSE 3000

CMD ["node", "index.js"]
```

После этого Node.js уже не требуется устанавливать непосредственно на машину, где работает экземпляр приложения.

Node находится внутри image.

Модель становится:

```text
Docker Host
    │
    ▼
Container
    │
    ├── Node.js
    ├── Express
    ├── compiled Angular
    └── npm dependencies
```

---

# 10. Почему Angular не пришлось выделять отдельно

В современной архитектуре можно было сделать:

```text
Nginx
  ↓
Angular

ASP.NET / Node
  ↓
API
```

Но для первого этапа это было бы лишним изменением legacy.

Существующее Express-приложение уже умело:

```text
отдавать Angular
+
обслуживать API
```

Поэтому я сохранил его поведение.

Получился один application container:

```text
Node container
│
├── Express
│
├── API
└── compiled Angular
```

Это снижало риск.

Я не менял способ взаимодействия Angular с backend.

---

# 11. Следующей зависимостью была база

Одного application container мало.

Node должен обращаться к MySQL.

Можно было оставить MySQL установленным прямо на host.

Получилось бы:

```text
Docker
 └── Node

Host
 └── MySQL
```

Но тогда deployment оставался бы наполовину ручным.

Поэтому следующим шагом база тоже была перенесена в контейнер.

---

# 12. Появление Docker Compose

Теперь необходимо запускать уже два связанных сервиса:

```text
api
db
```

Это естественная задача Docker Compose.

Compose описывает систему:

```text
Application stack
│
├── api
│   └── Node.js
│
└── db
    └── MySQL
```

Условно:

```yaml
services:

  api:
    build: .
    depends_on:
      - db

  db:
    image: mysql
```

И вместо последовательной ручной установки появляется:

```bash
docker compose up -d
```

---

# 13. Docker DNS решил ещё одну проблему

До контейнеризации приложение могло зависеть от конкретного адреса базы:

```text
localhost
192.168.x.x
```

Но в Compose сервис базы имеет имя:

```yaml
db:
```

Docker предоставляет встроенный DNS.

Поэтому приложение обращается:

```text
DB_HOST=db
```

Получается:

```text
api container
     │
     │ TCP
     ▼
   db:3306
     │
     ▼
MySQL container
```

IP контейнера знать вообще не нужно.

---

# 14. Почему порт MySQL не нужен снаружи

Если MySQL используется только Node-приложением, публиковать:

```text
3306
```

в локальную сеть нет необходимости.

То есть вместо:

```yaml
ports:
  - "3306:3306"
```

база существует только в Docker network.

Получаем:

```text
LAN
 │
 │ X
 ▼
MySQL


Node container
 │
 │ internal Docker network
 ▼
MySQL
```

Это одновременно:

- уменьшает attack surface;
- исключает конфликт DB ports;
- упрощает networking;
- скрывает database service от обычных клиентов.

---

# 15. Но один Compose stack ещё не решал основную задачу

Мне нужно было запустить несколько **независимых копий** одной системы.

Например:

```text
Диспансер 1
Диспансер 2
Диспансер 7
```

Причём у каждого должна остаться собственная база.

Я не хотел объединять существующие базы и внедрять в старую систему какой-нибудь:

```text
TenantId
```

Это потребовало бы изменения приложения и схемы данных.

---

# 16. Почему отдельная база каждого филиала была правильным решением

Legacy уже работал как отдельные установки.

Поэтому на первом этапе логично сохранить эту модель:

```text
filial1
   │
   └── DB1


filial2
   │
   └── DB2
```

Это даёт важное свойство:

```text
данные filial1
     !=
данные filial2
```

И ошибка одного экземпляра не должна автоматически влиять на другой.

---

# 17. Можно было сделать несколько compose-файлов

Наивный вариант:

```text
docker-compose-filial1.yml
docker-compose-filial2.yml
docker-compose-filial3.yml
```

Но это быстро превращается в копирование конфигурации.

Если завтра надо изменить:

```text
Node version
healthcheck
network
volume
environment variable
```

придётся исправлять каждый файл.

Поэтому мне нужен был:

> один Compose template для всех филиалов.

---

# 18. Здесь появился `docker compose -p`

Docker Compose умеет запускать один и тот же compose-файл как разные проекты.

Например:

```bash
docker compose -p filial1 up -d
```

и:

```bash
docker compose -p filial2 up -d
```

Один:

```text
docker-compose.yml
```

создаёт два логически независимых окружения.

---

# 19. Что даёт Compose project

Для:

```bash
-p filial1
```

Docker создаёт ресурсы проекта filial1.

Для:

```bash
-p filial2
```

ресурсы другого проекта.

Упрощённо:

```text
filial1
│
├── api
├── db
├── internal network
└── database volume


filial2
│
├── api
├── db
├── internal network
└── database volume
```

То есть я получил практически то, что существовало раньше физически, но теперь внутри одного Docker host.

---

# 20. Архитектура превратилась в tenant-per-stack

Это не классическое multi-tenant приложение.

В классическом варианте приложение могло бы работать примерно так:

```text
HTTP request
     ↓
TenantId
     ↓
один application
     ↓
общая DB с TenantId
```

Я этого не делал.

Legacy ничего не знает про tenant.

Вместо этого:

```text
один филиал
    =
один stack
```

Такую модель можно назвать:

> tenant-per-stack

или:

> silo tenancy.

---

# 21. Почему silo подход особенно хорошо подошёл legacy

Самое важное преимущество:

> старый код практически не надо менять.

Для `filial1-api` существует только:

```text
db
```

Для `filial2-api` тоже существует только:

```text
db
```

Но это разные `db`, потому что они находятся в разных Compose projects.

Legacy думает:

```text
я единственная копия приложения
моя база называется db
```

Docker обеспечивает изоляцию снаружи.

Это очень удобный способ модернизировать приложение, которое никогда не проектировалось как multi-tenant.

---

# 22. Persistent volumes

Следующая важная вещь — данные не должны зависеть от жизни контейнера.

Контейнер должен быть disposable.

То есть его можно:

```text
остановить
удалить
пересоздать
обновить
```

База при этом должна остаться.

Поэтому MySQL использует Docker volume.

Модель:

```text
MySQL container
      │
      ▼
persistent volume
```

Например:

```text
filial1 database
       ↓
filial1 DB volume
```

---

# 23. Контейнер и данные получили разный жизненный цикл

Теперь:

```bash
docker compose down
```

может удалить контейнеры.

Но volume остаётся.

То есть:

```text
container
   =
расходный runtime


volume
   =
persistent data
```

Это фундаментальная идея контейнеризации stateful application.

---

# 24. Почему `down -v` опасен

Если выполнить:

```bash
docker compose down -v
```

Docker удалит и volume.

Для этого проекта это означает:

```text
удаление базы филиала
```

Поэтому эта команда должна использоваться только осознанно, например при уничтожении тестового stack.

В production:

```text
-v
```

— потенциально разрушительная операция.

---

# 25. Потом появилась проблема портов

Каждый Node server слушает:

```text
3000
```

Внутри разных контейнеров это не проблема.

Можно иметь:

```text
filial1-api:3000
filial2-api:3000
filial7-api:3000
```

Но если публиковать их напрямую на host:

```text
host:3000
```

порт может занять только один процесс.

---

# 26. Наивное решение с разными host ports

Можно было сделать:

```text
filial1 → server:3001
filial2 → server:3002
filial3 → server:3003
filial7 → server:3007
```

Но это неудобно.

Пользователю пришлось бы знать:

```text
http://192.168.1.10:3001
```

или:

```text
http://192.168.1.10:3007
```

А администратору вести таблицу:

```text
3001 = первый филиал
3002 = второй
3007 = седьмой
```

Это уже infrastructure smell.

---

# 27. Появилась необходимость в reverse proxy

Я хотел получить:

```text
filial1.dispancer.local
filial2.dispancer.local
filial7.dispancer.local
```

Все они могут вести на:

```text
один сервер
один IP
один порт 80
```

Но сервер должен понимать, какому контейнеру предназначен запрос.

Это и есть задача reverse proxy.

---

# 28. Почему был выбран Traefik

Traefik очень хорошо подходит к Docker environment.

Он может читать Docker labels и автоматически обнаруживать сервисы.

Получилась архитектура:

```text
                    Docker Host
                         │
                       :80
                         │
                      Traefik
                         │
              ┌──────────┼──────────┐
              │          │          │
              ▼          ▼          ▼
         filial1-api filial2-api filial7-api
```

---

# 29. Как Traefik выбирает филиал

HTTP содержит заголовок:

```text
Host
```

Например браузер запрашивает:

```text
http://filial1.dispancer.local
```

В запросе будет:

```text
Host: filial1.dispancer.local
```

Traefik имеет правило:

```text
Host(`filial1.dispancer.local`)
```

и направляет запрос в:

```text
filial1-api
```

А:

```text
Host(`filial2.dispancer.local`)
```

уходит в:

```text
filial2-api
```

---

# 30. Все имена могут вести на один IP

Допустим Docker server:

```text
192.168.1.10
```

Можно настроить:

```text
192.168.1.10 filial1.dispancer.local
192.168.1.10 filial2.dispancer.local
192.168.1.10 filial7.dispancer.local
```

Это не означает, что все три имени показывают одно приложение.

DNS/hosts решает только:

```text
имя → IP
```

А дальше:

```text
Traefik
```

решает:

```text
Host → container
```

---

# 31. Полный маршрут HTTP-запроса

Теперь запрос пользователя проходит так:

```text
Browser
   │
   ▼
filial1.dispancer.local
   │
   │ DNS / hosts
   ▼
192.168.1.10
   │
   ▼
Traefik :80
   │
   │ Host rule
   ▼
filial1-api:3000
   │
   ├── Angular static
   │
   └── Node API
          │
          ▼
      filial1-db:3306
```

Пользователь вообще не видит:

```text
3000
3306
container IP
Docker network
```

---

# 32. Появилась общая сеть `traefik-public`

У каждого Compose project уже есть собственная private network.

Например:

```text
filial1_internal
```

Но общий Traefik должен иметь возможность обращаться к API всех проектов.

Поэтому понадобилась общая Docker network:

```text
traefik-public
```

---

# 33. Две категории Docker networks

Теперь существуют две разные по назначению сети.

## Private network филиала

Например:

```text
filial1_internal
```

В ней:

```text
filial1-api
filial1-db
```

## Shared proxy network

```text
traefik-public
```

В ней:

```text
Traefik
filial1-api
filial2-api
filial7-api
```

Базы туда не подключаются.

---

# 34. Итоговая network architecture

```text
                         Traefik
                            │
                    traefik-public
             ┌──────────────┴──────────────┐
             │                             │
             ▼                             ▼
        filial1-api                   filial2-api
             │                             │
      filial1_internal              filial2_internal
             │                             │
             ▼                             ▼
        filial1-db                    filial2-db
             │                             │
             ▼                             ▼
         volume #1                    volume #2
```

Это одна из самых важных схем проекта.

---

# 35. Базы друг друга не видят через private networks

`filial1-db` не требуется находиться в общей proxy network.

Traefik не должен обращаться к MySQL.

Ему нужен только HTTP API.

Поэтому:

```text
Traefik
   ↓
API
```

но:

```text
Traefik
  X
 DB
```

Это уменьшает доступность database layer.

---

# 36. Следующая проблема — credentials

Node должен знать пароль пользователя MySQL.

Наивно:

```yaml
environment:
  DB_PASSWORD: mypassword
```

Но тогда пароль существует в environment контейнера.

Кроме того, возникает большой соблазн положить:

```text
DB_PASSWORD
```

в `.env` и случайно закоммитить.

---

# 37. Переход к secret-файлам

Было принято решение передавать Node не сам пароль, а путь:

```text
DB_PASSWORD_FILE=/run/secrets/db_password
```

Node читает:

```javascript
fs.readFileSync(
    process.env.DB_PASSWORD_FILE,
    'utf8'
).trim();
```

То есть application configuration содержит:

```text
где пароль
```

а не:

```text
сам пароль
```

---

# 38. Отдельные credentials на филиал

Для разных филиалов:

```text
secrets/
├── filial1_db_root_password.txt
├── filial1_db_password.txt
├── filial2_db_root_password.txt
├── filial2_db_password.txt
├── filial7_db_root_password.txt
└── filial7_db_password.txt
```

Это важно.

Не должно быть:

```text
один пароль для всех баз
```

Компрометация одного credential не должна автоматически означать компрометацию всех экземпляров.

---

# 39. Root и application user разделены

Для базы существуют как минимум две роли.

```text
root
```

нужен для административных операций.

А приложение работает как:

```text
appuser
```

То есть Node не должен постоянно подключаться как MySQL root.

Это правильное разделение privileges.

---

# 40. Пароли стали генерироваться автоматически

Если при каждом новом филиале администратор должен:

```text
придумать пароль
создать файл
не ошибиться в имени
поставить права
```

рано или поздно появится ошибка.

Поэтому `deploy.sh` генерирует credentials автоматически.

Используется:

```bash
openssl rand -hex 16
```

---

# 41. Почему существующие secret-файлы нельзя перегенерировать

Допустим:

```text
filial1 DB
```

уже создана с паролем:

```text
ABC
```

Если при следующем:

```bash
./deploy.sh 1
```

скрипт создаст новый:

```text
XYZ
```

приложение начнёт использовать XYZ.

Но MySQL всё ещё ожидает ABC.

Получим:

```text
Access denied
```

Поэтому логика должна быть:

```text
secret существует?
     │
     ├── да → оставить
     │
     └── нет → создать
```

---

# 42. Права на secret-файлы

Появились:

```bash
chmod 700 secrets
chmod 600 secrets/*
```

То есть:

```text
directory:
только owner может читать/писать/заходить

file:
только owner может читать/писать
```

Это особенно важно для production server.

---

# 43. Проблема Windows CRLF

Во время работы возникла ещё одна очень практическая проблема.

Windows обычно использует:

```text
CRLF
\r\n
```

Linux:

```text
LF
\n
```

Для обычного README это почти незаметно.

Для:

```text
shell script
secret file
```

может быть критично.

---

# 44. CRLF и shell scripts

Например Linux ожидает shebang:

```bash
#!/usr/bin/env bash
```

Но после Windows может фактически получить:

```text
#!/usr/bin/env bash\r
```

В результате появляются странные ошибки запуска.

Отсюда появился `.gitattributes`, принудительно фиксирующий LF для infrastructure files.

Например:

```gitattributes
*.sh text eol=lf
*.yml text eol=lf
*.yaml text eol=lf
Dockerfile text eol=lf
```

---

# 45. CRLF и пароли

Secret-файл тоже не должен содержать незаметные дополнительные символы.

Поэтому при генерации используется:

```bash
openssl rand -hex 16 | tr -d '\r\n'
```

Мы явно удаляем окончания строк.

В JavaScript `.trim()` также удаляет whitespace на концах строки, включая CR/LF, но очищать secret ещё на этапе создания всё равно правильнее.

---

# 46. Следующая проблема — порядок запуска MySQL и Node

Docker сообщил:

```text
container db started
```

Это ещё не означает:

```text
MySQL accepts connections
```

При первом запуске MySQL может:

- создавать database directory;
- создавать schema;
- создавать пользователя;
- выполнять init SQL;
- импортировать данные.

Node может запуститься намного быстрее.

---

# 47. Что происходит без readiness

Получается:

```text
docker starts db
      ↓
container process exists
      ↓
docker starts api
      ↓
Node connects
      ↓
MySQL ещё инициализируется
      ↓
Connection refused / access errors
```

Это race condition уровня deployment.

---

# 48. Появился healthcheck MySQL

Вместо проверки:

```text
контейнер жив?
```

проверяем:

```text
MySQL реально отвечает?
```

Например через:

```text
mysqladmin ping
```

Теперь lifecycle:

```text
db started
    ↓
starting
    ↓
healthcheck fails
    ↓
wait
    ↓
MySQL ready
    ↓
healthy
```

---

# 49. API начинает зависеть от здоровья базы

Compose:

```yaml
depends_on:
  db:
    condition: service_healthy
```

означает:

> не просто запусти Node после container db, а дождись работоспособной базы.

Это намного надёжнее.

---

# 50. Почему понадобился connection pool

В текущем варианте Node использует:

```javascript
mysql.createPool(...)
```

вместо создания нового connection для каждого запроса.

Pool переиспользует соединения.

Это хорошее техническое улучшение legacy API.

Важно, однако, понимать:

> pool ограничивает DB connections, но сам по себе не решает проблему огромных `SELECT *`.

Например:

```javascript
SELECT * FROM users
```

всё ещё может загрузить большое количество записей в память Node.

Это уже отдельная legacy-проблема, которую можно решать pagination.

---

# 51. Параметризованные SQL-запросы

В процессе контейнеризации обнаружились и проблемы старого backend.

Например значения нельзя безопасно конкатенировать непосредственно в SQL.

В текущем варианте используются placeholders:

```javascript
WHERE id = ?
```

и:

```javascript
connection.query(sql, [value], ...)
```

Это уменьшает риск SQL injection для значений.

---

# 52. Но я сознательно не превращал проект в полный rewrite

Даже после обнаружения недостатков старого API цель оставалась:

```text
стабилизировать legacy
```

а не:

```text
заодно полностью переписать Node
```

Поэтому исправлялись вещи, необходимые для нормальной контейнерной эксплуатации и критической безопасности, а глубокий redesign backend можно оставить отдельной фазой.

---

# 53. Следующая проблема — database initialization

Каждому филиалу нужна собственная существующая база.

Для нового containerized instance удобно передать SQL dump в:

```text
/docker-entrypoint-initdb.d/
```

MySQL Docker image умеет автоматически выполнить такие скрипты при первоначальном создании data directory.

---

# 54. Production dump нельзя хранить в Git

Здесь возникла важная граница:

```text
application code
          !=
production medical data
```

Реальная база нужна работающей системе.

Но реальная база не должна находиться:

```text
в Git
в GitHub
в Docker image
в public/assets
```

Поэтому production dumps были вынесены за пределы репозитория.

---

# 55. Структура production данных

Например:

```text
/srv/dispancer-data/
├── filial1/
│   └── init_disp.sql
├── filial2/
│   └── init_disp.sql
└── filial7/
    └── init_disp.sql
```

А repository содержит только:

```text
db/init-demo.sql
```

с синтетическими данными.

---

# 56. Почему это важно ещё и для Docker image

В старом legacy находились большие JSON-файлы с данными.

Если сделать:

```dockerfile
COPY ./psih/ ./
```

они попадут в image.

А поскольку Express делает:

```javascript
express.static(public)
```

всё, что находится под `public/`, потенциально превращается в web resource.

Поэтому реальные medical data должны быть полностью отделены от application build context.

---

# 57. Как теперь передаётся реальный SQL

Для production deploy:

```bash
INIT_SQL_FILE=/srv/dispancer-data/filial1/init_disp.sql \
./deploy.sh 1
```

То есть путь приходит снаружи.

Repository не знает содержание production базы.

Он знает только:

```text
какой файл использовать
```

---

# 58. Очень важная особенность MySQL init

Скрипты:

```text
/docker-entrypoint-initdb.d/
```

выполняются только при создании пустой MySQL data directory.

То есть:

```text
первый запуск
      ↓
volume пустой
      ↓
SQL import
```

После этого:

```text
volume уже содержит DB
      ↓
следующий restart
      ↓
init SQL повторно не выполняется
```

И это правильно.

---

# 59. Почему обычный redeploy не должен импортировать dump заново

Представим работающий филиал.

За месяц пользователи добавили данные.

Если каждый:

```bash
./deploy.sh 1
```

заново импортировал первоначальный SQL dump, это уничтожило бы смысл persistence.

Поэтому:

```text
SQL dump
=
initialization source

volume
=
working database
```

---

# 60. Дальше возникла проблема количества ручных команд

К этому моменту для запуска филиала уже нужно понимать:

```text
Compose
project name
FILIAL_ID
secrets
environment
SQL dump
networks
build
```

Если заставить администратора каждый раз писать всё вручную, контейнеризация мало что улучшит.

Ошибки неизбежны.

---

# 61. Появился `deploy.sh`

Главной командой стал:

```bash
./deploy.sh 1
```

или:

```bash
./deploy.sh 2
```

Скрипт скрывает детали deployment.

Это важный принцип:

> сложность инфраструктуры должна находиться внутри automation, а не в голове администратора.

---

# 62. Что получает `deploy.sh`

Например:

```bash
./deploy.sh 1
```

из номера формирует:

```text
FILIAL_ID=filial1
```

Дальше это значение используется для:

- Compose project;
- hostname;
- filenames secrets;
- environment;
- labels Traefik.

---

# 63. Что делает deployment script

Упрощённо:

```text
./deploy.sh 1
      ↓
проверить prerequisites
      ↓
определить filial1
      ↓
создать secrets, если их нет
      ↓
создать .env.filial1
      ↓
проверить SQL init file
      ↓
проверить traefik-public
      ↓
docker compose config
      ↓
docker compose -p filial1 up -d --build
      ↓
проверить health
```

---

# 64. Отдельный env каждого филиала

Вместо общего изменяемого:

```text
.env
```

лучше иметь:

```text
.env.filial1
.env.filial2
```

Это уменьшает риск:

```text
сейчас разворачиваю filial2,
а внутри .env остался filial1
```

---

# 65. Adminer

Во время обслуживания базы удобно иметь web UI.

Поэтому в stack присутствует Adminer.

Но постоянно публиковать database administration interface не хочется.

Поэтому он стал optional tool.

Обычный запуск:

```bash
./deploy.sh 1
```

Adminer не нужен.

Для обслуживания:

```bash
./deploy.sh 1 --tools
```

После этого можно открыть:

```text
filial1-adminer.dispancer.local
```

---

# 66. Почему Adminer не должен быть основной частью runtime

Пользователь приложения не должен иметь дело с Adminer.

Это административный инструмент.

Следовательно:

```text
application
```

и:

```text
maintenance tooling
```

должны иметь разный lifecycle.

Compose profiles хорошо решают эту задачу.

---

# 67. Потом выяснилось, что сам Docker host тоже требует bootstrap

Для запуска первого филиала уже нужен:

```text
Traefik
+
traefik-public network
```

Сначала эти действия выполнялись вручную.

Например:

```bash
docker compose \
    -f traefik-gateway/docker-compose.yml \
    up -d
```

---

# 68. Реальная ошибка: `traefik-public` does not exist

При очередном запуске:

```bash
INIT_SQL_FILE=/srv/dispancer-data/filial1/init_disp.sql \
./deploy.sh 1
```

мы получили:

```text
Error: Docker network 'traefik-public' does not exist.
```

Сначала логично было подозревать:

```text
Compose
Traefik config
external network
```

Но причина оказалась проще.

Docker на сервере требовал elevated privileges, а при предыдущей команде был забыт:

```text
sudo
```

В итоге shared infrastructure не была поднята так, как ожидал `deploy.sh`.

---

# 69. Почему эта маленькая ошибка была полезна

Проблема показала более глубокий недостаток interface проекта.

Для первого запуска администратор должен был помнить:

```text
сначала вот эту команду
потом сеть
потом Traefik
потом deploy
```

То есть host bootstrap оставался ручным.

Возник естественный вопрос:

> если `deploy.sh` автоматизирует филиал, почему подготовка сервера не автоматизирована?

---

# 70. Появился `setup-host.sh`

Теперь обязанности разделились.

## Host-level infrastructure

```bash
sudo ./setup-host.sh
```

## Filial-level deployment

```bash
sudo env INIT_SQL_FILE=... ./deploy.sh 1
```

Это гораздо более чистая модель.

---

# 71. Что делает `setup-host.sh`

Один раз на сервере:

```text
setup-host.sh
    ↓
проверяет Docker
    ↓
проверяет Docker Compose
    ↓
создаёт traefik-public
    ↓
валидирует Traefik compose
    ↓
запускает Traefik
    ↓
проверяет контейнер
    ↓
проверяет network attachment
```

После этого host считается готовым принимать филиалы.

---

# 72. Почему `setup-host.sh` должен быть idempotent

Если выполнить:

```bash
sudo ./setup-host.sh
```

повторно, он не должен разрушать работающий server.

Например:

```text
traefik-public уже существует
       ↓
не ошибка
       ↓
использовать существующую
```

И:

```text
Traefik уже запущен
       ↓
compose up -d
       ↓
привести к desired state
```

Это нормальное свойство infrastructure automation.

---

# 73. Итоговый интерфейс администратора стал простым

## Один раз

```bash
sudo ./setup-host.sh
```

## Первый филиал

```bash
sudo env \
  INIT_SQL_FILE=/srv/dispancer-data/filial1/init_disp.sql \
  ./deploy.sh 1
```

## Второй филиал

```bash
sudo env \
  INIT_SQL_FILE=/srv/dispancer-data/filial2/init_disp.sql \
  ./deploy.sh 2
```

И всё.

Большая часть инфраструктурной логики скрыта внутри scripts.

---

# 74. Первый реальный филиал

Для `filial1` происходит:

```text
deploy.sh 1
      ↓
filial1 secrets
      ↓
filial1 env
      ↓
filial1 Compose project
      ↓
filial1-db
      ↓
filial1-api
      ↓
filial1 volume
      ↓
filial1 private network
      ↓
Traefik route
```

Пользователь получает:

```text
http://filial1.dispancer.local
```

---

# 75. Второй реальный филиал

Для второго:

```bash
./deploy.sh 2
```

используется тот же compose template.

Но благодаря:

```text
-p filial2
```

Docker создаёт другие ресурсы.

Получаем:

```text
filial2-db
filial2-api
filial2 volume
filial2 private network
```

---

# 76. Самое важное — два экземпляра действительно заработали одновременно

На этом этапе проект перестал быть только теоретической Docker-схемой.

Мы реально запустили два филиала на одном server.

Получилась схема:

```text
                        Docker Host
                             │
                             ▼
                         Traefik
                             │
                      traefik-public
                   ┌─────────┴─────────┐
                   │                   │
                   ▼                   ▼
              filial1-api         filial2-api
                   │                   │
          filial1_internal    filial2_internal
                   │                   │
                   ▼                   ▼
              filial1-db          filial2-db
                   │                   │
                   ▼                   ▼
                volume1             volume2
```

---

# 77. Что стало с клиентскими рабочими местами

Это один из главных результатов проекта.

Раньше эксплуатационная модель требовала отдельного application environment рядом с каждой копией.

После миграции:

```text
Client PC
    │
    └── Browser
```

Всё остальное находится на server.

Пользователь открывает:

```text
filial1.dispancer.local
```

или:

```text
filial2.dispancer.local
```

---

# 78. Node.js ушёл с клиентских экземпляров

Теперь Node.js существует внутри контейнеров:

```text
Docker Host
│
├── filial1-api
│    └── Node.js
│
└── filial2-api
     └── Node.js
```

Он больше не является зависимостью рабочих клиентских машин.

Это и было одной из основных причин контейнеризации.

---

# 79. MySQL тоже централизован физически, но не логически

Важно различать.

Физически:

```text
все контейнеры работают на одном server
```

Логически:

```text
filial1 DB
!=
filial2 DB
```

То есть я централизовал инфраструктуру, но сохранил изоляцию данных.

---

# 80. Что именно было унаследовано

Чтобы правильно представлять проект, надо разделять чужую legacy часть и мою работу.

## Унаследовано

```text
compiled Angular
Node.js / Express application
существующий HTTP API
MySQL schema
business behaviour
существующие данные
```

Я не должен выдавать это за разработанный мной современный backend.

---

# 81. Что сделал я

Моя часть:

```text
анализ существующего deployment
        ↓
Dockerfile
        ↓
containerized Node runtime
        ↓
Docker Compose
        ↓
containerized MySQL
        ↓
persistent volumes
        ↓
private networks
        ↓
tenant-per-stack model
        ↓
Traefik
        ↓
hostname routing
        ↓
separate credentials
        ↓
secret files
        ↓
healthchecks
        ↓
deploy.sh
        ↓
setup-host.sh
        ↓
production data separation
        ↓
Git cleanup
        ↓
documentation
```

Это уже самостоятельная инженерная работа.

---

# 82. Почему этот проект не просто «я написал Dockerfile»

Можно взять hello-world:

```dockerfile
FROM node
COPY .
CMD ...
```

и сказать:

> я знаю Docker.

Здесь было другое.

Docker использован для решения целой эксплуатационной задачи:

```text
legacy runtime distribution
        ↓
multi-instance isolation
        ↓
networking
        ↓
persistence
        ↓
routing
        ↓
secrets
        ↓
automation
```

Именно это делает проект интересным.

---

# 83. Что я понял о Docker image

Image — это не «маленькая виртуальная машина».

В моём случае image отвечает на вопрос:

> что нужно для запуска Node-приложения?

В него входят:

```text
Node runtime
application files
npm dependencies
compiled Angular
```

Не входят:

```text
production database
persistent data
passwords
```

Это очень важная граница.

---

# 84. Что я понял о container

Container — это конкретный запущенный экземпляр image.

Один image может дать:

```text
filial1-api
filial2-api
filial7-api
```

То есть:

```text
image
   ↓
many runtime instances
```

Для моего legacy это как раз ключевая возможность.

---

# 85. Что я понял о Compose

Compose — это не просто сокращение длинной команды `docker run`.

Он описывает **application topology**.

В моём случае:

```text
api
depends on
db

api and db
share private network

db
owns volume

api
joins Traefik network
```

То есть Compose описывает взаимоотношения сервисов.

---

# 86. Что я понял о Compose project

Это одна из самых полезных вещей этого проекта.

Один:

```text
docker-compose.yml
```

может создать много изолированных deployments благодаря:

```text
-p
```

По сути:

```text
template
     ↓
instance #1
instance #2
instance #3
```

Это позволило не копировать infrastructure definitions.

---

# 87. Что я понял о Docker networking

Раньше легко думать:

> контейнеру нужен IP.

На практике внутри Compose важнее:

```text
service name
```

Node обращается:

```text
db
```

а Docker сам находит правильный container.

А внешнему пользователю вообще не нужен адрес контейнера.

У него есть:

```text
hostname
```

---

# 88. Что я понял о reverse proxy

Traefik решил проблему:

```text
несколько HTTP services
+
один server
+
один port 80
```

Без него:

```text
server:3001
server:3002
server:3003
```

С ним:

```text
filial1.dispancer.local
filial2.dispancer.local
filial3.dispancer.local
```

Это значительно удобнее и пользователю, и администратору.

---

# 89. Что такое hostname в этом проекте

Например:

```text
filial1.dispancer.local
```

— это не имя Docker container.

И не обязательно hostname самого Linux server.

Это внешний DNS name приложения.

DNS/hosts делает:

```text
filial1.dispancer.local
        ↓
192.168.1.10
```

А Traefik делает:

```text
Host = filial1.dispancer.local
        ↓
filial1-api
```

Это два разных уровня routing.

---

# 90. Что я понял о persistence

До Docker легко связать:

```text
приложение
+
данные
```

как единое целое.

Container architecture заставляет разделить:

```text
runtime
```

и:

```text
state
```

Для MySQL:

```text
container
=
runtime


volume
=
database state
```

Container можно заменить.

State сохраняется.

---

# 91. Что я понял о secrets

Секрет отличается от обычной configuration.

Например:

```text
DB_HOST=db
```

можно спокойно показать.

А:

```text
DB_PASSWORD=...
```

— нельзя.

Поэтому configuration и secret должны иметь разные пути распространения.

---

# 92. Что я понял о healthcheck

Процесс существует — ещё не означает, что service работает.

Есть три состояния:

```text
container created
process started
application ready
```

Между ними может пройти время.

Особенно для database initialization.

Healthcheck превращает субъективное:

> вроде запустилось

в проверяемое:

> сервис действительно отвечает.

---

# 93. Что я понял об automation

Если для deployment надо помнить 15 команд, deployment не автоматизирован.

Хороший interface должен выглядеть:

```bash
./setup-host.sh
./deploy.sh 1
```

А внутри могут быть десятки проверок.

Это очень близко к API design:

> сложная реализация — простой внешний контракт.

---

# 94. Что я понял об idempotency

Infrastructure script должен по возможности отвечать:

> приведи систему в такое состояние.

а не:

> обязательно создай всё заново.

Например повторный:

```bash
./setup-host.sh
```

не должен ломать уже существующую `traefik-public`.

Это первый шаг к пониманию declarative infrastructure.

---

# 95. Что я понял о legacy modernization

Самое важное.

Модернизация — это не обязательно:

> немедленно переписать старый код.

Иногда правильный первый этап:

```text
не менять поведение
        ↓
сделать deployment воспроизводимым
        ↓
изолировать runtime
        ↓
централизовать эксплуатацию
        ↓
добавить наблюдаемость
        ↓
только потом менять code
```

Это снижает риск.

---

# 96. Почему решение было экономически рациональным

Полный rewrite имеет стоимость:

```text
анализ бизнес-логики
разработка
тестирование
data migration
user migration
bugs
training
rollback risk
```

Контейнеризация позволила получить быстрый operational improvement без полного изменения приложения.

То есть я решил реальную проблему меньшим количеством изменений.

Это важная характеристика инженерного решения.

---

# 97. Где здесь начинается настоящий Strangler Fig

После контейнеризации появляется удобная архитектурная точка:

```text
                      Traefik
                         │
            ┌────────────┴────────────┐
            │                         │
            ▼                         ▼
       Legacy Node             New ASP.NET Core
```

Можно мигрировать систему use case за use case.

---

# 98. Например новая работа с пациентами

Сначала:

```text
/patients
    ↓
Node legacy
```

Пишется новый:

```text
ASP.NET Core Patients API
```

После тестирования:

```text
Traefik
   ↓
/api/patients
   ↓
ASP.NET Core
```

Остальные функции пока идут в Node.

---

# 99. Постепенная миграция

Дальше:

```text
Patients    Node → .NET
Appointments Node → .NET
Auth         Node → .NET
Audit        Node → .NET
```

Получается:

```text
Legacy Node
████████████████
       ↓
██████████
       ↓
████
       ↓


ASP.NET Core
██
████████
████████████
████████████████
```

Старая система постепенно «удушается» новым приложением.

Отсюда название Strangler Fig.

---

# 100. Почему текущая контейнеризация помогает будущей миграции

До неё topology была распределена по отдельным машинам.

После неё есть:

```text
один controlled entry point
        =
Traefik
```

А значит теперь routing можно менять централизованно.

Это значительно облегчает постепенную замену backend.

---

# 101. Что я бы не делал сейчас

Я бы не начинал одновременно:

```text
ASP.NET Core rewrite
React rewrite
database redesign
Kubernetes
Redis
RabbitMQ
microservices
```

Это уничтожит главное преимущество постепенной модернизации.

Следующий этап должен решать конкретную проблему.

---

# 102. Какие реальные ошибки дали больше всего понимания

Этот проект полезен ещё и потому, что я столкнулся не с выдуманными tutorial problems.

### Node/npm

```text
package-lock
npm install vs npm ci
Node runtime versions
```

### Dockerfile

```text
WORKDIR
COPY
USER
permissions
```

### Linux

```text
LF vs CRLF
chmod
sudo
```

### MySQL

```text
users
passwords
initialization
health
volumes
```

### Docker

```text
networks
external networks
Compose projects
service discovery
volumes
```

### Traefik

```text
reverse proxy
Host routing
shared network
```

### Security

```text
secrets
production dumps
DB exposure
Adminer
```

Каждая ошибка заставляла понять механизм, а не просто скопировать очередную YAML-конфигурацию.

---

# 103. История ошибки с `sudo`

Даже простая ошибка:

```text
traefik-public does not exist
```

оказалась полезной.

Сначала мы анализировали architecture:

```text
external network?
compose?
Traefik?
```

А оказалось:

```text
Docker command требовала sudo
```

Это хороший эксплуатационный урок:

> automation должна давать максимально понятную диагностику окружения.

Из этого логично появился отдельный host bootstrap.

---

# 104. Финальное состояние проекта

Теперь есть один Docker host.

Один shared Traefik.

И несколько независимых filial stacks.

```text
                           CLIENTS
                              │
                              ▼
                         local DNS
                              │
                              ▼
                      ┌─────────────┐
                      │   Traefik   │
                      └──────┬──────┘
                             │
                      traefik-public
                ┌────────────┴────────────┐
                │                         │
                ▼                         ▼
         ┌────────────┐            ┌────────────┐
         │filial1-api │            │filial2-api │
         │Node+Angular│            │Node+Angular│
         └──────┬─────┘            └──────┬─────┘
                │                         │
       filial1_internal          filial2_internal
                │                         │
                ▼                         ▼
         ┌────────────┐            ┌────────────┐
         │filial1-db  │            │filial2-db  │
         │   MySQL    │            │   MySQL    │
         └──────┬─────┘            └──────┬─────┘
                │                         │
                ▼                         ▼
             volume1                   volume2
```

---

# 105. Что произошло с требованиями к клиенту

## До

Для отдельной installation существовала зависимость от application runtime:

```text
Node.js
application files
database environment
configuration
```

## После

На пользовательской машине:

```text
Browser
```

Всё остальное централизовано.

Это один из ключевых результатов всего проекта.

---

# 106. Что произошло с deployment

## До

```text
подготовить очередную машину
        ↓
поставить runtime
        ↓
разместить application
        ↓
настроить database
        ↓
проверить configuration
```

## После

Первичная подготовка server:

```bash
sudo ./setup-host.sh
```

Далее:

```bash
sudo env \
  INIT_SQL_FILE=/srv/dispancer-data/filial1/init_disp.sql \
  ./deploy.sh 1
```

Следующий:

```bash
sudo env \
  INIT_SQL_FILE=/srv/dispancer-data/filial2/init_disp.sql \
  ./deploy.sh 2
```

---

# 107. Что произошло с масштабированием количества копий

Раньше:

```text
новый филиал
=
новая ручная установка
```

Теперь:

```text
новый филиал
=
новый экземпляр уже существующего template
```

Это фундаментально другое качество эксплуатации.

---

# 108. Как правильно описывать этот проект

Неправильно:

> Я разработал медицинскую систему на Angular и Node.js.

Это не моя работа.

Правильно:

> Я модернизировал deployment унаследованной Angular/Node.js/MySQL системы.

Ещё точнее:

> Несколько отделений использовали отдельные установки legacy-системы, каждая из которых требовала собственного Node.js runtime и database environment. Я контейнеризировал существующий workload, перенёс экземпляры на один Docker host, сохранил отдельные БД каждого филиала и добавил централизованную маршрутизацию через Traefik.

---

# 109. Короткий рассказ для собеседования

Если меня спрашивают:

> Расскажите про интересную инфраструктурную задачу.

Можно ответить:

> У нас была унаследованная медицинская система на Angular, Node.js и MySQL. Причём Angular сохранился только как скомпилированный frontend bundle, а Node.js одновременно отдавал эту статику и обслуживал API.
>
> Несколько отделений использовали отдельные копии системы. Поэтому для каждого экземпляра приходилось поддерживать собственное Node.js-окружение и базу.
>
> Я решил не переписывать работающий legacy сразу. Сначала изменил модель deployment.
>
> Упаковал Node runtime и приложение в Docker image, MySQL вынес в отдельный container и описал stack через Docker Compose.
>
> Затем использовал Compose project names, поэтому один compose template можно запускать как `filial1`, `filial2` и так далее. Каждый филиал получает собственные API, MySQL, private network, credentials и persistent volume.
>
> Возникла проблема внешних портов: нельзя публиковать каждый Node на одном `:3000`. Поэтому я добавил общий Traefik. Все филиалы доступны через разные hostnames, но работают на одном server.
>
> После этого автоматизировал deployment: `setup-host.sh` один раз подготавливает общую инфраструктуру и Traefik, а `deploy.sh N` разворачивает конкретный filial.
>
> Production dumps и credentials были отделены от Git, добавлены healthchecks и отдельные secret-файлы.
>
> В результате мы реально запустили одновременно два независимых филиала на одном Docker host, а на клиентских рабочих местах теперь нужен только браузер.

---

# 110. Ещё короче — ответ на 30 секунд

> Мне досталось legacy Angular/Node/MySQL приложение, которое несколько отделений использовали как отдельные установки. Node являлся runtime приложения, поэтому каждую копию приходилось отдельно разворачивать и обслуживать.
>
> Я не стал сразу переписывать систему, а контейнеризировал её. Каждый филиал теперь является отдельным Docker Compose project со своей MySQL, volume и private network. Все экземпляры работают на одном сервере, а Traefik маршрутизирует пользователей по hostname. Deployment автоматизирован через `setup-host.sh` и `deploy.sh`.
>
> Сейчас два независимых экземпляра реально работают одновременно на одном host.

---

# 111. Самая важная цепочка для памяти

Если забылись детали, надо вспомнить только это:

```text
БЫЛО
несколько отдельных legacy installations
        ↓

ПРОБЛЕМА
для каждой копии нужен собственный Node/runtime/database environment
        ↓

ЦЕЛЬ
оставить пользователю только браузер
        ↓

ШАГ 1
Node + compiled Angular → Docker image
        ↓

ШАГ 2
MySQL → отдельный container
        ↓

ШАГ 3
API + DB → Docker Compose
        ↓

ШАГ 4
нужно несколько копий
        ↓

ШАГ 5
docker compose -p filialN
        ↓

РЕЗУЛЬТАТ
каждый filial = отдельный stack
        ↓

НОВАЯ ПРОБЛЕМА
все Node хотят один внешний HTTP port
        ↓

ШАГ 6
Traefik
        ↓

ШАГ 7
hostname routing
        ↓

filial1.dispancer.local
filial2.dispancer.local
        ↓

ШАГ 8
private networks + persistent volumes
        ↓

ШАГ 9
отдельные secrets
        ↓

ШАГ 10
healthchecks
        ↓

ШАГ 11
deploy.sh
        ↓

ШАГ 12
setup-host.sh
        ↓

ИТОГ
один server
+
один Traefik
+
несколько изолированных legacy stacks
+
на клиентах только browser
```

---

# 112. Главный технический урок

Docker здесь нужен не потому, что:

> Docker современный.

Он появился из конкретной проблемы:

> Runtime приложения размножался вместе с каждой копией legacy.

Container позволил превратить:

```text
машина + установленный Node + приложение
```

в:

```text
application image
```

А Compose позволил превратить:

```text
ручную установку нескольких компонентов
```

в:

```text
declarative stack
```

Compose projects дали:

```text
много экземпляров одного template
```

Traefik дал:

```text
одну точку входа
```

Volumes дали:

```text
persistent state
```

Private networks дали:

```text
изоляцию database layer
```

Secrets дали:

```text
отделение credentials от configuration
```

Scripts дали:

```text
повторяемый deployment
```

---

# 113. Главный архитектурный урок

Самое важное решение проекта было принято ещё до написания Dockerfile:

> **не переписывать работающую legacy-систему только потому, что она старая.**

Сначала я решил эксплуатационную проблему.

Последовательность получилась:

```text
понять legacy
    ↓
минимизировать изменения
    ↓
контейнеризировать
    ↓
изолировать
    ↓
централизовать
    ↓
автоматизировать
    ↓
стабилизировать
    ↓
и только потом думать о rewrite
```

Это намного безопаснее, чем:

```text
legacy плохой
    ↓
переписать всё
    ↓
через год пытаться запустить
```

---

# 114. Главный operational lesson

Управляемость системы определяется не тем, насколько красив один Dockerfile.

Она определяется тем, насколько легко ответить на практические вопросы:

```text
Как поднять новый филиал?
Как его остановить?
Где его база?
Где его пароль?
Как сделать backup?
Как понять, что MySQL готов?
Как понять, куда Traefik отправляет запрос?
Что произойдёт при restart?
Что будет, если удалить container?
Как не удалить volume?
Как добавить ещё один филиал?
```

После модернизации на эти вопросы появились конкретные ответы.

---

# 115. Результат моей работы одним предложением

> Я превратил несколько независимо устанавливаемых экземпляров унаследованного Angular/Node.js/MySQL приложения в централизованно управляемые, изолированные Docker Compose stacks на одном сервере с общей маршрутизацией через Traefik и отдельными базами каждого филиала.

---

# 116. Почему проект называется `DispancerToContainer`

Название фактически описывает весь путь:

```text
Dispancer legacy
       ↓
Container
       ↓
Compose
       ↓
multiple isolated instances
       ↓
Traefik
       ↓
centralized operation
```

Это не проект разработки нового диспансера.

Это проект **перевода существующей системы в новую модель эксплуатации**.

---

# 117. Что можно считать завершённым этапом

На текущем этапе уже доказано:

```text
legacy Node/Angular запускается в container
MySQL работает в container
database сохраняется в volume
несколько Compose projects могут жить одновременно
базы изолированы
Traefik маршрутизирует экземпляры
secrets разделены
deploy автоматизирован
host bootstrap автоматизирован
два филиала реально работают одновременно
```

Это законченный Phase 1.

Его можно назвать:

> **Containerize and centralize the inherited workload.**

---

# 118. Что будет Phase 2

Если проект продолжать, следующая цель уже не Docker.

Следующая цель:

> постепенно уменьшать количество legacy-кода.

Например:

```text
Phase 1
Containerize legacy                 ✅

Phase 2
Add authentication/audit

Phase 3
Introduce ASP.NET Core alongside Node

Phase 4
Move individual use cases

Phase 5
Retire Node backend

Phase 6
Rebuild frontend, если это вообще потребуется
```

Именно в такой последовательности модернизация будет контролируемой.

---

# 119. Финальная мысль

Изначально проблема выглядела очень бытовой:

> Почему ради каждой копии старой программы опять надо ставить Node, базу и настраивать окружение?

Но именно эта проблема привела к изучению целого набора production concepts:

```text
containers
images
Compose
service discovery
Docker DNS
networks
volumes
healthchecks
secrets
reverse proxy
Host routing
deployment automation
idempotency
legacy modernization
silo tenancy
Strangler Fig
```

Поэтому ценность проекта не только в том, что два филиала теперь работают на одном сервере.

Его учебная ценность в том, что практически каждый механизм появился **не потому, что он был указан в tutorial, а потому что предыдущий этап создал конкретную проблему, которую надо было решить**.

Именно поэтому я могу восстановить всю архитектуру простой последовательностью:

> Было много локальных установок → убрал runtime с клиентов → контейнеризировал приложение → контейнеризировал БД → сделал один Compose template → научился запускать его несколько раз → столкнулся с конфликтом внешних портов → добавил Traefik → разделил сети → вынес state в volumes → вынес credentials в secrets → добавил healthchecks → автоматизировал filial deployment → автоматизировал подготовку host → запустил два реальных филиала на одном сервере.

Это и есть история `DispancerToContainer`.