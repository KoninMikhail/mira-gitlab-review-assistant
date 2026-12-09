# Phase 2: Переезд в Docker — Research

**Researched:** 2026-12-09
**Domain:** Docker-образ и compose для бота без Cursor и без прокси
**Confidence:** HIGH

<user_constraints>
## User Constraints (from CONTEXT.md)

### Locked Decisions

### Образ
- **D-01:** Один образ, роль по-прежнему выбирается `ROLE`. База — Node 24. Внутри нужен git для checkout MR.
- **D-02:** Убрать установку Cursor CLI, proxychains и `cursor-agent-via-proxy`. Обход гео-блокировки Cursor больше не нужен: GitLab и Kaiten ходят напрямую, модель — по HTTPS к API.
- **D-03:** Не придумывать новый способ сборки. Править `deploy/Dockerfile` и то, что он копирует.

### Compose
- **D-04:** Обычный запуск — один сервис (`deploy/docker-compose.yml`): GitLab, Kaiten, ключ модели, политика, тома базы и воркспейсов, healthcheck на `/healthz`.
- **D-05:** Прод-compose без sidecar прокси для Cursor.
- **D-06:** Старт без обязательных секретов по-прежнему падает сразу. Набор секретов — тот, что остался после фазы 1, не `CURSOR_API_KEY`.

### Планы
- **D-07:** Два плана. Первый — образ и entrypoint без Cursor. Второй — compose (локальный и прод) и то, как им пользоваться.

### Claude's Discretion

- Имена томов и порт 8080 можно оставить как сейчас, если они уже работают.
- Нужен ли `.dockerignore`, если сборка тащит лишнее.

### Deferred Ideas (OUT OF SCOPE)

- Разрезание на api/worker и Redis/Postgres — позже, не этот заход.
- Выдача доступа боту к пилотным репозиториям — оргвопрос, не образ.
</user_constraints>

<phase_requirements>
## Phase Requirements

| ID | Description | Research Support |
|----|-------------|------------------|
| DOCK-01 | Образ собирается без установщика Cursor, proxychains и обёртки прокси | План 02-01 правит существующий `deploy/Dockerfile`: оставить `node:24-bookworm-slim` и `git`, убрать `curl \| bash` Cursor, `proxychains4` и копирование `cursor-agent-via-proxy`. Entrypoint уже только `node dist/entrypoints/main.js`. |
| DOCK-02 | `docker compose up` поднимает сервис с GitLab, Kaiten, ключом модели, томами и healthcheck | План 02-02 правит `deploy/docker-compose.yml`: один сервис `mira`, те же тома `mira-data` / `mira-work`, порт `8080`, healthcheck на `/healthz`, политика `/etc/mira/config.yml`. `CURSOR_API_KEY` заменить на имена, которые после фазы 1 требует `loadConfig()`. |
| DOCK-03 | Прод-compose не поднимает sidecar прокси для Cursor | План 02-02 вырезает сервис `xray` и всё, что на него ссылается, из уже существующего `deploy/docker-compose.prod.yml`. Postgres, Redis, api, worker и poller не строить заново и не сносить. |
</phase_requirements>

## Summary

Образ и оба compose уже лежат в `deploy/`. Фаза не создаёт деплой с нуля и не пишет движок ревью: фаза 1 убирает `cursor-agent` из процесса, эта фаза снимает Cursor с картинки и с запуска. Сборка остаётся одностадийной: `npm ci`, `npm run build`, `npm prune --omit=dev`, вход `deploy/entrypoint.sh`.

Сейчас картинка на `node:24-bookworm-slim` ставит `git`, `curl`, `ca-certificates`, `proxychains4`, затем качает Cursor через `curl -fsSL https://cursor.com/install | bash` и кладёт обёртку в `/usr/local/bin/cursor-agent-via-proxy`. Прод-compose поднимает sidecar `teddysun/xray`, монтирует `proxychains.conf` и задаёт `CURSOR_AGENT_BIN`. Локальный compose — один сервис `mira` с томами и healthcheck на `node` + `fetch('http://localhost:8080/healthz')`. Это и есть каркас, который надо очистить.

**Primary recommendation:** два плана и только правка существующих файлов. 02-01 — Dockerfile, entrypoint, удаление скриптов прокси, чуть более узкий `.dockerignore`. 02-02 — локальный и прод compose, скрипты `gen-secrets.sh` / `up.sh` и `docs/05-operations/deployment.md`. Имя ключа модели не выдумывать: взять обязательные имена из `src/config/index.ts` и `.env.example` после фазы 1.

## Project Constraints (from .cursor/rules/)

