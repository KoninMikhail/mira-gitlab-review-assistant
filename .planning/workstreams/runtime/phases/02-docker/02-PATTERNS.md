# Phase 2: Переезд в Docker — Pattern Map

**Mapped:** 2026-12-09
**Files analyzed:** 16
**Analogs found:** 16 / 16

Фаза не создаёт деплой с нуля. Образ, оба compose, entrypoint и скрипты прода уже лежат в репозитории. Ближайший образец для правки — сам файл. Новые файлы — только два контрактных теста. Имя ключа модели не выдумывать: на момент карты `loadConfig()` всё ещё требует `CURSOR_API_KEY`. План 02-02 читает `required()` в `src/config/index.ts` и `.env.example` уже после фазы 1 и прокидывает ровно тот набор.

## File Classification

| New/Modified File | Role | Data Flow | Closest Analog | Match Quality |
|-------------------|------|-----------|----------------|---------------|
| `deploy/Dockerfile` | config | file-I/O | `deploy/Dockerfile` | exact |
| `deploy/entrypoint.sh` | config | process entry | `deploy/entrypoint.sh` | exact |
| `.dockerignore` | config | file-I/O | `.dockerignore` | exact |
| `.gitattributes` | config | file-I/O | `.gitattributes` | exact |
| `deploy/cursor-agent-via-proxy.sh` | utility | process entry | удалить, если файл ещё есть | exact (delete) |
| `deploy/proxychains.conf` | config | file-I/O | удалить, если файл ещё есть | exact (delete) |
| `src/deploy/dockerfile-contract.test.ts` | test | file-I/O | `src/config/env-file.test.ts` | role-match |
| `deploy/docker-compose.yml` | config | request-response | `deploy/docker-compose.yml` | exact |
| `deploy/docker-compose.prod.yml` | config | request-response | `deploy/docker-compose.prod.yml` | exact |
| `scripts/app/gen-secrets.sh` | utility | file-I/O | `scripts/app/gen-secrets.sh` | exact |
| `scripts/app/up.sh` | utility | request-response | `scripts/app/up.sh` | exact |
| `deploy/xray/config.example.json` | config | file-I/O | удалить каталог `deploy/xray/` | exact (delete) |
| `.gitignore` | config | file-I/O | `.gitignore` | exact |
| `docs/05-operations/deployment.md` | docs | — | `docs/05-operations/deployment.md` | exact |
| `docs/_ai/codebase-map.md` | docs | — | `docs/_ai/codebase-map.md` | exact |
| `src/deploy/compose-contract.test.ts` | test | file-I/O | `src/config/env-file.test.ts` | role-match |

## Pattern Assignments

### `deploy/Dockerfile` (config, file-I/O)

**Analog:** `deploy/Dockerfile` (правка на месте, D-03)

**Каркас, который оставить** (строки 3, 16–21, 30–37). Порядок сборки не менять: `npm ci` → `COPY . .` → `npm run build && npm prune --omit=dev`. Флаг `--omit=optional` не добавлять: `pg` и `ioredis` лежат в `optionalDependencies` (`package.json`, строки 32–35).

```dockerfile
FROM node:24-bookworm-slim

WORKDIR /app

# Install deps against the lockfile, then compile TS -> dist and drop dev deps.
COPY package.json package-lock.json ./
RUN npm ci
COPY . .
ENV WORKSPACE_ROOT=/work \
    MIRA_DB_PATH=/data/mira.db \
    HEALTH_PORT=8080
RUN mkdir -p /work /data

EXPOSE 8080
ENTRYPOINT ["/app/deploy/entrypoint.sh"]
```

**Что выкинуть целиком** (строки 7–14 и кусок `RUN` на 25–27): `curl`, `proxychains4`, установщик Cursor, `ENV PATH` на `/root/.local/bin`, копирование обёртки.

```dockerfile
RUN apt-get update \
  && apt-get install -y --no-install-recommends git curl ca-certificates proxychains4 \
  && rm -rf /var/lib/apt/lists/*

RUN curl -fsSL https://cursor.com/install | bash
ENV PATH="/root/.local/bin:${PATH}"
```

После правки единственный apt: `git` и `ca-certificates`, затем `rm -rf /var/lib/apt/lists/*`. `USER node` не вводить.

