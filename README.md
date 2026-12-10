# AI Agents Hub

Docker-окружение для запуска AI-агентов (OpenCode) с доступом к проектам.

## Быстрый старт

### Требования
- Docker Desktop 4.0+ (macOS/Windows) или Docker Engine 20.10+ (Linux)
- Docker Compose v2

### Установка

1. Скопируйте папку на ноутбук
2. Создайте `.env`:
   ```bash
   cp .env.example .env
   ```
3. Заполните API ключи в `.env`
4. Запустите:
   ```bash
   docker compose up -d
   ```

## Стек

| Компонент | Версия |
|-----------|--------|
| Node.js | 22 (Bookworm) |
| Python | 3.11 |
| PHP | 8.4 + Composer (Sury) + Xdebug |
| Go | 1.24.5 |
| Rust | stable (rustup) + rustfmt, clippy, rust-analyzer |
| OpenCode | latest |

### Rust (rustup)

Ставится через `rustup` в `/usr/local` (не в `$HOME`), поэтому доступен и `root`,
и `node`. Каталоги: тулчейн — `/usr/local/rustup`, крейты и бинарники `cargo install`
— `/usr/local/cargo` (оба принадлежат `node`, чтобы без root работали
`cargo install` и `rustup update`). `PATH` задан через `ENV` в образе, потому что
неинтерактивные шеллы не читают `~/.bashrc`/`~/.profile`.

Версию можно зафиксировать при сборке (по умолчанию `stable`):

```bash
docker compose build --build-arg RUST_VERSION=1.83.0
```

### Xdebug (покрытие кода)

В образ входит `php8.4-xdebug` с `xdebug.mode=coverage` и `xdebug.start_with_request=trigger`
(`/etc/php/8.4/cli/conf.d/99-xdebug-coverage.ini`).

Для coverage-запуска PHPUnit:

```bash
XDEBUG_MODE=coverage ./vendor/bin/phpunit -c phpunit.xml --coverage-clover=coverage.xml
```

Без `XDEBUG_MODE=coverage` (или trigger) предупреждение PHPUnit про XDEBUG_MODE не появится,
если coverage явно не запрашивается. Локально на хосте без Xdebug предупреждение нормально
игнорировать — CI ставит `export XDEBUG_MODE=coverage` сам.

### Утилиты
git, curl, wget, jq, ripgrep, sqlite3, htop, nano, unzip, gcc, g++, make, mariadb-client

## Веб-интерфейс

OpenChamber больше не используется — вместо него веб-интерфейс самого OpenCode.

Entrypoint автоматически поднимает `opencode serve` (API, порт **4096**) как
пользователь `node`; веб-UI запускается по необходимости:

```bash
docker exec -it -u node ai-agents opencode web --port 3000
```

### Пароль web-UI / API

Пароль задаётся в `.env` и передаётся контейнеру в `docker-compose.yml`:

```dotenv
OPENCODE_SERVER_PASSWORD=ваш-пароль
```

> Важно: `docker compose restart` **не перечитывает** `.env` — после изменения
> пароля или API-ключей нужно пересоздать контейнер: `docker compose up -d`.
> Без пароля старый `opencode serve` работает незащищённым, а v2 генерирует
> случайный пароль и печатает его в лог.

### Вложение Excel/Word в чат (патч web-UI)

Веб-UI opencode фильтрует вложения белым списком (картинки/PDF/текст) —
xlsx/docx при перетаскивании отклоняются. Скрипт
`agents/patch-opencode-upload.js` правит бинарник `~/.opencode/bin/opencode`
(3 точечные замены «в ту же длину», бэкап `opencode.bak`, идемпотентно).
Entrypoint применяет патч на каждом старте — переживает `opencode upgrade`.
Содержимое документов отдаёт модели плагин `opencode-better-file-upload`
(сохраняет в `uploads/`, конвертирует через `uvx markitdown`). Для отката:
`mv ~/.opencode/bin/opencode.bak ~/.opencode/bin/opencode`.

