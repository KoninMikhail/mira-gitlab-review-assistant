# Phase 1: Избавление от Cursor — Research

**Researched:** 2026-12-09
**Domain:** OpenAI-совместимый chat completions вместо `cursor-agent`
**Confidence:** HIGH

<user_constraints>
## User Constraints (from CONTEXT.md)

### Locked Decisions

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

### Deferred Ideas (OUT OF SCOPE)
- Образ, compose, proxychains, xray sidecar — фаза 2.
- Надёжность очереди и честный результат — workstream `v1`.
- Конкретная модель не фиксируется фазой.
</user_constraints>

<phase_requirements>
## Phase Requirements

| ID | Description | Research Support |
|----|-------------|------------------|
| CUR-01 | Ревью и ответ ассистента идут в OpenAI-совместимый HTTP. По умолчанию OpenRouter: адрес, ключ и модель из конфига | План 01-01: `OpenAiChatEngine` + `readLlmSettings`. План 01-02: `main.ts` и `poc.ts` собирают его вместо CLI |
| CUR-02 | Находки остаются по текущей JSON-схеме. Невалидный ответ деградирует и не выглядит полным результатом | Адаптер зовёт существующий `validateFindings`. Схема-ошибка — один retry, затем throw. Пайплайн уже превращает throw в `engine-unavailable` |
| CUR-03 | Процесс не запускает `cursor-agent` и не требует `CURSOR_API_KEY` | План 01-02: выпил CLI, `@cursor/sdk`, пула ключей; `loadConfig` требует `LLM_API_KEY`, не `CURSOR_API_KEY` |
| CUR-04 | Каталог `.cursor/` для разработки репозитория не удаляется | Ни один план не трогает `.cursor/`. Сторож: каталог правил на месте после выпила |
</phase_requirements>

## Summary

Ревью сейчас делает `CliHeadlessEngine`: он рендерит `prompts/review.v1.md`, запускает `cursor-agent` в каталоге чекаута и достаёт JSON находок из `findings.json` или из fenced-блока. Ассистент — тот же класс, другой промпт, текст ответа. Оба порта уже есть. Оркестратор при любом throw движка не публикует «успешное пустое ревью»: он ставит деградацию `engine-unavailable`.

Новый адаптер повторяет этот контракт обычным `POST .../chat/completions` через глобальный `fetch`. Пакет OpenAI и `@openrouter/sdk` не ставить: D-04 запрещает SDK, а `fetch` в Node 24 уже есть. Схему находок не менять. Провайдерский `strict` JSON Schema не использовать: текущая схема для него не подходит, а допуск ответа всё равно делает локальный ajv.

Ключевой разрыв с CLI: промпт говорит модели «прочитай репозиторий и запиши `findings.json`». У chat completions нет ни файлов, ни инструментов. Дифф уже лежит в `ReviewContext.diff`. Адаптер дописывает его в запрос и сам читает из чекаута только слой C (`AGENTS.md`, `.cursor/rules`), иначе ADR 013 молча пропадёт. Файлы промптов не переписывать.

**Primary recommendation:** план 01-01 добавляет HTTP-адаптер и разбор `LLM_*`, не выключая Cursor. План 01-02 переключает composition root и удаляет Cursor из процесса, конфига и тестов. Dockerfile, compose и прокси не трогать.

## Architectural Responsibility Map

| Capability | Primary Tier | Secondary Tier | Rationale |
|------------|-------------|----------------|-----------|
| Сборка промпта, HTTP, разбор ответа, retry схемы | API / Backend (адаптер) | — | Порт `ReviewEngine` / `AssistantEngine`. Ядро про вендора не знает |
| Валидация находок и деградация «движок недоступен» | API / Backend (core) | — | `validateFindings` и `createReviewPipeline` уже есть. Их не переписывать |
| Адрес, ключ, модель, ротация секрета | API / Backend (config + entrypoint) | — | Ранний fail в `loadConfig`. Сборка движка только в `entrypoints/` |
| Дифф MR | API / Backend (core context) | Адаптер только вкладывает уже порезанный `context.diff` | Партиция и бюджет остаются в core |
| Слой C правил репозитория MR | API / Backend (адаптер) | — | Раньше их читал `cursor-agent` из cwd. HTTP должен вложить текст сам |
| Каталог `.cursor/` этого репозитория | — | — | Правила разработки. Не рантайм бота и не цель удаления |
| Образ и compose | — | — | Фаза 2 |

## Project Constraints (from .cursor/rules/)

- Гексагон: `core` не импортирует `adapters`. Новый движок — `src/adapters/engine/http/`. Связка только в `src/entrypoints/main.ts` и `src/entrypoints/cli/poc.ts`.
- Kaiten строго read-only. Этот этап Kaiten не пишет и адаптер трекера не меняет.
- Отказ от CLI/SDK в пользу HTTP — новое ADR в `docs/04-architecture/adr/` (следующий номер **023**), со статусом supersede у 004, 020 и 022. Оглавление `adr/README.md` обновить. Формат — rule `adr.mdc`.
- После смены карты кода обновить выжимку `docs/_ai/` (architecture, tech-stack, integrations, codebase-map), не копируя туда длинный гайд.
- Секреты (`.env`, ключи) не коммитить. В лог не попадает сырой ключ: поле с именем `*apiKey*` / `authorization` уже маскирует `src/observability/redact.ts`.
- Коммиты — Conventional Commits, по завершённым планам. Push не делать.