**CRLF и +x перенести на entrypoint** (сейчас `sed` бьёт по обёртке, строки 25–27):

```dockerfile
RUN chmod +x deploy/entrypoint.sh deploy/cursor-agent-via-proxy.sh \
  && cp deploy/cursor-agent-via-proxy.sh /usr/local/bin/cursor-agent-via-proxy \
  && sed -i 's/\r$//' /usr/local/bin/cursor-agent-via-proxy \
  && npm run build && npm prune --omit=dev
```

Целевой вид этого `RUN`: `chmod +x deploy/entrypoint.sh`, `sed -i 's/\r$//' deploy/entrypoint.sh`, затем те же `npm run build && npm prune --omit=dev`.

**Зачем в образе остаётся git** — процесс уже зовёт бинарник, отдельный клиент не писать (`src/core/context/checkout.ts`, строки 102–108):

```ts
function defaultGitRunner(args: string[], options: { cwd?: string }): Promise<GitRunResult> {
  return new Promise<GitRunResult>((resolve, reject) => {
    const child = spawn('git', args, {
      cwd: options.cwd,
      env: { ...process.env, GIT_TERMINAL_PROMPT: '0' },
    });
```

---

### `deploy/entrypoint.sh` (config, process entry)

**Analog:** `deploy/entrypoint.sh`. Логику не менять. Упоминаний Cursor в файле нет.

```sh
#!/bin/sh
# Container entrypoint. The process role is chosen by the ROLE env var
# (api|worker|poller|all, default all) and handled inside the app.
set -eu

echo "Starting mira (ROLE=${ROLE:-all})"
exec node dist/entrypoints/main.js
```

LF уже зафиксирован в `.gitattributes` (строки 3–4): `*.sh text eol=lf` и `deploy/entrypoint.sh text eol=lf`.

---

### `.dockerignore` (config, file-I/O)

**Analog:** `.dockerignore`. Дописать, второй файл не заводить. Контекст сборки — `..` из compose, `.gitignore` на него не действует.

Сейчас (весь файл):

```text
node_modules
dist
.git
*.log
mira.db
.env
.env.*
test
docs
tasks
agent-transcripts
```

Добавить: `.planning/`, `.cursor/`, `graphify-out/`, `scripts/`, `src/**/*.test.ts`.

Не исключать: `package.json`, `package-lock.json`, `tsconfig.json`, `src/` (кроме тестов), `prompts/`, `profiles/`, `deploy/entrypoint.sh`. Строки `.env` и `.env.*` оставить — секреты не должны попасть в слой.

`npm test` видит только `src/**/*.test.ts` (`package.json`, строка 18). Каталога `test/` нет, поэтому текущая строка `test` тесты из `src/` не отсекает. `tsconfig.json` их и так не компилирует (`exclude`, строка 29).

---

### `.gitattributes` (config, file-I/O)

**Analog:** `.gitattributes`. Убрать строку `deploy/proxychains.conf`. Остальное оставить.