- Гексагон: эта фаза не трогает `src/core`. Логику ревью не писать.
- Kaiten остаётся только на чтение. В образ и compose не добавлять запись в Kaiten.
- Node ≥ 24, TypeScript ESM. Образ уже на Node 24 — это совпадает с `engines` в `package.json`.
- Документация запуска — `docs/05-operations/deployment.md` (раздел `05-operations`). Не заводить второй гайд.
- Сменилась раскладка `deploy/` — поправить строку в `docs/_ai/codebase-map.md`. Длинный гайд туда не копировать.
- Новый ADR «убрали proxychains» не писать. Смена движка и egress — зона фазы 1 (ADR 004 / 011). Здесь обновить операционную доку, чтобы она не требовала Cursor CLI.
- Секреты не коммитить. `deploy/.env` и `deploy/xray/config.json` уже вне git.
- Conventional Commits. Перед коммитом планов исполнения — typecheck, lint, test, если менялся код теста.

## Architectural Responsibility Map

| Capability | Primary Tier | Secondary Tier | Rationale |
|------------|-------------|----------------|-----------|
| Сборка образа без Cursor | API / Backend (образ процесса) | — | Установщик и пакеты живут в Dockerfile, не в ядре |
| git checkout MR | API / Backend | — | `spawn('git')` уже в процессе Node; образ только кладёт бинарник `git` |
| Секреты GitLab, Kaiten, ключ модели | API / Backend | — | Проверка на старте в `loadConfig()`. Compose только прокидывает env и не подставляет заглушки |
| Политика ревью | API / Backend | — | YAML с хоста монтируется в `/etc/mira/config.yml`. Модель сейчас берётся из policy, не из образа |
| Тома SQLite и воркспейсов | Database / Storage | API / Backend | Именованные тома `mira-data` и `mira-work`. Порт и имена уже рабочие — оставить |
| Liveness `/healthz` | API / Backend | — | Уже `GET /healthz` → `200 {"status":"ok"}`. Compose дергает его через `node`, не через curl |
| Прод без прокси Cursor | API / Backend | — | Удалить sidecar из существующего прод-файла. Postgres/Redis не добавлять и не вырезать |

## Standard Stack

Новых npm-пакетов нет. Стек сборки уже принят в репозитории.

### Core

| Library | Version | Purpose | Why Standard |
|---------|---------|---------|--------------|
| `node:24-bookworm-slim` | плавающий тег; в официальном Dockerfile на 2026-12-09 указан Node 24.24.0 | База образа | Уже стоит в `deploy/Dockerfile`. `package.json` требует `node >= 24`. D-03 запрещает другой способ сборки |
| `git` (apt Debian bookworm) | пакет дистрибутива, версию не пиновать | `git clone` / `git diff` для MR | В базовом образe git нет. Код зовёт `spawn('git', …)` |
| `ca-certificates` (apt) | пакет дистрибутива | HTTPS к API модели, GitLab, Kaiten | Официальный slim ставит их на время сборки Node и затем делает `apt-get purge --auto-remove`. Повторная установка уже есть в нашем Dockerfile и должна остаться |
| Docker Compose | CLI на машине исследователя: v5.3.1 | Рендер и запуск compose | Уже используется. Отдельный пакет в репозиторий не ставить |

### Supporting

| Library | Version | Purpose | When to Use |
|---------|---------|---------|-------------|
| Существующий healthcheck на `node -e` + `fetch` | Node 24, глобальный `fetch` | Проверка живости без curl | Оставить как есть. Образ после чистки curl не содержит |
| `yaml` | уже в dependencies (`^2.9.0`) | Только если тест решит разобрать compose | Для проверок фазы хватает поиска строк и `docker compose config`. Новый парсер не ставить |

### Alternatives Considered

| Instead of | Could Use | Tradeoff |
|------------|-----------|----------|
| Правка текущего одностадийного Dockerfile | Multi-stage или distroless | Ломает D-03. `git` и `profiles/` + `prompts/` всё равно нужны в финальном слое |
| Явный `apt-get install ca-certificates` | Надеяться, что slim уже доверяет HTTPS | Официальный Dockerfile slim помечает пакеты auto и сносит то, что не является `.so` для бинарника node. Сертификаты — не библиотека |
| `curl` в образе ради healthcheck | Уже выбранный `node` + `fetch` | curl был нужен установщику Cursor. После D-02 он не нужен |
| Пин `node:24.24.0` | Плавающий `node:24-bookworm-slim` | Текущий Dockerfile не пинует патч. Не менять способ выбора базы |

**Installation:**

Новых пакетов реестра нет. В `deploy/Dockerfile` единственный `apt-get install` после правки:

```bash
apt-get install -y --no-install-recommends git ca-certificates
```

Убрать из этой строки `curl` и `proxychains4`. Удалить весь `RUN curl … cursor.com/install` и `ENV PATH="/root/.local/bin:…"`.

**Version verification:** `npm view` не запускался — ставить нечего. База сверена с официальным Dockerfile `nodejs/docker-node` ветки `24/bookworm-slim` (Node **24.24.0** на момент чтения, 2026-12-09). Тег в нашем файле оставить `node:24-bookworm-slim`.

## Package Legitimacy Audit

Фаза не ставит пакеты из npm, PyPI или crates. Шлюз slopcheck не запускался: проверять нечего.

| Package | Registry | Age | Downloads | Source Repo | slopcheck | Disposition |
|---------|----------|-----|-----------|-------------|-----------|-------------|
| — | — | — | — | — | — | Не требуется |