## Plan Split (locked)

Ровно два плана. Не объединять и не добавлять третий.

### 01-01 — HTTP-адаптер, конфиг, фейковый HTTP

Cursor в дереве остаётся. `loadConfig` всё ещё требует `CURSOR_API_KEY`, пока 01-02 его не снимет. `main.ts` в этом плане не переключать: иначе выпил и адаптер слипнутся в один план.

Сделать:

- `src/config/llm.ts` — `readLlmSettings(env)`.
- `src/adapters/engine/render-prompt.ts` — перенести туда `renderPrompt` / `renderAssistantPrompt` из CLI. CLI реэкспортит, его тесты остаются зелёными.
- `src/adapters/engine/http/openai-chat-engine.ts` — оба порта.
- Тесты на внедрённом `fetch`, без сети и без `cursor-agent`.

TDD (red-green-refactor), это бизнес-логика:

1. Разбор настроек: дефолтный адрес, обязательные ключ и модель, срез хвостовых `/`.
2. `review`: POST, заголовок Bearer, модель из опций, в теле есть текст `context.diff`.
3. Успешный `content` проходит через `validateFindings` и возвращает доменный результат.
4. Невалидный JSON или провал схемы: ровно один повтор, затем throw с текстом `Review degraded after retry`. Это не `ReviewResult`.
5. HTTP не-2xx, таймаут, пустой `choices`: без повтора «как плохой JSON».
6. `reply`: текст комментария, без `response_format`.

Не TDD: перенос функций рендера, комментарии.

### 01-02 — выпил Cursor из рантайма

Сделать:

- `loadConfig` требует `LLM_API_KEY` и `LLM_MODEL`. `CURSOR_API_KEY` не читается.
- `main.ts` и `poc.ts` создают HTTP-движок. Флаги `--cursor-bin` / `CURSOR_AGENT_BIN` убрать.
- `PUT /admin/secrets` крутит `LLM_API_KEY` одной строкой. Массив ключей больше не принимается.
- Удалить `src/adapters/engine/cli/`, заготовки `sdk/` и `cloud/`, `src/config/cursor-keys.ts`, зависимость `@cursor/sdk` (`npm uninstall @cursor/sdk`). В `src/` пакета нет ни одного импорта SDK — это проверено поиском.
- `defaultProjectPolicy.model` больше не `cursor-grok-4.6-high-fast`. Пустая строка значит «взять `LLM_MODEL`». Не подставлять slug конкретного вендора: фаза модель не фиксирует.
- Тексты `unavailable-review.ts`, где сказано «Cursor», «CURSOR» или «xray», переписать на ключ модели и сеть. Классификатор оставить на общих фразах (`status code 401`, `timed out`, `rejected model`).
- Обновить тесты, которые ждут `CURSOR_API_KEY`, `cursor-agent` и slug Cursor.
- ADR 023. Точечно поправить справочник env и `docs/_ai/`. В `deploy/config.example.yml` убрать slug Cursor из `model` (ключ опустить, чтобы сработал env). Это политика, не образ.
- Не редактировать `deploy/Dockerfile`, `deploy/docker-compose*.yml`, `deploy/cursor-agent-via-proxy.sh`, proxychains, xray.
- Не редактировать `scripts/app/up.sh` и `scripts/app/gen-secrets.sh`. Они проверяют секреты и поднимают compose. Их вместе с compose заберёт фаза 2. После этой фазы `npm start` хочет `LLM_*`, а `up.sh` ещё называет `CURSOR_API_KEY` — это шов, не дыра плана 1.

TDD в 01-02 — только новая семантика конфига и секретов:

- `loadConfig` без `CURSOR_API_KEY` проходит, если заданы `LLM_API_KEY`, `LLM_MODEL` и прежние GitLab/Kaiten.
- Без `LLM_API_KEY` или `LLM_MODEL` — `ConfigError`.
- `PUT` с массивом ключей модели — отказ. Одна строка — успех.
- Дефолт политики не содержит `cursor-`.

Удаление файлов, `npm uninstall` и ADR — не red-green. Сначала починить тесты, которые описывают новое поведение, потом снести старый код, чтобы сюит стал зелёным.

## Standard Stack

### Core

| Library | Version | Purpose | Why Standard |
|---------|---------|---------|--------------|
| глобальный `fetch` (Node) | Node 24.17.0 на этой машине; `engines.node` `>=24` | `POST /chat/completions` | Уже так ходят GitLab и Kaiten (`FetchLike`). Новый HTTP-клиент не нужен |
| `ajv` | `^8.20.0` в `package.json`, импорт `ajv/dist/2020.js` | Схема `schema/findings.schema.json` | Уже компилируется в `validateFindings`. Второй валидатор не заводить |

### Supporting

Нет. Ротацию секрета, редэкшн логов и рендер `{{placeholders}}` переиспользовать.

### Alternatives Considered