```text
# Shell scripts and entrypoints MUST keep LF endings — CRLF breaks them on Linux
# (`#!/usr/bin/env bash\r` is an invalid interpreter; `$'do\r'` syntax errors).
*.sh text eol=lf
deploy/entrypoint.sh text eol=lf
deploy/proxychains.conf text eol=lf
```

---

### `deploy/cursor-agent-via-proxy.sh`, `deploy/proxychains.conf`, `deploy/xray/` (delete)

Образцы удаляемых артефактов, не новые файлы. Снимать ссылки в Dockerfile, прод-compose, `.gitattributes` и `docs/_ai/codebase-map.md`. Если фаза 1 уже стёрла файл — повторное удаление не делать видом поломки.

Живой `deploy/xray/config.json` в git не лежит (`.gitignore`, строка 12). После удаления sidecar строку можно убрать. Каталог на сервере (`${MIRA_BASE:-/opt/mira}/xray`) скриптом не чистить.

---

### `src/deploy/dockerfile-contract.test.ts` (test, file-I/O)

**Analog:** `src/config/env-file.test.ts` (каркас `node:test`) и путь к файлам репозитория из `src/adapters/engine/cli/cli-headless-engine.test.ts`.

Каталога `src/deploy/` нет. Тест класть туда, потому что `npm test` — `node --test "src/**/*.test.ts"`, а `tsconfig.test.json` включает `src/**/*.test.ts`. В `tsconfig.json` тесты исключены из `tsc` сборки образа. Импорт движка и сеть запрещены. Демон Docker для теста не нужен.

**Импорты** (`src/config/env-file.test.ts`, строки 4–8):

```ts
import assert from 'node:assert/strict';
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import path from 'node:path';
import test from 'node:test';
```

Для контракта достаточно `assert`, `readFileSync`, `path`, `test`. Временные каталоги не нужны: читается дерево репозитория.

**Корень репозитория** (`cli-headless-engine.test.ts`, строки 27–28). `npm test` запускается из корня:

```ts
const PROMPT_PATH = path.resolve(process.cwd(), 'prompts', 'review.v1.md');
const ASSISTANT_PROMPT_PATH = path.resolve(process.cwd(), 'prompts', 'assistant.v1.md');
```

Тот же приём: `path.resolve(process.cwd(), 'deploy', 'Dockerfile')` и `deploy/entrypoint.sh`.

**Форма теста** (`env-file.test.ts`, строки 12–16 и 60–63): `void test('…', () => { … })`, проверки через `assert.equal` / `assert.match`.

```ts
void test('parseEnvFile skips comments and unquotes values', () => {
  const parsed = parseEnvFile(
```

```ts
    const text = readFileSync(file, 'utf8');
    assert.match(text, /^# keep me$/m);
    assert.match(text, /^CURSOR_API_KEY=new-key$/m);
```

Ожидания DOCK-01 по тексту Dockerfile: есть `node:24-bookworm-slim` и `git`, нет `cursor.com`, `proxychains`, `cursor-agent`. Entrypoint не упоминает Cursor. Файлов обёртки и `proxychains.conf` нет (`existsSync` → false).

---

### `deploy/docker-compose.yml` (config, request-response)

**Analog:** `deploy/docker-compose.yml`. Один сервис `mira`, тома, порт и healthcheck не переименовывать.

**Сервис и сборка** (строки 4–9):

```yaml
services:
  mira:
    build:
      context: ..
      dockerfile: deploy/Dockerfile
    image: mira-review-bot:latest
```

**Секреты без непустого дефолта** (строки 10–18). Пустой `${VAR}` не заменять на `:-значение`. `MIRA_PUBLISHER: ${MIRA_PUBLISHER:-log}` — не секрет, дефолт оставить.

```yaml
    environment:
      ROLE: all
      CURSOR_API_KEY: ${CURSOR_API_KEY}
      GITLAB_BASE_URL: ${GITLAB_BASE_URL}
      GITLAB_TOKEN: ${GITLAB_TOKEN}
      # Webhook shared secret (phase 2). Empty disables verification.
      GITLAB_WEBHOOK_SECRET: ${GITLAB_WEBHOOK_SECRET}
      KAITEN_BASE_URL: ${KAITEN_BASE_URL}
      KAITEN_TOKEN: ${KAITEN_TOKEN}
```

`CURSOR_API_KEY` убрать. Имя ключа модели взять из `required()` после фазы 1. Четыре переменные GitLab/Kaiten стабильны. `GITLAB_WEBHOOK_SECRET` опционален: в `loadConfig` это `env['GITLAB_WEBHOOK_SECRET'] ?? ''` (строка 49), не `required()`.

**Отказ на пустом секрете живёт в процессе, не в compose** (`src/config/index.ts`, строки 25–29):

```ts
function required(name: string, value: string | undefined): string {
  if (value === undefined || value.trim() === '') {
    throw new ConfigError(`Missing required environment variable: ${name}`);
  }
  return value;
}
```

Текущий набор обязательных имён (строки 38–54) — ориентир, пока фаза 1 его не сменила:

```ts
export function loadConfig(env: NodeJS.ProcessEnv = process.env): MiraConfig {
  const cursorRaw = required('CURSOR_API_KEY', env['CURSOR_API_KEY']);
  // ...
    gitlab: {
      baseUrl: required('GITLAB_BASE_URL', env['GITLAB_BASE_URL']),
      token: required('GITLAB_TOKEN', env['GITLAB_TOKEN']),
      webhookSecret: env['GITLAB_WEBHOOK_SECRET'] ?? '',
    },
    kaiten: {
      baseUrl: required('KAITEN_BASE_URL', env['KAITEN_BASE_URL']),
      token: required('KAITEN_TOKEN', env['KAITEN_TOKEN']),
    },
```

**Тома, порт, healthcheck** (строки 28–45) — оставить как есть:

```yaml
    ports:
      - '8080:8080'
    volumes:
      - mira-data:/data
      - mira-work:/work
      - ./config.yml:/etc/mira/config.yml:ro
    healthcheck:
      test:
        [
          'CMD',
          'node',
          '-e',
          "fetch('http://localhost:8080/healthz').then(r=>process.exit(r.ok?0:1)).catch(()=>process.exit(1))",
        ]
      interval: 30s
      timeout: 5s
      retries: 3
```

Ответ, который эта проверка ждёт (`src/entrypoints/api/server.ts`, строки 54–57):

```ts
  if (method === 'GET' && url === '/healthz') {
    res.writeHead(200, { 'content-type': 'application/json' });
    res.end(JSON.stringify({ status: 'ok' }));
    return;
  }
```

Именованные тома внизу файла: `mira-data`, `mira-work` (строки 47–49).

---

### `deploy/docker-compose.prod.yml` (config, request-response)

**Analog:** `deploy/docker-compose.prod.yml`. Вырезать только sidecar Cursor. Postgres, Redis, api, worker, poller, якоря и `${VAR:?}` паролей не переписывать.

**Вырезать из якоря `x-mira-app`** (строки 28–39): блок `depends_on.xray` и том `proxychains.conf`. `depends_on` на `postgres` и `redis` оставить.

```yaml
  depends_on:
    postgres:
      condition: service_healthy
    redis:
      condition: service_healthy
    xray:
      condition: service_started
  volumes:
    - ${MIRA_BASE:-/opt/mira}/work:/work
    - ${MIRA_BASE:-/opt/mira}/cache/mirrors:/cache/mirrors
    - ${MIRA_BASE:-/opt/mira}/config/config.yml:/etc/mira/config.yml:ro
    - ${MIRA_BASE:-/opt/mira}/xray/proxychains.conf:/etc/mira/proxychains.conf:ro
```

**Вырезать из `x-mira-env`** (строка 58). Остальные ключи якоря, включая `:?` у паролей, не трогать.

```yaml
  CURSOR_AGENT_BIN: /usr/local/bin/cursor-agent-via-proxy
```

Образец отказа до создания контейнера, его сохранить (строки 50–51, 66, 82):

```yaml
  DATABASE_URL: "postgres://${POSTGRES_USER:-mira}:${POSTGRES_PASSWORD:?set POSTGRES_PASSWORD in deploy/.env}@postgres:5432/${POSTGRES_DB:-mira}"
  REDIS_URL: "redis://:${REDIS_PASSWORD:?set REDIS_PASSWORD in deploy/.env}@redis:6379"
```

**Удалить сервис целиком** (строки 94–102):

```yaml
  # SOCKS sidecar for cursor-agent only. Host file is a secret (see
  # deploy/xray/config.example.json); do not commit the live config.json.
  xray:
    image: teddysun/xray:latest
    volumes:
      - ${MIRA_BASE:-/opt/mira}/xray/config.json:/etc/xray/config.json:ro
    restart: unless-stopped
    expose:
      - "10808"
```

Сервисы `api` / `poller` / `worker` остаются через `<<: *mira-app` и `<<: *mira-env`. У `poller` профиль `polling` (строка 129) не снимать: без `--profile polling` его нет в `config --services`, это не регрессия. Healthcheck `api` (строки 113–123) — тот же `node` + `fetch`, не заменять на curl. Порт api: `"${HEALTH_PUBLISH:-127.0.0.1:8080}:8080` (строка 112).

Секреты приложения в прод уже приходят через `env_file: .env` (строки 26–27), не через список `CURSOR_API_KEY` в yaml. После удаления `CURSOR_AGENT_BIN` новых ключей в якорь не дописывать, если их нет в `loadConfig`.

---

### `scripts/app/gen-secrets.sh` и `scripts/app/up.sh` (utility)

**Analog:** сами скрипты. Общий каркас не копировать заново — оба уже подключают `scripts/lib/common.sh`. `common.sh` не переписывать.

**Шапка** (`gen-secrets.sh`, строки 1–4; то же в `up.sh`):

```sh
#!/usr/bin/env bash
# Create or maintain deploy/.env with generated and placeholder secrets.
source "$(dirname "$0")/../lib/common.sh"

require_not_root
```

Пути и хелперы, на которые скрипты опираются (`scripts/lib/common.sh`, строки 35–38 и 90–107):

```sh
COMPOSE_PROJECT="${COMPOSE_PROJECT:-mira}"
COMPOSE_FILE="$REPO_ROOT/deploy/docker-compose.prod.yml"
ENV_FILE="$REPO_ROOT/deploy/.env"
```

```sh
load_env() {
  [ -f "$ENV_FILE" ] || die "Env file not found: $ENV_FILE (run scripts/app/gen-secrets.sh first)."
  set -a
  # shellcheck disable=SC1090
  . "$ENV_FILE"
  set +a
}

env_get() {
  [ -f "$ENV_FILE" ] || return 1
  sed -n "s/^$1=//p" "$ENV_FILE" | tail -n1
}
```

`up.sh` зовёт `compose` из `common.sh` (строки 78–85): `docker compose -p "$COMPOSE_PROJECT" -f "$COMPOSE_FILE" --env-file "$ENV_FILE"`. Менять обёртку не нужно.

**Список, в котором меняется только ключ модели** — одинаковый в обоих файлах (`gen-secrets.sh` 62, `up.sh` 10):

```sh
for key in CURSOR_API_KEY GITLAB_BASE_URL GITLAB_TOKEN KAITEN_BASE_URL KAITEN_TOKEN; do
```

`GITLAB_*` и `KAITEN_*` не переименовывать. `CURSOR_API_KEY` в шаблоне heredoc (`gen-secrets.sh`, строка 14) заменить на имя после фазы 1. Текст «Cursor credentials» (строка 79) убрать. Пароли Postgres/Redis по-прежнему генерирует `gen_password`, файл остаётся `chmod 600`.

`up.sh` по-прежнему падает через `die`, если обязательный ключ пустой (строки 17–19), и копирует `deploy/config.example.yml` в `$MIRA_CONFIG_DIR/config.yml`, только если файла политики ещё нет (строки 21–26). Этот шаг оставить.

---

### `.gitignore` (config, file-I/O)

**Analog:** `.gitignore`, строки 8–12. Секреты не коммитить. Строку `deploy/xray/config.json` убрать по желанию, когда каталога `deploy/xray/` не останется. `.env` оставить.

```text
# Env / secrets
.env
.env.local
.env.*.local
deploy/xray/config.json
```

---

### `docs/05-operations/deployment.md` (docs)

**Analog:** тот же файл. Второй гайд не заводить. Новый ADR не писать. Раздел 8 (мощность) не переписывать, кроме фраз про установку Cursor CLI.

Править на месте:

- §2, таблица образа (строки 72–74, 88): пакеты сейчас `git`, `curl`, `ca-certificates`, `proxychains4`; строка про `curl | bash` Cursor CLI. После правки — `git` и `ca-certificates`, без установщика и без примечания «сверяйте команду установки Cursor».
- §4 «Запуск» (строки 154–161): первый шаг по-прежнему `cp config.example.yml config.yml` в каталоге `deploy`. Секреты — `deploy/.env`, не корневой `.env`.
- §7, строка egress в Cursor API (строки 267 и 271): операционная дока не должна требовать этот egress для запуска. ADR 011 не переписывать.
- §9 и чек-лист, если там останется «поставьте Cursor CLI».

Форма таблицы §2, которую обновлять, а не заменять раздел:

```markdown
| Компонент | Версия / примечание |
| --- | --- |
| Базовый образ | `node:24-bookworm-slim` |
| Системные пакеты | `git`, `curl`, `ca-certificates`, `proxychains4` (обёртка `cursor-agent` через SOCKS sidecar `xray`) |
| Cursor CLI | `curl -fsSL https://cursor.com/install \| bash` → `cursor-agent` в `/root/.local/bin` |
| Сборка | `npm ci` → `npm run build` → `npm prune --omit=dev` |
```

---

### `docs/_ai/codebase-map.md` (docs)

**Analog:** строки 51–53. Одна правка состава `deploy/`. Длинный гайд сюда не копировать.

```text
  deploy/                      # Dockerfile, compose, entrypoint, config.example.yml
                               #   cursor-agent-via-proxy.sh + proxychains.conf + xray/config.example.json
                               #   (prod: sidecar xray; секрет config.json только на хосте)
```

После фазы во второй и третьей строках не должно остаться обёртки, proxychains и sidecar xray.

---

### `src/deploy/compose-contract.test.ts` (test, file-I/O)

**Analog:** тот же каркас, что у `dockerfile-contract.test.ts`: `node:test` + `node:assert/strict` + `readFileSync` + `path.resolve(process.cwd(), ...)`.

DOCK-02 читает `deploy/docker-compose.yml`: один сервис `mira`; есть `GITLAB_BASE_URL`, `GITLAB_TOKEN`, `KAITEN_BASE_URL`, `KAITEN_TOKEN` и имя ключа модели из `loadConfig` после фазы 1; нет `CURSOR_API_KEY` и нет `${...:-непустая-заглушка}` у секретов; есть тома `mira-data` и `mira-work`, mount `config.yml`, строка `/healthz`, порт `8080`.

DOCK-03 читает `deploy/docker-compose.prod.yml`: нет `teddysun/xray`, `proxychains`, `CURSOR_AGENT_BIN`; сервисы `postgres`, `redis`, `api`, `worker` на месте. Дополнительно, если в PATH есть `docker`, тест может вызвать `docker compose config`. Заглушки `POSTGRES_PASSWORD` и `REDIS_PASSWORD` только в окружении процесса, не в `deploy/.env`.

Команда, которую тест или приёмка повторяет (не записывать заглушки на диск):

```powershell
$env:POSTGRES_PASSWORD='dummy'
$env:REDIS_PASSWORD='dummy'
docker compose -f deploy/docker-compose.prod.yml config --services
```

Локальный рендер без обязательных секретов завершается с кодом 0 и пустыми строками. Это не доказательство, что секрет задан. Отказ D-06 остаётся в `loadConfig`.

## Shared Patterns

### Обязательный секрет

**Source:** `src/config/index.ts`, строки 25–29
**Apply to:** `deploy/docker-compose.yml`, `scripts/app/gen-secrets.sh`, `scripts/app/up.sh`, `src/deploy/compose-contract.test.ts`

Пустая строка и отсутствующая переменная одинаково роняют старт. В compose не писать `${KEY:-dummy}`. Для паролей Postgres/Redis в проде оставить уже существующий `${VAR:?…}`.

Имена брать из `required()` и `.env.example` после фазы 1. Сейчас обязательны `CURSOR_API_KEY`, `GITLAB_BASE_URL`, `GITLAB_TOKEN`, `KAITEN_BASE_URL`, `KAITEN_TOKEN`. В образ и в git секреты не класть. `ARG`/`ENV` сборки под ключи не заводить.

### Один образ, роль снаружи

**Source:** `deploy/entrypoint.sh`, строки 1–7; комментарий `deploy/Dockerfile`, строка 1; `deploy/docker-compose.prod.yml`, строки 8–10
**Apply to:** Dockerfile, оба compose

Картинка одна (`mira-review-bot:latest`). `ROLE` выбирает режим внутри `main.ts`. Локальный compose — `ROLE: all`. Прод — `api` / `worker` / `poller` на том же якоре. Разрез api/worker заново не проектировать и уже написанные сервисы не сносить.

### Healthcheck без curl

**Source:** `deploy/docker-compose.yml`, строки 34–44, и тот же блок у `api` в прод-файле (строки 113–123)
**Apply to:** оба compose. После D-02 curl в образе нет.

```yaml
healthcheck:
  test:
    [
      'CMD',
      'node',
      '-e',
      "fetch('http://localhost:8080/healthz').then(r=>process.exit(r.ok?0:1)).catch(()=>process.exit(1))",
    ]
```

### Тесты контракта деплоя

**Source:** `src/config/env-file.test.ts` (строки 1–8, 12) и `package.json` / `tsconfig.test.json`
**Apply to:** `src/deploy/dockerfile-contract.test.ts`, `src/deploy/compose-contract.test.ts`

- ESM, относительные импорты с суффиксом `.ts`, если тест вообще что-то импортирует из `src`. Эти два теста код бота не импортируют.
- `void test('описание', () => { ... })`.
- `assert` из `node:assert/strict`.
- Прогон одного файла: `node --test src/deploy/dockerfile-contract.test.ts`. Оба: `node --test src/deploy/*.test.ts`. Полный набор: `npm test`.
- Typecheck тестов: `tsc -p tsconfig.test.json --noEmit` (уже входит в `npm run typecheck`).

### Shell-скрипты прода

**Source:** `scripts/lib/common.sh`
**Apply to:** `gen-secrets.sh`, `up.sh`

`source "$(dirname "$0")/../lib/common.sh"`, затем `require_not_root`. Логи — `log_info` / `log_ok` / `log_warn` / `die`. Секреты читает `env_get`, не самодельный парсер. `scripts/app/build.sh` и остальные `scripts/tools/*` Cursor не упоминают — не трогать.

### Документация

**Source:** `.cursor/rules/docs-structure.mdc`, `docs/_ai/codebase-map.md`
**Apply to:** `docs/05-operations/deployment.md`, одна строка в `codebase-map.md`

Операционный текст остаётся в `docs/05-operations/`. Memory Bank не дублирует гайд. ADR 011 не переписывать в этой фазе.

## No Analog Found

Нет. Новые тесты опираются на существующий `node:test`, даже отдельного контракта деплоя в дереве ещё нет.

Ориентиры, которые фаза читает и не правит:

| File | Зачем смотреть |
|------|----------------|
| `src/config/index.ts` | Имена `required()` для compose и скриптов |
| `.env.example` | Тот же набор имён для людей |
| `src/entrypoints/api/server.ts` | Контракт `GET /healthz` |
| `src/core/context/checkout.ts` | Зачем в образе `git` |
| `package.json` | `engines.node >= 24`, `optionalDependencies`, скрипт `test` |
| `tsconfig.json` | `exclude` тестов из сборки образа |
| `scripts/lib/common.sh` | `compose`, `load_env`, `env_get`, `gen_password` |
| `deploy/config.example.yml` | Монтируется с хоста. Slug модели здесь не выдумывать |

## Metadata

**Analog search scope:** `deploy/`, `scripts/`, `src/**/*.test.ts`, `src/config/index.ts`, `src/entrypoints/api/server.ts`, `src/core/context/checkout.ts`, `.dockerignore`, `.gitattributes`, `.gitignore`, `docs/05-operations/deployment.md`, `docs/_ai/codebase-map.md`, `package.json`, `tsconfig.json`, `tsconfig.test.json`
**Files scanned:** Dockerfile, оба compose, entrypoint, common.sh, gen-secrets.sh, up.sh, env-file.test.ts, cli-headless-engine.test.ts, config/index.ts, server.ts, checkout.ts, ignore/attributes, deployment.md, codebase-map, package.json, оба tsconfig
**Pattern extraction date:** 2026-12-09

## Planner Handoff

- **02-01:** `deploy/Dockerfile`, `deploy/entrypoint.sh` (только chmod/sed, логика та же), удаление обёртки и `proxychains.conf`, строка в `.gitattributes`, дополнение `.dockerignore`, тест `src/deploy/dockerfile-contract.test.ts`. Исходники приложения не менять.
- **02-02:** `deploy/docker-compose.yml`, `deploy/docker-compose.prod.yml`, `scripts/app/gen-secrets.sh`, `scripts/app/up.sh`, удаление `deploy/xray/`, опционально строка `.gitignore`, `docs/05-operations/deployment.md`, строка в `docs/_ai/codebase-map.md`, тест `src/deploy/compose-contract.test.ts`.
- Имя ключа модели в план 02-02 попадет только после чтения `loadConfig` пост-фазы 1.