Образ `teddysun/xray` из прод-compose **убрать**, не оставлять и не заменять другим прокси.

**Packages removed due to slopcheck [SLOP] verdict:** none
**Packages flagged as suspicious [SUS]:** none

## Architecture Patterns

### System Architecture Diagram

Локальный запуск (то, что обещает DOCK-02):

```text
оператор
  │  docker compose up --build   (каталог deploy/)
  ▼
compose рендерит env из deploy/.env
  │  пустой обязательный секрет → процесс Node падает в loadConfig (D-06)
  ▼
контейнер mira, ROLE=all
  ├─ читает /etc/mira/config.yml   (bind ./config.yml)
  ├─ SQLite → том mira-data:/data
  ├─ git checkout → том mira-work:/work
  ├─ HTTPS напрямую → GitLab, Kaiten, API модели
  └─ GET :8080/healthz → {"status":"ok"}
```

Прод (DOCK-03) — тот же образ, роли `api` / `worker` / `poller` (профиль `polling`), Postgres и Redis как уже написано. Стрелки к `xray` и `cursor-agent-via-proxy` исчезают. Новую шину и базу в этом заходе не проектировать.

### Recommended Project Structure

```text
deploy/
├── Dockerfile              # без Cursor, proxychains и обёртки
├── entrypoint.sh           # как сейчас: exec node dist/entrypoints/main.js
├── docker-compose.yml      # один сервис mira
├── docker-compose.prod.yml # без сервиса xray
└── config.example.yml      # монтируется с хоста; slug модели не выдумывать здесь
```

Удалить, если фаза 1 их ещё не стёрла:

- `deploy/cursor-agent-via-proxy.sh`
- `deploy/proxychains.conf`
- `deploy/xray/config.example.json` (и пустой каталог `deploy/xray/`)

Не трогать приложение: `src/adapters/engine`, промпты, политику модели. Промпты и `profiles/` должны попасть в контекст сборки: процесс читает `prompts/review.v1.md`, `prompts/assistant.v1.md` и каталог `profiles/` от `WORKDIR /app`.

### Pattern 1: Один образ, роль снаружи

**What:** Картинка одна. `ROLE` выбирает режим уже внутри `main.ts`.
**When to use:** И локальный `all`, и прод `api`/`worker`/`poller`.
**Example:** текущий entrypoint, его не усложнять.

```sh
#!/bin/sh
set -eu
echo "Starting mira (ROLE=${ROLE:-all})"
exec node dist/entrypoints/main.js
```

Источник: `deploy/entrypoint.sh` в репозитории. Упоминаний Cursor в нём нет.

### Pattern 2: Секреты только с хоста

**What:** Обязательные переменные приходят в `environment` / `env_file`. В образ не запекаются. Пустая строка не заменяется дефолтом.
**When to use:** Любой секрет GitLab, Kaiten и ключ модели.
**Example:** локальный compose уже пишет `GITLAB_TOKEN: ${GITLAB_TOKEN}` без `:-`. Так и оставить. Для ключа модели — то же, с именем после фазы 1.

Прод уже кладёт секреты приложения через `env_file: .env` (путь от каталога compose-файла) и падает на `${POSTGRES_PASSWORD:?…}` / `${REDIS_PASSWORD:?…}`, если паролей инфраструктуры нет. Этот отказ сохранить.

### Pattern 3: Узкий контекст сборки

**What:** `.dockerignore` уже есть. Его дополнить, не заводить второй.
**When to use:** `COPY . .` при `context: ..` тащит всё, что файл не исключил. `.gitignore` на контекст Docker не действует.
**Оставить в контексте:** `package.json`, `package-lock.json`, `tsconfig.json`, `src/` (без тестов), `prompts/`, `profiles/`, `deploy/entrypoint.sh`.
**Добавить в исключения:** `.planning/`, `.cursor/`, `graphify-out/`, `scripts/`, `src/**/*.test.ts`.
**Не исключать:** `prompts/`, `profiles/`, lockfile, `tsconfig.json`.

### Anti-Patterns to Avoid

- **Новый multi-stage Dockerfile.** D-03.
- **`curl \| bash` чего угодно на сборке.** Именно это убираем вместе с установщиком Cursor.
- **Дефолт секрета в compose** (`${MODEL_KEY:-dummy}`). Обходит D-06: `loadConfig` считает непустую строку валидной.
- **Снос Postgres/Redis/api/worker из прод-файла.** Они уже есть. Отложенная идея запрещает делать разрез заново, а не откатывать уже написанный файл.
- **Новый sidecar «на всякий случай».** Гео-обход больше не нужен.
- **`USER node` в этом заходе.** Образ запускается от root, каталоги `/data` и `/work` создаются им. Смена пользователя сломает уже созданные тома. Не делать.
- **Живой `docker compose up` против настоящего GitLab как критерий фазы.** Для приёмки хватает файлов и `docker compose config`.

## Don't Hand-Roll

