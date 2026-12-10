FROM node:22-bookworm

# === Системные утилиты ===
# PHP 8.4 (из репозитория Sury), т.к. laravel/framework ^13 и совр. symfony
# требуют >=8.4.1, а в Debian bookworm из коробки только PHP 8.2.
RUN apt-get update && apt-get install -y --no-install-recommends \
    curl wget git ca-certificates gnupg \
    jq ripgrep sqlite3 htop nano unzip \
    gcc g++ make \
    python3 python3-pip python3-venv \
    mariadb-client \
    && install -d /usr/share/keyrings \
    && curl -fsSL https://packages.sury.org/php/apt.gpg -o /usr/share/keyrings/sury-php.gpg \
    && echo "deb [signed-by=/usr/share/keyrings/sury-php.gpg] https://packages.sury.org/php/ bookworm main" > /etc/apt/sources.list.d/php-sury.list \
    && apt-get update \
    && apt-get install -y --no-install-recommends \
        php8.4-cli php8.4-mbstring php8.4-xml php8.4-curl \
        php8.4-mysql php8.4-zip php8.4-intl php8.4-gd php8.4-sqlite3 \
        php8.4-xdebug \
    && update-alternatives --set php /usr/bin/php8.4 \
    && printf '%s\n' \
        'xdebug.mode=coverage' \
        'xdebug.start_with_request=trigger' \
        > /etc/php/8.4/cli/conf.d/99-xdebug-coverage.ini \
    && curl -fsSL https://getcomposer.org/installer | php -- --install-dir=/usr/local/bin --filename=composer \
    && rm -rf /var/lib/apt/lists/*

# === Python пакеты ===
RUN pip3 install --break-system-packages \
    requests httpx beautifulsoup4 pyyaml

# === Go ===
RUN curl -fsSL https://go.dev/dl/go1.24.5.linux-amd64.tar.gz | tar -C /usr/local -xz
ENV PATH=$PATH:/usr/local/go/bin

# === Rust ===
# rustup, а не rustc из apt: в bookworm он древний (1.63), а большинство
# актуальных крейтов требуют куда более нового. Ставим в /usr/local, а не в
# $HOME, — так rust доступны и root (entrypoint стартует от root, `docker exec`
# по умолчанию тоже), и node. Поэтому каталоги отдаём node: cargo install /
# rustup update пишут в CARGO_HOME и RUSTUP_HOME и под root работать не должны.
# --no-modify-path: путь задаём через ENV ниже, иначе rustup прописал бы его
# только в ~/.profile, который неинтерактивные шеллы не читают.
# RUST_VERSION=stable по умолчанию, но версию можно зафиксировать при сборке:
#   docker build --build-arg RUST_VERSION=1.83.0 ...
ARG RUST_VERSION=stable
ENV RUSTUP_HOME=/usr/local/rustup \
    CARGO_HOME=/usr/local/cargo \
    PATH=/usr/local/cargo/bin:$PATH
# rust-analyzer (LSP) в профиль default не входит, но без него нет
# автодополнения/переименования/диагностики — ставим отдельным компонентом.
RUN curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs \
        | sh -s -- -y --default-toolchain $RUST_VERSION --profile default --no-modify-path \
    && rustup component add rust-analyzer \
    && chown -R node:node /usr/local/rustup /usr/local/cargo \
    && rm -rf /usr/local/rustup/tmp /usr/local/rustup/downloads

# === Opencode ===
# Стандартная установка официальным скриптом в $HOME/.opencode/bin — тот же
# путь, куда пишет `opencode upgrade`. Это критично: Installation.method()
# определяет способ обновления по process.execPath и возвращает "curl" только
# если тот содержит ".opencode/bin" (или ".local/bin"), иначе — "unknown" и
# `opencode upgrade` падает с "Unknown installation method".
# Старый вариант (перенос в /usr/local/lib/opencode + симлинк) давал метод
# "unknown", а форс --method curl создавал вторую копию в ~/.opencode, на
# которую /usr/local/bin не переключался — в контейнере жили две разные версии.
# Ставим от node (не от root), чтобы скрипт не оставил root-файлы в $HOME.
USER node
RUN curl -fsSL https://opencode.ai/v2/install | HOME=/home/node bash
USER root
# Симлинк: /usr/local/bin входит в стандартный PATH (shell-ы с PATH из
# /etc/profile, `docker exec` и т.п.), но ведёт на тот же файл.
RUN ln -sf /home/node/.opencode/bin/opencode /usr/local/bin/opencode
# PATH первым содержит каталог opencode — так его видят все процессы
# контейнера: `opencode serve` из entrypoint, `docker exec ... opencode`.
# Если у существующего тома вдруг нет бинарника, его доставит entrypoint.
ENV PATH=/home/node/.opencode/bin:$PATH
# ВАЖНО: /home/node/.opencode — named-volume (agent-opencode), содержимое
# образа копируется в неё только при первом создании тома; дальше бинарник
# обновляется на месте через `opencode upgrade` (см. docker-entrypoint.sh).

# === Рабочие директории ===
RUN mkdir -p /data/agents/logs /data/projects /workspace

# === Playwright (браузеры для MCP) ===
RUN npx -y playwright install --with-deps chromium

# === Entrypoint: чинит права $HOME-томов и переключается на node (uid 1000) ===
# Патч web-UI (вложение xlsx/docx/… в чат) — применяется entrypoint'ом на каждом
# старте контейнера, т.к. `opencode upgrade` перезаписывает бинарник.
COPY patch-opencode-upload.js /usr/local/bin/patch-opencode-upload.js
COPY docker-entrypoint.sh /usr/local/bin/docker-entrypoint.sh
RUN chmod +x /usr/local/bin/docker-entrypoint.sh

WORKDIR /var/www/

ENTRYPOINT ["/usr/local/bin/docker-entrypoint.sh"]
CMD ["tail", "-f", "/dev/null"]