> Контейнер стартует от root только для того, чтобы entrypoint исправил владельца root-заселённых `$HOME`-томов (`agent-config`, `agent-opencode`), после чего все процессы работают от `node` (uid 1000 = `iboss` на хосте). Файлы на хостовых bind-монтированиях (`/run/media/iboss/...`) не затрагиваются — права хост-пользователя `iboss` не теряются.

Порты открыты только на `localhost` хоста (`network_mode: host`).

## Обновление OpenCode

OpenCode ставится официальным скриптом в `/home/node/.opencode/bin` (named-volume
`agent-opencode`) — туда же пишет `opencode upgrade`. Это обязательное условие:
opencode определяет способ обновления по пути бинарника (`process.execPath`
должен содержать `.opencode/bin` → метод `curl`). Бинарник в
`/usr/local/lib/opencode` давал метод `unknown` и обновление падало с
`Unknown installation method`, а форс `--method curl` просто создавал вторую
копию в `~/.opencode`, на которую `/usr/local/bin` не переключался.

```bash
docker exec -it -u node ai-agents opencode upgrade    # обновить
docker exec -it -u node ai-agents opencode --version  # проверить версию
docker compose restart                                # перезапустить serve
```

Ключ `-u node` важен: `docker exec` по умолчанию выполняется от root, и бинарник
получит владельца `root` в томе `agent-opencode`. Работать от root можно (HOME
задан в `docker-compose.yml`), но файлы лучше оставлять `node`.

Симлинк `/usr/local/bin/opencode` и `PATH` контейнера ведут на тот же файл, так
что отдельных копий не бывает. Если том `agent-opencode` окажется пустым,
бинарник доставляется entrypoint-ом автоматически при старте контейнера.

> После `opencode upgrade` фоновый `opencode serve` продолжает работать на
> прежней версии — нужен `docker compose restart`.

## Команды

```bash
docker compose up -d          # Запуск
docker compose down           # Остановка
docker compose logs -f        # Логи
docker compose restart        # Перезапуск
docker compose ps             # Статус
docker compose up -d --build  # Пересборка
```

После удаления OpenChamber из compose может остаться осиротевший том — его можно
посмотреть и удалить:
```bash
docker volume ls | grep openchamber
docker volume rm <имя-тома>
```

## Монтируемые проекты

| Хост | Контейнер |
|------|-----------|
| `/run/media/iboss/udata/dev/laravel/sites` | `/var/www` |
| `/run/media/iboss/udata/dev/php/bx24.loc` | `/var/www/bx24.loc/` |
| `/run/media/iboss/udata/dev/php/bxapps` | `/var/www/bxapps/` |
| `/run/media/iboss/udata/dev/php/line24` | `/var/www/line24/` |
| `/run/media/iboss/udata/dev/docker/` | `/var/www/docker` |

Сетевой режим: `host` (контейнер использует сеть хоста).

## Права файлов

Контейнер стартует от `user: "0:0"`, но entrypoint переключает процессы на `node` (uid 1000 = `iboss` на хосте). Все файлы, создаваемые в контейнере, автоматически получают владельца `iboss:iboss`.

Если после пересборки права на старых файлах `root:root`:
```bash
sudo chown -R iboss:iboss /run/media/iboss/udata/dev/laravel/sites/
```

## Переменные окружения

| Переменная | Описание |
|------------|----------|
| `OPENCLAW_API_KEY` | API ключ OpenClaw |
| `OPENCODE_API_KEY` | API ключ OpenCode |

## Troubleshooting

| Проблема | Решение |
|----------|---------|
| Нет доступа к проектам | Проверить пути монтирования в `docker-compose.yml` |
| Контейнер не стартует | `docker compose logs agents` |
| Файлы от root | Проверить `user` в `docker-compose.yml`, пересобрать |
| PHPUnit: XDEBUG_MODE=coverage | Пересобрать образ с Xdebug, запускать с `XDEBUG_MODE=coverage` |
| `opencode upgrade`: Unknown installation method | Пересобрать образ: бинарник должен лежать в `/home/node/.opencode/bin` (см. «Обновление OpenCode») |
| `npm`: cache folder contains root-owned files | Перезапустить контейнер — entrypoint чинит владельца `~/.npm` |