| Problem | Don't Build | Use Instead | Why |
|---------|-------------|-------------|-----|
| Установка рантайма | Свой базовый образ, nvm, копирование бинарника Node | `FROM node:24-bookworm-slim` | Официальный образ уже проверяет подпись дистрибутива Node |
| Checkout MR | Встроенный JS-git или вызов GitLab archive как замена | Пакет `git` и уже существующий `spawn('git')` | Код передаёт `GIT_TERMINAL_PROMPT=0` и вырезает токен из логов. Другой клиент — другая фаза |
| Проверка живости | curl/wget в образе или свой health-бинарник | Уже записанный `CMD node -e fetch(…/healthz)` | Глобальный `fetch` есть в Node 24. curl был нужен только установщику |
| Обход блокировок | Свой SOCKS, proxychains, xray | Прямой HTTPS | D-02. GitLab и Kaiten и так ходят напрямую |
| Имена секретов | Новая схема `OPENROUTER_*`, придуманная в этой фазе | Имена `required()` после фазы 1 | Фаза 1 ещё не зафиксировала строки. Неверное имя — либо мгновенный отказ, либо тихий пропуск ключа |

**Key insight:** сложность этой фазы в том, чтобы не принести вторую систему сборки и не переименовать секрет наугад. Каркас деплоя уже работает.

## Common Pitfalls

### Pitfall 1: CRLF в entrypoint

**What goes wrong:** Контейнер падает с `no such file or directory` на `#!/bin/sh`, либо `permission denied`.
**Why it happens:** Репозиторий клонируют на Windows. `+x` теряется. Установщик Cursor сейчас ещё и гоняет `sed` по обёртке прокси, но не по entrypoint.
**How to avoid:** В `.gitattributes` уже есть `deploy/entrypoint.sh text eol=lf` и `*.sh text eol=lf`. В Dockerfile оставить `chmod +x deploy/entrypoint.sh` и перенести `sed -i 's/\r$//'` на сам entrypoint, раз обёртка удаляется.
**Warning signs:** Образ собрался, `docker start` сразу пишет ошибку интерпретатора.

### Pitfall 2: Пустой секрет не роняет compose

**What goes wrong:** `docker compose config` для локального файла завершается с кодом 0 и предупреждением `variable is not set. Defaulting to a blank string`. Контейнер всё равно создаётся.
**Why it happens:** В `docker-compose.yml` секреты записаны как `${GITLAB_TOKEN}`, без `:?`. Проверенo 2026-12-09 на Compose v5.3.1: `--quiet` вернул 0, шесть переменных пустые.
**How to avoid:** Отказ по D-06 остаётся в `loadConfig()` (первая пустая обязательная переменная → `ConfigError`, процесс выходит). В compose не добавлять непустой дефолт. Не считать зелёный `config` доказательством, что секрет задан.
**Warning signs:** В отрендеренном yaml значение секрета — `""`, контейнер в `Restarting`.

### Pitfall 3: Прод-config падает без паролей инфраструктуры

**What goes wrong:** `docker compose -f deploy/docker-compose.prod.yml config` без `POSTGRES_PASSWORD` и `REDIS_PASSWORD` выходит с кодом 1 ещё до разговора про xray.
**Why it happens:** В файле стоит `${POSTGRES_PASSWORD:?set POSTGRES_PASSWORD in deploy/.env}` и то же для Redis. Проверено тем же CLI.
**How to avoid:** Проверку DOCK-03 гонять с заглушками этих двух паролей (не настоящие секреты). Заглушки не записывать в `deploy/.env`.
**Warning signs:** Ошибка интерполяции Postgres принята за «compose сломан целиком».

### Pitfall 4: Нет `deploy/config.yml` — Compose создаёт каталог

**What goes wrong:** Bind `./config.yml:/etc/mira/config.yml:ro` при отсутствующем файле превращается в каталог. Процесс не может прочитать YAML.
**Why it happens:** Исходный файл в git не лежит (есть только `deploy/config.example.yml`). Это уже описано в deployment.md: `cp config.example.yml config.yml`.
**How to avoid:** В инструкции плана 02-02 оставить этот шаг первым. Не делать вид, что example монтируется сам.
**Warning signs:** В контейнере `/etc/mira/config.yml` — директория, в логе ошибка чтения политики.

### Pitfall 5: Корневой `.env` не попадает в контейнер

**What goes wrong:** Оператор заполнил `.env` в корне репозитория, а процесс секретов не видит.
**Why it happens:** Интерполяция Compose читает `.env` из каталога compose-файла, то есть `deploy/.env`, когда команда идёт с `-f deploy/docker-compose.yml`. `.dockerignore` исключает `.env` и `.env.*`, внутрь образа они не копируются. `MIRA_ENV_FILE` по умолчанию `.env` в `/app`; если файла нет, `applyEnvFileIfPresent` просто возвращает false.
**How to avoid:** В инструкции писать: секреты для compose — `deploy/.env` или переменные оболочки. Не обещать, что корневой `.env` подхватится сам.
**Warning signs:** Локальный `npm start` работает, `compose up` сразу падает на missing env.

### Pitfall 6: Контекст сборки толще, чем кажется