| Instead of | Could Use | Tradeoff |
|------------|-----------|----------|
| `fetch` + chat completions | `@openrouter/sdk` или пакет `openai` | D-04: обычный HTTP. SDK привязывает к вендору и тащит лишний рантайм. В доке OpenRouter пример со SDK есть — не брать |
| `response_format: json_object` + ajv | `json_schema` + `strict: true` | Strict принимает только подмножество JSON Schema. Наша схема — draft 2020-12, `$ref`, `minLength`, `minimum`, необязательные поля. OpenRouter прямо пишет, что strict на каждом endpoint не гарантирован. Локальный ajv уже является контрактом |
| Один ключ | Пул как ADR 020 | Дискреция: пул не переносить. Один ключ достаточен. 429 не крутит второй ключ |
| Вложить `context.diff` | Оставить «прочитай cwd» | У модели нет cwd. Без диффа ревью слепое |

**Installation:** ничего не ставить.

```bash
# план 01-02, удаление неиспользуемой зависимости
npm uninstall @cursor/sdk
```

**Version verification:** новых пакетов нет. `npm view` не запускался. Node на машине: `v24.17.0`, npm `11.13.0`.

## Package Legitimacy Audit

Новых внешних пакетов фаза не ставит. slopcheck не запускался. `@cursor/sdk` снимается, а не добавляется.

**Packages removed due to slopcheck [SLOP] verdict:** none
**Packages flagged as suspicious [SUS]:** none

## Architecture Patterns

### System Architecture Diagram

```text
ReviewJob
  → createReviewPipeline (core, без изменений)
      → ContextBuilder: checkout + ReviewContext.diff
      → partition: юнит с уже урезанным diff
      → OpenAiChatEngine.review(context)
            → render prompts/review.v1.md
            → дописать diff + AGENTS.md + .cursor/rules чекаута
            → POST {LLM_BASE_URL}/chat/completions
                 Authorization: Bearer LLM_API_KEY
                 body.model = policy.model или LLM_MODEL
            → 2xx и JSON проходит validateFindings → ReviewResult
            → невалидный JSON → тот же POST ещё один раз → иначе throw
      → catch в pipeline → unavailableReviewResult (degradations: engine-unavailable)
      → Publisher

Note hook (assistant)
  → OpenAiChatEngine.reply(request)
      → тот же URL, без response_format
      → message.content как текст комментария
      → пусто или не-2xx → throw (повтора нет, как у CLI)
```

Решение «ретраить или бросить» сидит в адаптере. Решение «throw = неполное ревью» сидит в существующем pipeline. Второе не переписывать.

### Recommended Project Structure

```text
src/
├── adapters/engine/
│   ├── render-prompt.ts          # общий рендер {{placeholders}}
│   └── http/
│       ├── openai-chat-engine.ts
│       └── openai-chat-engine.test.ts
├── config/
│   └── llm.ts                    # readLlmSettings
└── entrypoints/main.ts           # только план 01-02
```

Имя класса: `OpenAiChatEngine`. Каталог `http/`, не `openrouter/`: адрес сменный.

### Pattern 1: внедряемый fetch, как у Kaiten

**What:** прод зовёт глобальный `fetch`, тест подставляет фейк. Сигнатуру расширить телом и `signal` — у Kaiten их нет, chat completions без них не живёт.
**When to use:** каждый вызов ревью и ассистента.
**Example:**

```typescript
// По образцу src/adapters/tracker/kaiten/http.ts
export type FetchLike = (
  input: string,
  init?: {
    method?: string;
    headers?: Record<string, string>;
    body?: string;
    signal?: AbortSignal;
  },
) => Promise<{
  ok: boolean;
  status: number;
  statusText: string;
  json(): Promise<unknown>;
  text(): Promise<string>;
}>;
```

### Pattern 2: запрос chat completions

**What:** один нестриминговый POST. Корень API — до `/v1` включительно, путь `/chat/completions` добавляет адаптер.
**When to use:** и `review`, и `reply`.
**Example:**

```typescript
// Source: https://openrouter.ai/docs/api/reference/overview
// Дефолт base https://openrouter.ai/api/v1 → …/api/v1/chat/completions
await fetch(`${baseUrl.replace(/\/+$/, '')}/chat/completions`, {
  method: 'POST',
  headers: {
    Authorization: `Bearer ${apiKey}`,
    'Content-Type': 'application/json',
  },
  body: JSON.stringify({
    model,
    messages: [
      { role: 'system', content: system },
      { role: 'user', content: user },
    ],
    response_format: { type: 'json_object' }, // только review
  }),
});
```

