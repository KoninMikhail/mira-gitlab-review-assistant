# Phase 1: Избавление от Cursor - Context

**Gathered:** 2026-12-09
**Status:** Ready for planning
**Source:** Разговор. Пользователь отказался от Cursor в пользу OpenRouter или похожего API и попросил две фазы со своими планами.

<domain>
## Phase Boundary

Ревью MR и ответ ассистента в треде идут в OpenAI-совместимый HTTP. Процесс больше не запускает Cursor и не требует его ключа. Образ, compose и прокси — фаза 2. Каталог `.cursor/` репозитория не трогать.

</domain>

<decisions>
## Implementation Decisions

### Движок
- **D-01:** Один адаптер на chat completions, совместимый с OpenAI. По умолчанию OpenRouter (`https://openrouter.ai/api/v1`). Адрес, ключ и модель — из конфига, чтобы провайдера можно было сменить без новой фазы.
- **D-02:** Тот же порт, что сейчас закрывает `CliHeadlessEngine`: и `ReviewEngine`, и `AssistantEngine`. Ядро оркестратора не переписывать.
- **D-03:** Находки — текущая JSON-схема. Невалидный ответ — retry, затем деградация, как сейчас. Не выдумывать новый формат ревью.
- **D-04:** Без LangChain, SDK агентов и локального `cursor-agent`. Обычный HTTP из процесса Node.

### Выпил
- **D-05:** Удалить CLI-адаптер, failover ключей Cursor, `CURSOR_API_KEY`, ротацию этого ключа, зависимость `@cursor/sdk`, если она только для движка. Политика модели больше не хранит slug Cursor.
- **D-06:** Скрипты прокси и упоминания `cursor-agent` в рантайме уходят. Правка Dockerfile и compose — не здесь, это фаза 2. В фазе 1 код просто перестаёт их звать.
- **D-07:** `.cursor/rules`, `AGENTS.md` и прочие правила разработки репозитория остаются.

### Планы
- **D-08:** Два плана. Первый — HTTP-адаптер, конфиг и тесты на фейковом HTTP, Cursor ещё может лежать в дереве. Второй — удаление Cursor из рантайма, конфига, секретов и тестов.

### Claude's Discretion
- Имена переменных окружения и поле политики, если смысл ясен: адрес, ключ, модель.
- Как именно просить structured output у провайдера, лишь бы схема находок и деградация сохранились.
- Нужен ли запасной ключ. Failover пула Cursor не переносить, если один ключ достаточен.

</decisions>

<specifics>
## Specific Ideas

Пользователь сказал «openrouter или чего то такого»: не привязываться к одному вендору жёстче, чем дефолтный адрес. Ревью и чат оба сейчас сидят в `CliHeadlessEngine`.

</specifics>

<canonical_refs>
## Canonical References

**Downstream agents MUST read these before planning or implementing.**

### Порты и текущий движок
- `src/adapters/engine/cli/cli-headless-engine.ts` — текущие `ReviewEngine` и `AssistantEngine`
- `src/core/ports/index.ts` — контракты портов
- `docs/04-architecture/adr/004-review-engine-port-cli-then-sdk.md` — старое решение CLI → SDK. Эта фаза его заменяет
- `docs/04-architecture/adr/001-hexagonal-architecture.md` — ядро не знает про вендора

### Конфиг и секреты
- `src/config/index.ts` — обязательные переменные на старте
- `docs/04-architecture/adr/019-live-secret-rotation.md` — ротация ключей без рестарта
- `docs/04-architecture/adr/020-cursor-key-failover.md` — пул ключей Cursor, не переносить как есть

</canonical_refs>

<code_context>
## Existing Code Insights

### Reusable Assets
- `CliHeadlessEngine` уже реализует оба порта и умеет деградацию при плохом выводе. Новый адаптер повторяет этот контракт, не оркестратор.
- Схема находок и промпты (`prompts/review.v1.md`, `prompts/assistant.v1.md`) остаются.

### Established Patterns
- Гексагон: адаптер в `src/adapters/`, связка только в `src/entrypoints/main.ts`.
- Тесты ядра без сети. Адаптер движка тестируется фейковым spawn. Новый — фейковым HTTP.

### Integration Points
- `src/entrypoints/main.ts` и `src/entrypoints/cli/poc.ts` собирают движок.
- `PUT /admin/secrets` сейчас крутит `CURSOR_API_KEY`.

</code_context>

<deferred>
## Deferred Ideas

- Образ, compose, proxychains, xray sidecar — фаза 2.
- Надёжность очереди и честный результат — workstream `v1`.
- Конкретная модель не фиксируется фазой.

</deferred>

---

*Phase: 01-cursor-out*
*Context gathered: 2026-12-09*