**What goes wrong:** `COPY . .` после `npm ci` пересобирается из-за `.planning/`, `.cursor/`, локального `graphify-out/` (он в `.gitignore`, но не в `.dockerignore`).
**Why it happens:** Текущий ignore закрывает `node_modules`, `dist`, `.git`, `.env`, `docs`, каталог `test`. Тесты лежат в `src/**/*.test.ts`, каталога `test/` нет.
**How to avoid:** Дописать ignore, как в Pattern 3. `npm run build` тесты не компилирует (`tsconfig.json` их исключает), в рантайме они не нужны.
**Warning signs:** Контекст в логе сборки — сотни мегабайт при маленьком `src/`.

### Pitfall 7: `optionalDependencies` срезаны «заодно»

**What goes wrong:** Прод с `MIRA_QUEUE=redis` и `MIRA_STORE=postgres` падает на отсутствующем `pg` / `ioredis`.
**Why it happens:** Они в `optionalDependencies`. Текущий `npm ci` + `npm prune --omit=dev` их оставляет. Флаг `--omit=optional` их выкинет.
**How to avoid:** Команду сборки не менять. D-03.
**Warning signs:** Образ локального `all` жив, прод-worker не коннектится к Postgres.

### Pitfall 8: Фаза 1 ещё не влита, а образ уже «без Cursor»

**What goes wrong:** Картинка удовлетворяет DOCK-01, но процесс всё ещё ищет `cursor-agent`, потому что код старый.
**Why it happens:** Дорожка зависит от фазы 1. Dockerfile и движок меняются в разных фазах специально.
**How to avoid:** Планы фазы 2 исполнять после фазы 1. В образной фазе не подкладывать запасной вызов CLI.
**Warning signs:** В `dist/` после сборки остаются импорты `cli-headless-engine`.

### Pitfall 9: Скрипты прода всё ещё требуют ключ Cursor

**What goes wrong:** `scripts/app/up.sh` не доходит до compose, пока в `deploy/.env` пустой `CURSOR_API_KEY`.
**Why it happens:** И `up.sh`, и `gen-secrets.sh` держат список `CURSOR_API_KEY GITLAB_BASE_URL GITLAB_TOKEN KAITEN_BASE_URL KAITEN_TOKEN`.
**How to avoid:** В плане 02-02 заменить только ключ модели на имя после фазы 1. GitLab и Kaiten не переименовывать.
**Warning signs:** Документация уже без Cursor, а `up.sh` пишет «fill in Cursor credentials».

## Code Examples

Проверенные куски из репозитория и официальных документов. Это образец для правки, не новый дизайн.

### Что выкинуть из Dockerfile

```dockerfile
# Сейчас в deploy/Dockerfile — удалить целиком
RUN curl -fsSL https://cursor.com/install | bash
ENV PATH="/root/.local/bin:${PATH}"
# и из apt: curl proxychains4
# и строки про deploy/cursor-agent-via-proxy.sh
```

Оставить каркас: `FROM node:24-bookworm-slim`, `WORKDIR /app`, `COPY package.json package-lock.json`, `npm ci`, `COPY . .`, `npm run build && npm prune --omit=dev`, `ENV WORKSPACE_ROOT=/work MIRA_DB_PATH=/data/mira.db HEALTH_PORT=8080`, `EXPOSE 8080`, `ENTRYPOINT ["/app/deploy/entrypoint.sh"]`.

### Healthcheck, который уже работает без curl

```yaml
# deploy/docker-compose.yml
healthcheck:
  test:
    [
      "CMD",
      "node",
      "-e",
      "fetch('http://localhost:8080/healthz').then(r=>process.exit(r.ok?0:1)).catch(()=>process.exit(1))",
    ]
  interval: 30s
  timeout: 5s
  retries: 3
```

Ответ сервера: `200` и `{"status":"ok"}` (`src/entrypoints/api/server.ts`). Зависимости GitLab и модели эта проверка не трогает. Так и задумано в deployment.md.

### Обязательный секрет без заглушки

```yaml
# Локальный compose. Имя ключа модели подставить после фазы 1.
GITLAB_BASE_URL: ${GITLAB_BASE_URL}
GITLAB_TOKEN: ${GITLAB_TOKEN}
KAITEN_BASE_URL: ${KAITEN_BASE_URL}
KAITEN_TOKEN: ${KAITEN_TOKEN}
```

Пустая подстановка не равна дефолту. Документация Compose: `${VAR:?error}` нужен только там, где отказ должен случиться до создания контейнера. Для паролей Postgres/Redis в проде это уже так. Для секретов приложения отказ остаётся внутри процесса.