Заголовки `HTTP-Referer` и `X-OpenRouter-Title` не слать: они для витрины OpenRouter и ломают смену провайдера. [CITED: https://openrouter.ai/docs/api/reference/overview]

### Pattern 3: JSON mode, не strict schema

**What:** для ревью `response_format: { type: "json_object" }`. Промпт уже требует JSON — это условие режима. Ответ всё равно прогнать через `validateFindings`.
**When to use:** только `review`. `reply` поле не ставит: иначе ассистент обязан вернуть JSON и сломает комментарий.
**Example:**

```typescript
// Source: https://platform.openai.com/docs/api-reference/chat/create
// json_object — валидный JSON, не соответствие нашей схеме.
// strict: true — только подмножество JSON Schema. Нашу схему так не слать.
response_format: { type: 'json_object' }
```

Если провайдер ответил 400 и в теле есть `response_format`, один повтор без этого поля, затем обычный разбор. Это не retry схемы. Любой другой не-2xx — сразу throw.

### Pattern 4: ошибка, которую уже понимает классификатор

**What:** текст throw подобрать под `classifyUnavailableError` в `src/core/unavailable-review.ts`, чтобы пайплайн выбрал вид без правки ядра в плане 01-01.
**When to use:** каждый отказ HTTP.
**Example:**

```typescript
// Уже в core: /status code 401|invalid api key/ → auth
// /timed out|network/ → network
// /rejected model|unknown model|model .* not (available|found)/ → model
// иначе → output, включая «Review degraded after retry»
throw new Error(`LLM rejected api key: status code ${status}`);
throw new Error(`LLM request timed out after ${timeoutMs}ms`);
throw new Error(`LLM rejected model: status code ${status}`);
```

План 01-02 меняет русские фразы для MR, не эти регулярки.

### Pattern 5: что класть в сообщение

**What:** файлы `prompts/*.md` не менять. Адаптер добавляет хвост, которого в шаблоне нет.

- Короткий system: нет файловой системы и инструментов; ревью — один JSON-объект в `content`; ассистент — только текст комментария.
- User: результат `renderPrompt` / `renderAssistantPrompt`.
- Хвост: `# Unified diff` и `context.diff`.
- Хвост слоя C: `AGENTS.md` и файлы `.cursor/rules` **чекаута MR** (`workspaceDir`), не каталог разработки этого репозитория. Лимит 48 КиБ суммарно, дальше обрезка с пометкой в том же хвосте. Нет файлов — хвост пустой.
- Не писать `findings.json` на диск. Не звать `git`. Не копировать `process.env` в запрос и не в дочерний процесс.

**When to use:** каждый вызов. Дифф уже нарезан партицией; второй раз репозиторий не читать.

### Anti-Patterns to Avoid

- **Тянуть `@openrouter/sdk` или `openai`.** D-04. Пример в доке OpenRouter — не норма для этого репо.
- **Слать `schema/findings.schema.json` с `strict: true`.** Схема не из подмножества strict. 400 на каждом ревью выглядит как мёртвая модель.
- **Считать ответ годным, если HTTP 200.** Годным его делает только `validateFindings`. Иначе пустой `verdict: ok` уедет в MR как полное ревью.
- **Повторять 401, 429, 5xx и таймаут как «плохой JSON».** Повтор дорогой. CLI так не делает: retry только у кода 0 с битым JSON.
- **Отдавать модели `process.env`.** CLI сейчас мержит всё окружение в `cursor-agent`, и тот видит `GITLAB_TOKEN`. HTTP шлёт только Bearer и текст промпта. Это закрытие, не регрессия.
- **Импортировать адаптер из `core`.** Даже ради общего рендера промпта.
- **Удалять `.cursor/` этого репозитория** вместе с выпилом рантайма. CUR-04.
- **Править Dockerfile и compose** «заодно». Фаза 2.

## Don't Hand-Roll

| Problem | Don't Build | Use Instead | Why |
|---------|-------------|-------------|-----|
| HTTP-клиент, ретраи сети, пул соединений | Свой клиент | `fetch` + `AbortSignal.timeout` | Один POST, таймаут 10 минут как у CLI (`600_000`) |
| Проверка находок | Новый парсер полей | `validateFindings` | Схема, snake_case и маппинг в домен уже там |
| Плейсхолдеры промпта | Второй шаблонизатор | Вынесенный `renderPrompt` | Тот же контракт `{{task.*}}`, `{{ci.*}}`, профиль |
| Пул ключей | Второй `KeyFailoverEngine` | Один `LLM_API_KEY` | Дискреция и D-05 |
| Строгий JSON от провайдера | Переписывание схемы под strict | `json_object` + ajv + один retry | Провайдер schema не гарантирует; деградация уже в pipeline |
| Чтение diff заново | `git diff` внутри адаптера | `context.diff` | Иначе обойдём бюджет партиции |

**Key insight:** сложность не в HTTP, а в том, что CLI был агентом с диском. Chat completions — один ответ. Всё, что модель должна видеть, должно уже лежать в теле запроса. Всё, что отличает полное ревью от сбоя, уже умеет pipeline, если адаптер бросает ошибку, а не возвращает пустой `ok`.

## Runtime State Inventory

Фаза заменяет движок и имя секрета. После правки файлов старое имя остаётся только снаружи git.

| Category | Items Found | Action Required |
|----------|-------------|------------------|
| Stored data | В `src/adapters/store` нет ни `cursor`, ни модели. SQLite хранит результат ревью, не ключ | Код не мигрирует строки. Старые записи живут как есть |
| Live service config | Боевой `.env` / `deploy/.env` на хосте (не в git) всё ещё может содержать `CURSOR_API_KEY`. Compose до фазы 2 тоже прокидывает это имя | Нет скрипта миграции. После 01-02 процесс без `LLM_API_KEY` не стартует. Человек кладёт новый ключ. Compose и `scripts/app` — фаза 2 |
| OS-registered state | Установленный на Windows `cursor-agent` этой фазой не снимается. Сервис его больше не зовёт | Ничего не дерегистрировать. Образ без CLI — фаза 2 |
| Secrets/env vars | `CURSOR_API_KEY`, пул через запятую, `CURSOR_AGENT_BIN`. Ротация: `ROTATABLE_KEYS` в `runtime-secrets.ts` | В коде имя становится `LLM_API_KEY` (одно значение). Старое имя перестаёт читаться. Значение ключа в секрет-хранилище не переименовывать автоматически |
| Build artifacts | `node_modules/@cursor/sdk` и платформенные пакеты из lockfile. `dist/` после сборки | `npm uninstall @cursor/sdk` в 01-02, затем `npm run build`. Пока dist старый, `npm start` ещё несёт CLI |

**Ничего не найдено в Stored data по ключу Cursor** — проверено поиском по `src/adapters/store`.

## Common Pitfalls

### Pitfall 1: слепое ревью

**What goes wrong:** модель отвечает валидным JSON «замечаний нет», не видя diff.
**Why it happens:** шаблон говорит «diff доступен локально», а `{{diff}}` в нём нет. CLI читал файлы сам.
**How to avoid:** хвост с `context.diff` обязателен. Тест: фейковый fetch видит уникальную строку диффа в `body`.
**Warning signs:** в запросе нет `diff`, зато есть фраза «рабочая директория».

### Pitfall 2: успешный пустой результат

**What goes wrong:** битый JSON превращается в `{ verdict: "ok", findings: [] }` без `engine-unavailable`. В MR это выглядит как чистое ревью.
**Why it happens:** соблазн поймать ошибку внутри адаптера и вернуть мягкий результат.
**How to avoid:** как CLI — throw. Пайплайн сам ставит `UNAVAILABLE_REVIEW_NOTE`. Тест CUR-02 ждёт throw, не `ReviewResult`.
**Warning signs:** `review()` резолвится после невалидного тела.

### Pitfall 3: strict schema и 400

**What goes wrong:** каждый вызов падает, классификатор пишет «мёртвая модель».
**Why it happens:** `strict: true` отвергает `$ref` / `minLength` / необязательные поля. OpenRouter: поддержка structured outputs зависит от endpoint и может пропасть. [CITED: https://openrouter.ai/docs/guides/features/structured-outputs]
**How to avoid:** `json_object`. Контракт полей — только ajv. 400 про `response_format` — один повтор без поля.
**Warning signs:** в теле ошибки слова schema, strict, additionalProperties.

### Pitfall 4: повтор на 429 и 401

**What goes wrong:** двойная оплата или два отказа подряд, принятые за «плохой JSON».
**Why it happens:** цикл retry обёрнут вокруг всего `fetch`, а не вокруг `validateFindings`.
**How to avoid:** в цикл из двух попыток входят только HTTP 200, у которых не разобрался или не прошёл схему `content`. Отказ, `refusal`, пустые `choices` — вне цикла.
**Warning signs:** тест с 401 видит два вызова fetch.

### Pitfall 5: content не строка

**What goes wrong:** провайдер кладёт текст в массив частей или в `refusal`, адаптер падает на `JSON.parse` объекта.
**Why it happens:** дока OpenAI/OpenRouter показывает строку `message.content`. Часть совместимых шлюзов отдаёт массив `{ type, text }`.
**How to avoid:** принять строку и массив частей с полем `text`. Непустое `refusal` — throw без schema-retry. Не читать reasoning как JSON ревью.
**Warning signs:** `content` есть, парсер говорит «not a string» и сразу деградирует.

### Pitfall 6: обрезка JSON

**What goes wrong:** длинный diff, ответ обрезан, схема не сходится, после одного retry — деградация.
**Why it happens:** `max_tokens` не задан специально; у модели свой потолок.
**How to avoid:** не выдумывать лимит в этой фазе. Обрезка должна деградировать, а не публиковаться. Партиция уже режет diff.
**Warning signs:** ошибка ajv на неожиданном конце JSON, в логе большой `diff`.

### Pitfall 7: слой C исчез

**What goes wrong:** ревью игнорирует правила репозитория MR.
**Why it happens:** ADR 013 отдаёт слой C агенту в cwd. HTTP cwd не открывает.
**How to avoid:** прочитать `AGENTS.md` и `.cursor/rules` из `workspaceDir`, с лимитом и без выхода по symlink за этот каталог. Не читать `.env`.
**Warning signs:** промпт не содержит известную фразу из фиктивного `AGENTS.md` в тесте.

### Pitfall 8: ключ в логе и в URL

**What goes wrong:** ключ светится в ошибке провайдера или в query.
**Why it happens:** тело ошибки скопировали целиком, ключ подставили в URL.
**How to avoid:** ключ только в заголовке `Authorization`. Тело ошибки обрезать (как CLI, 4000 символов). В поля лога не класть заголовок целиком; имя поля `authorization` редэкшн уже гасит.
**Warning signs:** тест с ключом `sk-test-secret` находит его в `Error.message`.

### Pitfall 9: выпил задевает чужой spawn

**What goes wrong:** вместе с CLI пропадают `git` checkout.
**Why it happens:** поиск по `spawn` находит `src/core/context/checkout.ts`. Это git, не Cursor.
**How to avoid:** удалять только `src/adapters/engine/cli/` и упоминания `cursor-agent`. `spawn('git'` оставить.
**Warning signs:** падают тесты checkout, а не движка.

## Code Examples

### Успешный разбор ревью

```typescript
// Конверт: choices[0].message.content — строка JSON.
// Source: https://openrouter.ai/docs/api/reference/overview (chat completions)
// Дальше — существующий validateFindings (schema/findings.schema.json).
const content = choice.message.content;
const parsed = JSON.parse(stripFence(content));
return validateFindings(parsed);
```

Фенс снять, потому что текущий промпт просит ```json. Иначе валидный объект внутри ограды провалит `JSON.parse`.

### Деградация уже в ядре

```typescript
// src/core/orchestrator/pipeline.ts — не менять контракт
// все юниты бросили → unavailableReviewResult
// degradations: ['engine-unavailable']
// verdict формально ok, но isUnavailableReview === true,
// и публикатор не рисует заголовок «OK / 0 findings».
```

Адаптер обязан бросить, а не собрать этот объект сам.

### Настройки (дискреция, зафиксировать так)

| Переменная | Обязательность | Смысл |
|------------|----------------|-------|
| `LLM_BASE_URL` | нет | Корень API. Пусто → `https://openrouter.ai/api/v1` |
| `LLM_API_KEY` | да | Один ключ. Запятая не означает пул |
| `LLM_MODEL` | да | Slug провайдера. Дефолта-константы нет |

Модель вызова: `policy.model.trim() || llm.model`. YAML по-прежнему может переопределить модель проекта. Пустой дефолт политики не подставляет Cursor.

Таймаут вызова: `timeoutMs`, дефолт `600_000`, в запрос уходит `AbortSignal.timeout`. В тесте таймаут короткий, фейк уважает `signal`.

## State of the Art

| Old Approach | Current Approach | When Changed | Impact |
|--------------|------------------|--------------|--------|
| CLI `cursor-agent` в cwd, JSON с диска | Chat completions, JSON в `message.content`, проверка ajv | Эта фаза, ADR 023 заменяет 004 | Нет процесса Cursor и нет `CURSOR_API_KEY` |
| Пул ключей ADR 020 | Один `LLM_API_KEY` | Эта фаза | 401 деградирует, а не перебирает ключи |
| Зафиксированный slug ADR 022 | Модель только из конфига | Эта фаза; конкретный slug не выбирать | Policy больше не хранит `cursor-grok-4.6-high-fast` |
| Structured outputs strict | `json_object` + локальная схема | Дока OpenAI: strict — подмножество схемы; OpenRouter: не на каждом endpoint | Меньше 400, та же деградация |

**Deprecated/outdated:**

- `@cursor/sdk` в `package.json` не импортируется. Снять в 01-02. ADR 002 (TypeScript) остаётся; фраза «SDK как движок» закрывается ADR 023, текст 002 не переписывать.
- Заготовки `src/adapters/engine/sdk` и `cloud` — под Cursor. Удалить в 01-02, чтобы следующий агент их не «доделал».

## Assumptions Log

| # | Claim | Section | Risk if Wrong |
|---|-------|---------|---------------|
| A1 | Часть шлюзов отдаёт `message.content` массивом частей, не строкой. Дока OpenRouter и OpenAI в примерах показывает строку | Pattern 5, Pitfall 5 | Парсер только на строку уронит совместимый шлюз в деградацию. Код принимает оба вида |
| A2 | `AbortSignal.timeout` есть в Node 24. В этой сессии страницу Node не открывали; на машине Node `v24.17.0` | Don't Hand-Roll | Если API другой, таймаут через `AbortController` + `setTimeout`, как уже делает CLI |
| A3 | Поле `refusal` у сообщения бывает непустым и тогда `content` пуст. В выгруженной странице chat completions это не цитировалось отдельно | Pitfall 5 | Игнор refusal даст ложный retry. Худший случай — одна лишняя попытка и деградация |

Имена `LLM_*`, один ключ и `json_object` — не допущения, а выбор в рамках дискреции CONTEXT. Отдельное подтверждение человека не нужно.

## Open Questions

**Status: RESOLVED.** Ответы ниже уже записаны в планах 01-01 и 01-02. Решения не менялись.

1. **Боевой `.env` уже с `CURSOR_API_KEY`.**
   - What we know: код после 01-02 его не прочитает.
   - What's unclear: кто и когда положит `LLM_API_KEY` на хост.
   - Recommendation: в план 01-02 одной строкой в проверке: старт без нового ключа падает сразу. Сам файл `.env` не трогать. Compose — фаза 2.
   - Resolved: план 01-02. `loadConfig` не читает `CURSOR_API_KEY`. Без `LLM_API_KEY` или `LLM_MODEL` сразу `ConfigError`. Файл `.env` не правится. `deploy/Dockerfile` и compose остаются фазе 2.

2. **Модели без `json_object`.**
   - What we know: OpenAI описывает режим; OpenRouter обещает совместимый chat completions, но structured outputs помечает как «не все модели».
   - What's unclear: конкретная модель команды. Фаза её не фиксирует.
   - Recommendation: 400 с упоминанием `response_format` — один повтор без поля. Если и тогда не JSON — деградация, не новый фреймворк.
   - Resolved: план 01-01, тест `json mode 400`. Ответ 400 с `response_format` в теле — один повтор без этого поля. Если JSON всё равно невалиден — throw `Review degraded after retry`. Slug фазы нет: модель берётся из обязательного `LLM_MODEL`.

## Environment Availability

| Dependency | Required By | Available | Version | Fallback |
|------------|------------|-----------|---------|----------|
| Node.js | `fetch`, тесты, ESM | ✓ | v24.17.0 | — |
| npm | снятие `@cursor/sdk` в 01-02 | ✓ | 11.13.0 | — |
| Сеть до OpenRouter | живой прогон | не проверялась | — | Тесты фазы ходят в фейковый `fetch`. Живой ключ для приёмки планов не нужен |
| `cursor-agent` | больше не нужен рантайму | не требуется | — | Не ставить и не вызывать |

**Missing dependencies with no fallback:** нет.

**Missing dependencies with fallback:** живой OpenRouter не нужен для тестов плана.

Step 2.6: внешний CLI для реализации не нужен. Образ Docker не проверялся — он вне фазы.

## Validation Architecture

`workflow.nyquist_validation` включён. `workflow.tdd_mode` включён. Каркас тестов уже есть: `node:test`, `node:assert/strict`, файлы `src/**/*.test.ts` рядом с кодом. Отдельного jest/vitest-конфига нет.

### Test Framework

| Property | Value |
|----------|-------|
| Framework | `node:test` (встроен, Node 24.17.0) |
| Config file | none — скрипт `npm test` = `node --test "src/**/*.test.ts"` |
| Quick run command | `node --test src/adapters/engine/http/openai-chat-engine.test.ts` |
| Full suite command | `npm test` |

Перед коммитом плана, как в репозитории: `npm run typecheck`, `npm run lint`, `npm test`.

### Phase Requirements → Test Map

Команды ниже должны быть красными, пока кода нет (файла теста нет, либо утверждение не сходится). Исключение — CUR-04: это сторож «не удалять», он зелёный уже сейчас и краснеет только если каталог снести.

| Req ID | Behavior | Test Type | Automated Command | File Exists? |
|--------|----------|-----------|-------------------|-------------|
| CUR-01 | `review` и `reply` делают POST на `{base}/chat/completions`. База по умолчанию `https://openrouter.ai/api/v1`. В заголовке Bearer из опций, в теле — `model`. Оба метода покрыты одним файлом | unit | `node --test src/adapters/engine/http/openai-chat-engine.test.ts` | ❌ Wave 0 (план 01-01) |
| CUR-02 | Невалидный JSON: fetch вызван дважды, затем throw `/Review degraded after retry/`. Возврата `ReviewResult` нет. Отдельно: HTTP 401 — один вызов и throw `/status code 401/`, не объект с пустыми findings | unit | `node --test --test-name-pattern "degrad" src/adapters/engine/http/openai-chat-engine.test.ts` | ❌ Wave 0 (план 01-01) |
| CUR-03 | `loadConfig` с `LLM_API_KEY` + `LLM_MODEL` и без `CURSOR_API_KEY` не бросает. Без `LLM_API_KEY` бросает `ConfigError`. По дереву `src/` после 01-02 нет `cursor-agent` и `CURSOR_API_KEY` | unit | `node --test src/config/llm-config.test.ts` | ❌ Wave 0 (план 01-02). Сейчас `loadConfig` как раз требует `CURSOR_API_KEY` — новый тест красный, пока требование не перевернуто |
| CUR-04 | Каталог правил репозитория на месте | unit | `node --test src/config/dev-cursor-dir.test.ts` | ❌ файл теста создать в 01-02. Утверждение `existsSync('.cursor/rules')` истинно до и после выпила. Красным оно станет, только если план удалит каталог. Это сторож, не red-green фичи |

Дополнительная проверка CUR-03, её можно повесить на тот же `llm-config.test.ts` или прогнать глазами в ревью плана: поиск `cursor-agent` и `CURSOR_API_KEY` по `src/` и `package.json` пустой. `spawn('git'` в `src/core/context/` остаётся.

Сквозной пайплайн с фейковым движком уже зелёный (`pipeline.test.ts`: throw → `engine-unavailable`). Его не дублировать, пока адаптер бросает. Если текст ошибки сменить так, что классификатор перестанет узнавать 401, покраснеет `src/core/unavailable-review.test.ts` — его поправить в 01-02 под новые фразы, сохранив четыре вида: auth, model, network, output.

### Sampling Rate

- **Per task commit:** `node --test` на затронутый `*.test.ts`, затем `npm run typecheck`.
- **Per wave merge:** `npm test`.
- **Phase gate:** `npm run typecheck`, `npm run lint`, `npm test` зелёные перед verify.

### Wave 0 Gaps

- [ ] `src/adapters/engine/http/openai-chat-engine.test.ts` — CUR-01, CUR-02. Писать первым в 01-01, пока класса нет (импорт падает).
- [ ] `src/config/llm.test.ts` — разбор `readLlmSettings` (план 01-01): дефолтный URL, пустой ключ, пустая модель.
- [ ] `src/config/llm-config.test.ts` — CUR-03, план 01-02: `loadConfig` больше не смотрит на `CURSOR_API_KEY`.
- [ ] `src/config/dev-cursor-dir.test.ts` — CUR-04, план 01-02.
- [ ] Общие фикстуры не нужны: фейковый `fetch` локален тесту, как `SpawnLike` у CLI.
- [ ] Каркас ставить не нужно: `node:test` уже используется.

Существующие тесты CLI в 01-01 должны остаться зелёными. Удаляются в 01-02 вместе с адаптером: `cli-headless-engine.test.ts`, `key-failover.test.ts`, `cursor-keys.test.ts`, куски `admin-secrets.test.ts`, `runtime-secrets.test.ts`, `poc.test.ts`, `policy.test.ts`.

## Security Domain

### Applicable ASVS Categories

| ASVS Category | Applies | Standard Control |
|---------------|---------|------------------|
| V2 Authentication | yes | Исходящий Bearer `LLM_API_KEY`. Входящий admin по-прежнему `MIRA_ADMIN_TOKEN` или loopback. Новый логин пользователей не появляется |
| V3 Session Management | no | Сессий нет |
| V4 Access Control | yes | Не расширять `PUT /admin/secrets`. Меняется только имя ключа. Kaiten не писать |
| V5 Input Validation | yes | Ответ модели — недоверенный. Только `validateFindings` (ajv). Дифф и правила MR в промпт не исполнять: у запроса нет tools |
| V6 Cryptography | no | Свой криптокод не писать. TLS делает `fetch`. Проверку сертификата не отключать |

### Known Threat Patterns for Node HTTP к LLM

| Pattern | STRIDE | Standard Mitigation |
|---------|--------|---------------------|
| Ключ в логе, в URL, в тексте ошибки | Information disclosure | Заголовок Authorization. `redact` на полях `apiKey` / `authorization`. Обрезать тело ошибки. Тест: секрет не входит в `message` |
| Подмена базового URL из текста MR | Tampering / SSRF | URL только из env на старте, не из diff и не из комментария |
| Prompt injection в diff и в `.cursor/rules` MR | Tampering | Нет tools и нет shell. Модель может испортить текст ревью; схема и деградация ограничивают форму, не смысл. Это тот же класс риска, что у CLI, только без записи файлов и без чужого env |
| Утечка `GITLAB_TOKEN` в провайдер | Information disclosure | Не мержить `process.env` в запрос. CLI это делал — HTTP не должен |
| Чтение `.env` чекаута как «правила» | Information disclosure | В слой C брать только `AGENTS.md` и `.cursor/rules`. Путь после realpath обязан остаться внутри `workspaceDir` |
| Запись в чекаут (`findings.json`, `--force`) | Tampering | Адаптер ничего не пишет в `workspaceDir` |

## Sources

### Primary (HIGH confidence)

- Код репозитория: `src/adapters/engine/cli/cli-headless-engine.ts`, `src/core/ports/index.ts`, `src/core/findings/validateFindings.ts`, `src/core/orchestrator/pipeline.ts`, `src/config/index.ts`, `src/config/runtime-secrets.ts`, `schema/findings.schema.json`, `prompts/review.v1.md`, `prompts/assistant.v1.md`
- [OpenRouter Chat Completions](https://openrouter.ai/docs/api/reference/overview) — `POST /api/v1/chat/completions`, Bearer, форма `messages`, необязательные заголовки витрины
- [OpenRouter Structured Outputs](https://openrouter.ai/docs/guides/features/structured-outputs) — `response_format.type = json_schema` на chat completions; не все модели; strict не гарантирован на каждом endpoint
- [OpenAI Create chat completion](https://platform.openai.com/docs/api-reference/chat/create) — `json_object` против `json_schema`; при `strict: true` только подмножество JSON Schema; для `json_object` в сообщениях нужна просьба вернуть JSON

### Secondary (MEDIUM confidence)

- ADR репозитория 004, 013, 019, 020, 022 и выжимка `docs/_ai/architecture.md` — слой C читается из чекаута; деградация и ротация описаны как текущее поведение
- `.planning/codebase/CONCERNS.md` — CLI наследует весь `process.env`

### Tertiary (LOW confidence)

- A1 и A3 в Assumptions Log. Живой вызов OpenRouter в этой сессии не делался

## Metadata

**Confidence breakdown:**

- Standard stack: HIGH — новых библиотек нет, `fetch` и ajv уже в репозитории, формат POST сверен с докой OpenRouter и OpenAI
- Architecture: HIGH — порты, pipeline и схема прочитаны в коде. Дыра с diff подтверждена: в `ReviewContext` поле есть, в шаблоне плейсхолдера нет
- Pitfalls: MEDIUM — strict schema и несовместимость `response_format` опираются на доку, не на прогон конкретной модели. Модель фазой не задана

**Research date:** 2026-12-09
**Valid until:** 2027-01-08 (стабильный HTTP-контракт; если OpenRouter переименует chat completions — перепроверить URL)
