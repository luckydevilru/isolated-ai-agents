#!/bin/sh
set -e

USER_NAME=node
USER_ID=1000
USER_GROUP=1000

export HOME=/home/node
# opencode живёт в ~/.opencode/bin (named-volume agent-opencode) — этот же путь
# обязан быть в PATH, иначе `opencode` резолвится в несуществующий
# /usr/local/bin/opencode и `opencode serve` не стартует.
export PATH=/home/node/.opencode/bin:$PATH

# === Fix ownership of $HOME state volumes ===
# Volumes (agent-config / agent-opencode) may have been populated by root
# (e.g. during a first `docker compose up` before the unprivileged user took
# effect, or via `docker exec` от root с HOME=/home/node). Re-own them to the
# runtime user so the agent tools can create their config/run dirs and npm
# (кеш в ~/.npm) не падал с EACCES.
# NOTE: these are PODMAN/Docker named volumes, NOT host bind mounts, so
# chowning does not affect the host user (iboss). Host bind mounts under
# /var/www are left untouched.
chown -R "${USER_ID}:${USER_GROUP}" \
    /home/node/.config \
    /home/node/.opencode \
    /home/node/.cache \
    /home/node/.local \
    /home/node/.npm \
    2>/dev/null || true

# === OpenCode binary guard ===
# Бинарник ставится официальным скриптом в ~/.opencode/bin — туда же пишет
# `opencode upgrade`. Если том пуст (например, удаляли/пересоздавали volume),
# доставляем OpenCode на лету от node, иначе в контейнере нечем его обновить.
if [ ! -x /home/node/.opencode/bin/opencode ]; then
    echo "opencode: binary not found in /home/node/.opencode/bin, installing..." >&2
    if curl -fsSL https://opencode.ai/install -o /tmp/opencode-install.sh; then
        setpriv --reuid="${USER_ID}" --regid="${USER_GROUP}" --init-groups \
            bash /tmp/opencode-install.sh >&2 || true
    fi
    rm -f /tmp/opencode-install.sh
    chown -R "${USER_ID}:${USER_GROUP}" /home/node/.opencode 2>/dev/null || true
fi

# Бинарник opencode намеренно НЕ лежит в /usr/local/lib/opencode: там его
# нельзя было обновить (метод обновления определяется по process.execPath,
# он должен содержать ".opencode/bin"). См. комментарий в Dockerfile.

# === Патч web-UI: разрешить вложение бинарных документов (xlsx/docx/…) ===
# opencode фильтрует вложения в чат белым списком (картинки/PDF/текст) прямо
# во встроенном JS-бандле. Скрипт правит бинарник строго в ту же длину в
# байтах (смещения bun не сдвигаются), идемпотентен и при изменении раскладки
# бандла в новой версии выходит без правок. Перезапуск (в т.ч. после
# `opencode upgrade`, который перезаписывает бинарник) применит патч заново.
if [ -f /usr/local/bin/patch-opencode-upload.js ] && [ -x /home/node/.opencode/bin/opencode ]; then
    setpriv --reuid="${USER_ID}" --regid="${USER_GROUP}" --init-groups \
        node /usr/local/bin/patch-opencode-upload.js /home/node/.opencode/bin/opencode >&2 || true
fi

# Fix Playwright sandbox: chrome_sandbox needs root:root SUID to work
find /home/node/.cache/ms-playwright -name "chrome_sandbox" -exec chown root:root {} \; -exec chmod 4755 {} \; 2>/dev/null || true

drop() {
    exec setpriv --reuid="${USER_ID}" --regid="${USER_GROUP}" --init-groups "$@"
}

# === Auto-start OpenCode server (fixed port 4096) ===

# Путь к файлу .env внутри контейнера (можно переопределить OPENCODE_ENV_FILE).
ENV_FILE="${OPENCODE_ENV_FILE:-/home/node/.env}"

if [ -f "$ENV_FILE" ]; then
    echo "Loading environment variables from $ENV_FILE" >&2
    # set -a корректно экспортирует значения с пробелами/спецсимволами,
    # в отличие от `export $(grep ... | xargs)`.
    set -a
    . "$ENV_FILE"
    set +a
fi

# OpenCode v2 читает OPENCODE_PASSWORD как приоритетный fallback. Чтобы не
# было двух разных паролей, при наличии канонического OPENCODE_SERVER_PASSWORD
# убираем устаревший OPENCODE_PASSWORD.
if [ -n "${OPENCODE_SERVER_PASSWORD:-}" ]; then
    unset OPENCODE_PASSWORD
fi

if [ -z "${OPENCODE_SERVER_PASSWORD:-}" ]; then
    echo "WARNING: OPENCODE_SERVER_PASSWORD is not set — web UI will be unsecured" >&2
fi

exec setpriv --reuid="${USER_ID}" --regid="${USER_GROUP}" --init-groups \
    opencode serve

# === Default: keep the container alive as the unprivileged user ===
if [ "$#" -eq 0 ]; then
    exec setpriv --reuid="${USER_ID}" --regid="${USER_GROUP}" --init-groups tail -f /dev/null
fi

# === Otherwise: run the supplied command as the unprivileged user ===
drop "$@"