Источник интерполяции: [docs.docker.com/reference/compose-file/interpolation](https://docs.docker.com/reference/compose-file/interpolation). `.env` для подстановки ищется в каталоге первого файла `-f`, не в корне репозитория. `env_file` тоже считается от каталога compose-файла.

### git в процессе

```ts
// src/core/context/checkout.ts
const child = spawn('git', args, {
  cwd: options.cwd,
  env: { ...process.env, GIT_TERMINAL_PROMPT: '0' },
});
```

Образ должен дать бинарник `git` в `PATH`. Отдельный конфиг git не нужен.

## State of the Art

| Old Approach | Current Approach | When Changed | Impact |
|--------------|------------------|--------------|--------|
| `curl \| bash https://cursor.com/install` внутри образа | Процесс ходит в API модели обычным HTTPS из Node | Эта фаза, после фазы 1 | В образе не остаётся CLI и прокси |
| `proxychains4` + sidecar `xray` только для `cursor-agent` | Прямой egress | D-02 | Прод-сервис `xray` удалить |
| Healthcheck внешним curl | `node -e` + глобальный `fetch` | Уже в репозитории | curl из apt больше не нужен |

**Deprecated/outdated:**

- `CURSOR_AGENT_BIN`, `/usr/local/bin/cursor-agent-via-proxy`, `deploy/proxychains.conf`, `deploy/xray/` — убрать из деплоя.
- Инструкция «на сервере установлен Cursor CLI» в `docs/05-operations/deployment.md` — переписать в плане 02-02.
- ADR 011 по-прежнему разрешает egress в Cursor API. Его не переписывать пачкой в этой фазе. Операционная дока не должна требовать этот egress для запуска.

## Assumptions Log

| # | Claim | Section | Risk if Wrong |
|---|-------|---------|---------------|
| A1 | Имя переменной ключа модели (и нужна ли рядом переменная адреса API) появится только в фазе 1. Сейчас обязателен `CURSOR_API_KEY`, модель лежит в policy (`policy.model`), не в env. [ASSUMED] до чтения `loadConfig` после фазы 1 | Compose / DOCK-02 | Compose прокинет не то имя: процесс либо сразу умрёт, либо уйдёт в API без ключа |
| A2 | `ca-certificates` не выживает в `node:24-bookworm-slim` после `apt-get purge --auto-remove` с `RecommendsImportant=false`, потому что это не `.so`, от которого линкуется `node`. [ASSUMED] по чтению официального Dockerfile, без запуска `docker build` | Standard Stack | Лишняя строка apt безвредна. Если сертификатов нет и строку убрать — HTTPS к модели падает |
| A3 | Фаза 1 может сама удалить скрипты прокси (её D-06). План 02-01 всё равно не должен на них ссылаться и удаляет файлы, только если они ещё есть | Architecture | Двойное удаление в git — пустой коммит, не поломка |

**Если A1 закрыт к моменту планирования:** таблица пустеет по этой строке, в план пишутся конкретные имена из кода.

## Open Questions

1. **Как именно фаза 1 назовёт ключ и адрес модели?**
   - What we know: сейчас `loadConfig()` требует `CURSOR_API_KEY`, `GITLAB_BASE_URL`, `GITLAB_TOKEN`, `KAITEN_BASE_URL`, `KAITEN_TOKEN`. Адрес OpenRouter и имя переменных фаза 1 оставила на своё усмотрение. Модель сегодня в YAML (`deploy/config.example.yml`, поле `model`).
   - What's unclear: строковые имена после фазы 1. Планов фазы 1 в дереве ещё нет.
   - Recommendation: план 02-02 не содержит выдуманного имени. Первый шаг плана — прочитать `required()` в `src/config/index.ts` и `.env.example` и прокинуть ровно этот набор. Стабильны и уже известны четыре переменные GitLab/Kaiten. `CURSOR_API_KEY` и `CURSOR_AGENT_BIN` в compose быть не должно.

2. **Можно ли собрать образ на этой машине?**
   - What we know: клиент Compose v5.3.1 есть, `docker compose config` работает без демона. Демон Docker Desktop на 2026-12-09 не запущен (`npipe:////./pipe/dockerDesktopLinuxEngine` отсутствует).
   - What's unclear: будет ли демон к моменту исполнения.
   - Recommendation: приёмка по умолчанию — файлы и `compose config`. `docker build` — дополнительная проверка, когда демон есть. Секреты для сборки не нужны.

## Environment Availability

| Dependency | Required By | Available | Version | Fallback |
|------------|------------|-----------|---------|----------|
| Docker Compose CLI | DOCK-02, DOCK-03 (`config`) | ✓ | v5.3.1 | Проверка строк в yaml, если CLI пропадёт |
| Docker daemon | Необязательная сборка образа | ✗ | — | Приёмка файлами. Сборку не делать критерием, пока демон лежит |
| Node на хосте | `npm test` для контрактного теста | ✓ | v24.17.0 | — |
| git на хосте | Не нужен для приёмки образа | ✓ | 2.51.2.windows.1 | В образе git ставится своим `apt`, не с хоста |
| Сеть до GitLab / модели | Боевой ревью | не проверялась | — | Фаза её не требует |

**Missing dependencies with no fallback:**

- Нет. Запуск демона нужен только если исполнитель сам захочет `docker build`.

**Missing dependencies with fallback:**

- Docker daemon. Проверки ниже его не требуют.

Step 1.3: файла `.planning/graphs/graph.json` нет, граф фазы не запрашивался.

## Validation Architecture

### Test Framework

| Property | Value |
|----------|-------|
| Framework | `node --test` (встроенный), как в `package.json` |
| Config file | нет отдельного конфига; glob `src/**/*.test.ts` |
| Quick run command | `node --test src/deploy/*.test.ts` |
| Full suite command | `npm test` |

Демон Docker для этих тестов не нужен. Тест читает файлы с диска и при желании вызывает `docker compose config` (это клиент, проверено без демона).

Живой `docker compose up` и вызов модели в приёмку не входят. Сборка образа (`docker build -f deploy/Dockerfile .`) секретов не требует, но на этой машине демон выключен — в обязательный гейт её не ставить.

### Phase Requirements → Test Map

| Req ID | Behavior | Test Type | Automated Command | File Exists? |
|--------|----------|-----------|-------------------|-------------|
| DOCK-01 | Dockerfile на `node:24-bookworm-slim`, в apt есть `git`, нет `cursor.com`, `proxychains`, `cursor-agent`. Entrypoint не упоминает Cursor. Файлов обёртки и proxychains нет | unit, чтение файлов | `node --test src/deploy/dockerfile-contract.test.ts` | ❌ Wave 0 |
| DOCK-02 | Один сервис `mira`. В env есть GitLab, Kaiten и ключ модели (имя из `loadConfig` после фазы 1). Нет `CURSOR_API_KEY`. Есть тома `mira-data`, `mira-work`, mount политики, healthcheck с `/healthz`, порт `8080`. Секреты без непустого дефолта | unit + `docker compose config` | `node --test src/deploy/compose-contract.test.ts` и `docker compose -f deploy/docker-compose.yml config` | ❌ Wave 0 |
| DOCK-03 | `docker compose -f deploy/docker-compose.prod.yml config --services` при заглушках `POSTGRES_PASSWORD` и `REDIS_PASSWORD` не печатает `xray`. В файле нет `teddysun/xray`, `proxychains`, `CURSOR_AGENT_BIN`. Сервисы `postgres`, `redis`, `api`, `worker` на месте | unit + `docker compose config` | тот же compose-тест; см. команду ниже | ❌ Wave 0 |

Команда DOCK-03 без настоящих секретов (PowerShell, значения-заглушки только в процессе):

```powershell
$env:POSTGRES_PASSWORD='dummy'
$env:REDIS_PASSWORD='dummy'
docker compose -f deploy/docker-compose.prod.yml config --services
```

Ожидание после правки: в списке нет `xray`. Порядок строк не проверять. `poller` в списке не появится без `--profile polling` — это не регрессия.

Дополнительно, только если демон Docker запущен (не гейт):

```powershell
docker build -f deploy/Dockerfile -t mira-review-bot:test .
docker run --rm --entrypoint sh mira-review-bot:test -c "command -v git && command -v node && ! command -v proxychains4 && ! command -v cursor-agent"
```

Эта команда не ходит в API модели.

### Sampling Rate

- **Per task commit:** `node --test src/deploy/*.test.ts`
- **Per wave merge:** `npm test`
- **Phase gate:** `npm test` зелёный, плюс три команды `compose config` / файловые тесты выше. Полный `up` против GitLab не требуется.

### Wave 0 Gaps

- [ ] `src/deploy/dockerfile-contract.test.ts` — DOCK-01
- [ ] `src/deploy/compose-contract.test.ts` — DOCK-02 и DOCK-03
- [ ] Framework install: не нужен

Тесты класть под `src/`, потому что `npm test` смотрит только `src/**/*.test.ts`. Это контракт файлов, не код бота. В тест не импортировать движок и не поднимать сеть.

## Security Domain

`security_enforcement` в `.planning/config.json` не задан — раздел включён.

### Applicable ASVS Categories

| ASVS Category | Applies | Standard Control |
|---------------|---------|-----------------|
| V2 Authentication | нет пользовательского входа | Секреты сервиса только из env хоста. В образ и в git не класть |
| V3 Session Management | нет | — |
| V4 Access Control | да, без новой модели | Токен Kaiten остаётся read-only. Роль по-прежнему `ROLE`, не новый контур доступа |
| V5 Input Validation | да, уже в приложении | Пустой обязательный env роняет `loadConfig`. Compose не подставляет заглушку секрета |
| V6 Cryptography | нет нового | SCRAM у Postgres в прод-compose не трогать. Свой TLS не писать |

### Known Threat Patterns for this phase

| Pattern | STRIDE | Standard Mitigation |
|---------|--------|---------------------|
| `curl \| bash` установщика Cursor на сборке | Tampering | Удалить шаг. База — официальный `node:24-bookworm-slim`, git и сертификаты — apt |
| Секрет в слое образа | Information disclosure | Не передавать ключи через `ARG`/`ENV` сборки. `.dockerignore` уже режет `.env` и `.env.*` |
| Живой `deploy/xray/config.json` | Information disclosure | Файл в `.gitignore`. После удаления sidecar его не монтировать и не коммитить. Каталог на сервере (`${MIRA_BASE:-/opt/mira}/xray`) скриптом не чистить |
| Публикация порта 8080 | Information disclosure | Локальный compose уже публикует `8080:8080`, прод — `${HEALTH_PUBLISH:-127.0.0.1:8080}`. Не расширять. Healthcheck не возвращает секреты |
| Запись в Kaiten из контейнера | Elevation | Не добавлять. Токен только на чтение |

Образ остаётся от root. Вынести процесс в `USER node` в этой фазе нельзя: сломаются тома. Это известный остаток, не задача планов.

## Sources

### Primary (HIGH confidence)

- Репозиторий: `deploy/Dockerfile`, `deploy/docker-compose.yml`, `deploy/docker-compose.prod.yml`, `deploy/entrypoint.sh`, `deploy/cursor-agent-via-proxy.sh`, `.dockerignore`, `.gitattributes`, `src/config/index.ts`, `src/config/env-file.ts`, `src/entrypoints/api/server.ts`, `src/core/context/checkout.ts`, `scripts/app/gen-secrets.sh`, `scripts/app/up.sh`, `package.json`, `docs/05-operations/deployment.md`
- [nodejs/docker-node `24/bookworm-slim/Dockerfile`](https://github.com/nodejs/docker-node/blob/main/24/bookworm-slim/Dockerfile) — прочитан 2026-12-09. База Debian bookworm-slim, Node 24.24.0, git в образ не входит, после установки Node пакеты помечаются auto и снимаются `purge --auto-remove`
- [Compose interpolation](https://docs.docker.com/reference/compose-file/interpolation) — `${VAR}` пустеет с предупреждением, `${VAR:?err}` завершает рендер
- [Compose project `.env` и env_file](https://docs.docker.com/compose/how-tos/environment-variables/variable-interpolation/) — `.env` для подстановки берётся из каталога compose-файла; путь `env_file` тоже от этого каталога
- Прогон на машине: Compose v5.3.1, `docker compose config` локального файла без демона (exit 0, пустые секреты), прод-файл без паролей (exit 1), с заглушками паролей список сервисов включает `xray`

### Secondary (MEDIUM confidence)

- Поведение apt в том же официальном Dockerfile: `ca-certificates` не выглядит зависимостью `.so` бинарника node, поэтому явную установку надо сохранить. Образ не собран, содержимое слоёв не смотрели

### Tertiary (LOW confidence)

- Нет

## Metadata

**Confidence breakdown:**

- Standard stack: HIGH — образ, пакеты и команды сборки уже в репозитории, база сверена с официальным Dockerfile
- Architecture: HIGH — оба compose и entrypoint прочитаны, решения фазы закрывают развилки
- Pitfalls: HIGH для CRLF, пустых секретов и прод-интерполяции (проверено CLI); MEDIUM для судьбы `ca-certificates` внутри несобранного slim

**Research date:** 2026-12-09
**Valid until:** 2026-01-08 (стабильный деплой; пересмотреть, если фаза 1 назовёт секреты иначе — тогда обновить только A1 и план 02-02)

## Planner Handoff — ровно два плана

### 02-01 Образ и entrypoint

- Править `deploy/Dockerfile` на месте. Не менять порядок `npm ci` → `COPY . .` → `build` → `prune --omit=dev`.
- Apt: `git` и `ca-certificates`. Убрать `curl`, `proxychains4`, установщик Cursor, `PATH` на `/root/.local/bin`, копирование обёртки.
- `chmod +x` и `sed` перевода строк — на `deploy/entrypoint.sh`. Логику entrypoint не менять.
- Удалить скрипты прокси и `proxychains.conf`, если они ещё в дереве. Строку про `proxychains.conf` убрать из `.gitattributes`.
- Дописать существующий `.dockerignore`. Не исключать `prompts/` и `profiles/`.
- Тест DOCK-01. Исходники приложения не менять.

### 02-02 Compose и как им пользоваться

- `deploy/docker-compose.yml`: один сервис, те же тома и порт `8080`, тот же healthcheck. Секреты — GitLab, Kaiten и ключ модели под именем из фазы 1. Без `CURSOR_API_KEY` и без непустого дефолта.
- `deploy/docker-compose.prod.yml`: удалить сервис `xray`, `depends_on: xray`, том `proxychains.conf`, `CURSOR_AGENT_BIN`. Postgres, Redis, api, worker, poller, якоря и `${VAR:?}` паролей не переписывать.
- `scripts/app/gen-secrets.sh` и `scripts/app/up.sh`: то же переименование ключа. Текст «Cursor credentials» убрать.
- Удалить `deploy/xray/`, строку `deploy/xray/config.json` из `.gitignore` по желанию, раз каталога не будет.
- Обновить `docs/05-operations/deployment.md`: образ без Cursor CLI и proxychains, запуск через compose, секреты из `deploy/.env`, egress напрямую, прод без sidecar. Раздел мощности не переписывать, кроме фраз «поставьте Cursor CLI».
- Одна строка в `docs/_ai/codebase-map.md` про состав `deploy/`.
- Тесты DOCK-02 и DOCK-03.
- Не реализовывать разрез api/worker заново и не писать ревью.
