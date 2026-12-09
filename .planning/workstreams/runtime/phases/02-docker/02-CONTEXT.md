# Phase 2: Переезд в Docker - Context

**Gathered:** 2026-12-09
**Status:** Ready for planning
**Source:** Разговор. Пользователь хочет docker-образ и compose для запуска после выпила Cursor.

<domain>
## Phase Boundary

Образ и compose, которыми бот реально стартует без Cursor. Код движка уже заменён фазой 1. Новую логику ревью здесь не писать.

</domain>

<decisions>
## Implementation Decisions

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

</decisions>

<specifics>
## Specific Ideas

Картинка и compose уже лежат в `deploy/`. Их не создавать с нуля, а снять с них Cursor. Пользователь хочет поднять бота compose-ом, а не ставить CLI на хост.

</specifics>

<canonical_refs>
## Canonical References

**Downstream agents MUST read these before planning or implementing.**

### Уже существующий деплой
- `deploy/Dockerfile` — сейчас ставит Cursor CLI и proxychains
- `deploy/docker-compose.yml` — один контейнер, тома, healthcheck
- `deploy/docker-compose.prod.yml` — sidecar прокси для Cursor
- `deploy/entrypoint.sh` — вход в контейнер
- `docs/05-operations/deployment.md` — как это описано людям

### Что фаза 1 уже меняет
- `.planning/workstreams/runtime/phases/01-cursor-out/01-CONTEXT.md` — ключ модели и отсутствие `cursor-agent`

</canonical_refs>

<code_context>
## Existing Code Insights

### Reusable Assets
- Healthcheck в compose уже дергает `http://localhost:8080/healthz`.
- Тома `mira-data` и `mira-work` уже есть. Политика монтируется в `/etc/mira/config.yml`.

### Established Patterns
- Один образ, несколько ролей. MVP — роль `all` в одном контейнере.
- Секреты приходят из env хоста, не запекаются в образ.

### Integration Points
- Переменные, которые валидирует `src/config/index.ts` после фазы 1, должны совпасть с env compose.

</code_context>

<deferred>
## Deferred Ideas

- Разрезание на api/worker и Redis/Postgres — позже, не этот заход.
- Выдача доступа боту к пилотным репозиториям — оргвопрос, не образ.

</deferred>

---

*Phase: 02-docker*
*Context gathered: 2026-12-09*
