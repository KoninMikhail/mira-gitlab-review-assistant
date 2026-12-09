# Phase 1: Избавление от Cursor — Pattern Map

**Mapped:** 2026-12-09
**Files analyzed:** 28
**Analogs found:** 26 / 28

Два плана не смешивать. 01-01 добавляет HTTP-адаптер и разбор `LLM_*`, Cursor в дереве остаётся, `main.ts` не переключать. 01-02 переключает composition root и удаляет Cursor из процесса, конфига и тестов.

Новых пакетов нет. HTTP — глобальный `fetch`. Схему находок не менять: ответ ревью проходит через существующий `validateFindings`.

## File Classification

| New/Modified File | Role | Data Flow | Closest Analog | Match Quality |
|-------------------|------|-----------|----------------|---------------|
| `src/config/llm.ts` | config | transform | `src/config/index.ts` + `src/adapters/tracker/kaiten/http.ts` | role-match |
| `src/config/llm.test.ts` | test | transform | `src/config/cursor-keys.test.ts` | exact |
| `src/adapters/engine/render-prompt.ts` | utility | transform | `src/adapters/engine/cli/cli-headless-engine.ts` (`renderPrompt`) | exact |
| `src/adapters/engine/cli/cli-headless-engine.ts` | service | request-response | тот же файл: реэкспорт рендера | exact |
| `src/adapters/engine/cli/index.ts` | config | transform | тот же файл | exact |
| `src/adapters/engine/http/openai-chat-engine.ts` | service | request-response | `cli-headless-engine.ts` + `kaiten/http.ts` | exact (порты) / role-match (HTTP) |
| `src/adapters/engine/http/openai-chat-engine.test.ts` | test | request-response | `cli-headless-engine.test.ts` | exact |
| `src/config/index.ts` | config | transform | тот же файл (`loadConfig`) | exact |
| `src/config/llm-config.test.ts` | test | transform | `src/core/policy/policy.test.ts` (`instanceof *Error`) | role-match |
| `src/config/runtime-secrets.ts` | service | CRUD | тот же файл | exact |
| `src/config/runtime-secrets.test.ts` | test | CRUD | тот же файл | exact |
| `src/entrypoints/api/admin-secrets.ts` | controller | request-response | тот же файл (`parseSecretPatch`) | exact |
| `src/entrypoints/api/admin-secrets.test.ts` | test | request-response | тот же файл | exact |
| `src/entrypoints/main.ts` | provider | request-response | `createCursorEngine` в том же файле | exact |
| `src/entrypoints/cli/poc.ts` | provider | request-response | `defaultDeps().createEngine` в том же файле | exact |
| `src/entrypoints/cli/poc.test.ts` | test | request-response | тот же файл | exact |
| `src/core/policy/defaults.ts` | model | transform | тот же файл | exact |
| `src/core/policy/index.ts` | config | transform | тот же файл | exact |
| `src/core/policy/policy.test.ts` | test | transform | тот же файл | exact |
| `src/core/unavailable-review.ts` | utility | transform | тот же файл | exact |
| `src/core/unavailable-review.test.ts` | test | transform | тот же файл | exact |
| `docs/04-architecture/adr/023-openai-chat-engine.md` | config | transform | `docs/04-architecture/adr/022-cursor-grok-4-6-high-fast-slug.md` | exact |
| `docs/04-architecture/adr/README.md` | config | transform | строка 022 | exact |
| `docs/03-reference/environment.md` | config | transform | таблица обязательных env | exact |
| `docs/_ai/architecture.md`, `tech-stack.md`, `integrations.md`, `codebase-map.md` | config | transform | те же файлы, короткая выжимка | exact |
| `deploy/config.example.yml` | config | file-I/O | ключ `model` в том же файле | exact |
| `package.json` / lockfile | config | transform | снятие `@cursor/sdk` | role-match |
| `src/config/dev-cursor-dir.test.ts` | test | file-I/O | каркас `node:test` как в `cursor-keys.test.ts` | role-match |

Удалить в 01-02 (не переписывать): `src/adapters/engine/cli/`, `src/adapters/engine/sdk/`, `src/adapters/engine/cloud/`, `src/config/cursor-keys.ts`, `src/config/cursor-keys.test.ts`, `cli-headless-engine.test.ts`, `key-failover.test.ts`.

Не трогать: `.cursor/`, `deploy/Dockerfile`, `deploy/docker-compose*.yml`, `deploy/cursor-agent-via-proxy.sh`, `scripts/app/up.sh`, `scripts/app/gen-secrets.sh`, `src/core/orchestrator/pipeline.ts`, `prompts/*.md`, `schema/findings.schema.json`, `src/core/context/checkout.ts` (`spawn('git'`).

## Pattern Assignments

### `src/adapters/engine/http/openai-chat-engine.ts` (service, request-response)

**Analog:** `src/adapters/engine/cli/cli-headless-engine.ts` — оба порта, один retry только на битый JSON, throw вместо пустого `ok`.

**Imports pattern** (строки 15–26). Относительные ESM-импорты с `.ts`. Ядро не импортирует адаптер.

```typescript
import type { ReviewContext, ReviewResult } from '../../../core/domain/index.ts';
import type {
  AssistantEngine,
  AssistantRequest,
  AssistantThreadMessage,
  ReviewEngine,
} from '../../../core/ports/index.ts';
import { validateFindings } from '../../../core/findings/index.ts';
```

Новый класс импортирует `renderPrompt` / `renderAssistantPrompt` из `../render-prompt.ts`, не из CLI. `DEFAULT_CURSOR_MODEL` не импортировать: модель приходит из опций (`policy.model.trim() || llm.model`).

**Порты** (`src/core/ports/index.ts`, строки 181–208). Контракт не менять.

```typescript
export interface ReviewEngine {
  review(context: ReviewContext): Promise<ReviewResult>;
}

export interface AssistantEngine {
  reply(request: AssistantRequest): Promise<string>;
}
```

**Класс и опции** (строки 40–108). Приватные поля `#`, дефолт таймаута `600_000`, инъекция транспорта.

```typescript
export class CliHeadlessEngine implements ReviewEngine, AssistantEngine {
  readonly #workspaceDir: string;
  readonly #model: string;
  readonly #spawn: SpawnLike;
  readonly #timeoutMs: number;

  constructor(options: CliHeadlessEngineOptions) {
    this.#workspaceDir = options.workspaceDir;
    this.#model = options.model ?? DEFAULT_MODEL;
    this.#spawn = options.spawn ?? nodeSpawn;
    this.#timeoutMs = options.timeoutMs ?? DEFAULT_TIMEOUT_MS;
  }
}
```

У HTTP-класса вместо `spawn` — `fetch?: FetchLike`, вместо `env: { CURSOR_API_KEY }` — `baseUrl`, `apiKey`, `model`. Прод: `fetch` не передан → глобальный `fetch`. В запрос не копировать `process.env`.

**Core: review, один retry схемы** (строки 110–156). Цикл из двух попыток только вокруг разбора и `validateFindings`. Ненулевой код / логический отказ — сразу throw, без второй попытки.

```typescript
async review(context: ReviewContext): Promise<ReviewResult> {
  const template = await readFile(this.#promptPath, 'utf8');
  const prompt = renderPrompt(template, context, this.#ignoredGlobs, this.#profileGuidance);
  let lastError: Error | undefined;
  for (let attempt = 0; attempt < 2; attempt++) {
    const result = await this.#runAgent(args, prompt);
    if (result.code !== 0) {
      throw new Error(
        `cursor-agent exited with code ${String(result.code)}:\n${detail || '(no output)'}`,
      );
    }
    try {
      const parsed = await this.#extractFindings(result.stdout);
      return validateFindings(parsed);
    } catch (cause) {
      lastError = cause instanceof Error ? cause : new Error(String(cause));
    }
  }
  throw new Error(
    `Review degraded after retry: cursor-agent output could not be validated.\n${lastError?.message ?? 'unknown error'}`,
    { cause: lastError },
  );
}
```

Для HTTP в цикл входят только ответы 2xx, у которых `content` не разобрался или не прошёл схему. Текст throw оставить с фразой `Review degraded after retry` — классификатор относит её к `output`. HTTP не-2xx, таймаут, пустые `choices`, непустой `refusal` — вне цикла.

**Core: reply без retry** (строки 158–183). Один вызов, пустой текст — throw.

```typescript
async reply(request: AssistantRequest): Promise<string> {
  const template = await readFile(this.#assistantPromptPath, 'utf8');
  const prompt = renderAssistantPrompt(
    template,
    request,
    this.#ignoredGlobs,
    this.#profileGuidance,
  );
  const result = await this.#runAgent(args, prompt);
  if (result.code !== 0) {
    throw new Error(
      `cursor-agent exited with code ${String(result.code)}:\n${detail || '(no output)'}`,
    );
  }
  return parseAssistantTextFromStdout(result.stdout);
}
```

У `reply` не ставить `response_format`. У `review` — только `{ type: 'json_object' }`. Если провайдер ответил 400 и в теле есть `response_format`, один повтор без этого поля, затем обычный разбор. Это не retry схемы.

**Таймаут** (строки 185–204). CLI делает `AbortController` + `setTimeout`. В Node 24 для HTTP достаточно `AbortSignal.timeout(this.#timeoutMs)` и передать `signal` в `fetch`. Текст ошибки должен содержать `timed out`, чтобы `classifyUnavailableError` выбрал `network`.

```typescript
timer = setTimeout(() => {
  controller.abort();
  reject(new Error(`cursor-agent timed out after ${String(this.#timeoutMs)}ms`));
}, this.#timeoutMs);
```

Тексты отказов HTTP (классификатор уже их узнаёт, ядро в 01-01 не трогать):

```typescript
throw new Error(`LLM rejected api key: status code ${status}`);
throw new Error(`LLM request timed out after ${timeoutMs}ms`);
throw new Error(`LLM rejected model: status code ${status}`);
```

Тело ошибки обрезать, как `truncate(..., 4000)` в CLI (`STDERR_MAX`, строки 71 и 556–558). Ключ только в заголовке `Authorization`, не в URL и не в `Error.message`.

**Разбор content, строка или части** (строки 487–506). Ближайший кусок для `message.content`.

```typescript
const content = (message as Record<string, unknown>)['content'];
if (typeof content === 'string') {
  return content;
}
if (Array.isArray(content)) {
  const parts = content
    .map((part) =>
      typeof part === 'object' && part !== null
        ? (part as Record<string, unknown>)['text']
        : undefined,
    )
    .filter((part): part is string => typeof part === 'string');
  if (parts.length > 0) {
    return parts.join('');
  }
}
```

Фенс снять перед `JSON.parse`: `stripWrappingFence` (строки 511–515) и `extractFencedJson` (строки 517–528). На диск `findings.json` не писать.

**Валидация** — `src/core/findings/validateFindings.ts`, строки 89–95. Второй валидатор не заводить. Схему с `strict: true` провайдеру не слать.

```typescript
export function validateFindings(input: unknown): ReviewResult {
  const validate = getValidator();
  if (!validate(input)) {
    throw new Error(`Invalid review findings:\n${formatErrors(validate.errors)}`);
  }
  return toReviewResult(input as RawReviewResult);
}
```

**Деградация остаётся в пайплайне** (`src/core/orchestrator/pipeline.ts`, строки 198–219). Адаптер бросает, объект `unavailableReviewResult` сам не собирает.

```typescript
try {
  results.push(await engine.review(unit.context));
} catch (err: unknown) {
  lastUnitError = messageOf(err);
}
if (results.length === 0 && failedUnitIds.length > 0) {
  const kind = classifyUnavailableError(lastUnitError ?? '');
  result = unavailableReviewResult(summary);
}
```

**HTTP-транспорт (вторичный аналог):** `src/adapters/tracker/kaiten/http.ts`. Сигнатуру расширить `body` и `signal` — у Kaiten их нет. Срез хвостовых `/` скопировать.

```typescript
export interface HttpResponse {
  ok: boolean;
  status: number;
  statusText: string;
  json(): Promise<unknown>;
  text(): Promise<string>;
}

export type FetchLike = (
  input: string,
  init?: { method?: string; headers?: Record<string, string> },
) => Promise<HttpResponse>;

constructor(options: KaitenHttpOptions) {
  this.baseUrl = options.baseUrl.replace(/\/+$/, '');
  this.fetchImpl = options.fetch ?? defaultFetch;
}
```

Bearer как у Kaiten (строки 71–77): `Authorization: \`Bearer ${this.token}\``. Путь добавляет адаптер: `` `${baseUrl}/chat/completions` ``. Заголовки `HTTP-Referer` и `X-OpenRouter-Title` не слать.

**Не копировать** ретраи 429 из `src/adapters/vcs/gitlab/client.ts` (`#request`, строки 161–184). POST-тело оттуда можно смотреть только как форму `JSON.stringify` (строки 169–172). Пул ключей из `key-failover.ts` не переносить.

**Слой C.** Отдельного читателя `AGENTS.md` / `.cursor/rules` в репозитории нет. Читать из `workspaceDir` чекаута MR, лимит 48 КиБ, `realpath` обязан остаться внутри каталога, `.env` не брать. Хвост дописать к уже отрендеренному промпту: `# Unified diff` + `context.diff`, затем правила. Файлы `prompts/*.md` не менять.

---

### `src/adapters/engine/http/openai-chat-engine.test.ts` (test, request-response)

**Analog:** `src/adapters/engine/cli/cli-headless-engine.test.ts`

**Каркас** (строки 1–28). `node:test` + `node:assert/strict`, файл рядом с кодом, фейк транспорта вместо сети.

```typescript
import assert from 'node:assert/strict';
import test from 'node:test';

import type { ReviewContext } from '../../../core/domain/index.ts';
import type { AssistantRequest } from '../../../core/ports/index.ts';
```

Фикстуры `makeContext` / `VALID_FINDINGS` — строки 43–78 того же файла (`diff: '@@ -1 +1 @@\n-old\n+new\n'`). Тест CUR-01: фейковый `fetch` видит эту строку в `body`, URL `{base}/chat/completions`, заголовок Bearer, `model`. База по умолчанию `https://openrouter.ai/api/v1`.

CUR-02: невалидный JSON — `fetch` дважды, затем throw `/Review degraded after retry/`, не `ReviewResult`. HTTP 401 — один вызов и throw `/status code 401/`. Секрет вроде `sk-test-secret` не входит в `Error.message`.

Команда: `node --test src/adapters/engine/http/openai-chat-engine.test.ts`.

---

### `src/adapters/engine/render-prompt.ts` (utility, transform)

**Analog:** функции в `cli-headless-engine.ts`, строки 258–398. Перенести как есть, без второго шаблонизатора.

```typescript
export function renderPrompt(
  template: string,
  context: ReviewContext,
  ignoredGlobs: string[],
  profileGuidance = '',
): string {
  const substitutions: Record<string, string> = {
    ...buildBaseSubstitutions(context, ignoredGlobs, profileGuidance),
    'ci.status': renderCiStatus(context),
    'ci.failures': renderCiFailures(context),
  };
  return applySubstitutions(template, substitutions);
}

function applySubstitutions(template: string, substitutions: Record<string, string>): string {
  return template.replace(/\{\{\s*([\w.]+)\s*\}\}/g, (_match, key: string) => {
    const value = substitutions[key];
    return value ?? '';
  });
}
```

Рядом уезжают `renderAssistantPrompt` (287–303), `buildBaseSubstitutions`, `renderChangedFiles`, `renderCiStatus`, `renderCiFailures`, `renderAcceptanceCriteria`, `renderAssistantThread`. Плейсхолдера `{{diff}}` в шаблоне нет — дифф дописывает HTTP-адаптер, не рендер.

В 01-01 CLI реэкспортит те же имена, чтобы `cli-headless-engine.test.ts` остался зелёным. Сейчас баррель (`src/adapters/engine/cli/index.ts`, строки 2–9):

```typescript
export {
  detectCursorCliLogicalFailure,
  extractEnvelopeText,
  parseAssistantTextFromStdout,
  parseFindingsFromStdout,
  renderAssistantPrompt,
  renderPrompt,
} from './cli-headless-engine.ts';
```

`renderPrompt` / `renderAssistantPrompt` после переноса реэкспортить из `../render-prompt.ts`. Парсеры stdout CLI оставить в CLI до удаления в 01-02.

---

### `src/config/llm.ts` (config, transform)

**Analog:** `required` и `ConfigError` в `src/config/index.ts` (строки 23–40) плюс срез `/` из Kaiten.

```typescript
class ConfigError extends Error {}

function required(name: string, value: string | undefined): string {
  if (value === undefined || value.trim() === '') {
    throw new ConfigError(`Missing required environment variable: ${name}`);
  }
  return value;
}

export function loadConfig(env: NodeJS.ProcessEnv = process.env): MiraConfig {
  const cursorRaw = required('CURSOR_API_KEY', env['CURSOR_API_KEY']);
  // ...
}
```

`readLlmSettings(env)` в 01-01 **не** меняет `loadConfig`. Смысл полей:

| Переменная | Обязательность | Смысл |
|------------|----------------|-------|
| `LLM_BASE_URL` | нет | Пусто → `https://openrouter.ai/api/v1`, хвостовые `/` срезать |
| `LLM_API_KEY` | да | Одна строка. Запятая не означает пул |
| `LLM_MODEL` | да | Нет дефолтного slug |

Пул из `src/config/cursor-keys.ts` (`parseCursorApiKeys`, разделители `,;` и перевод строки) не копировать.

**Тест** `src/config/llm.test.ts` — каркас `src/config/cursor-keys.test.ts`:

```typescript
import assert from 'node:assert/strict';
import test from 'node:test';

void test('parseCursorApiKeys splits comma, semicolon, and newlines', () => {
  assert.deepEqual(parseCursorApiKeys('key_a, key_b;key_c\nkey_d'), [
    'key_a',
    'key_b',
    'key_c',
    'key_d',
  ]);
});
```

Кейсы: дефолтный URL, пустой ключ, пустая модель, срез хвостовых `/`.

---

### `src/config/index.ts` и `src/config/llm-config.test.ts` (план 01-02)

`loadConfig` требует `LLM_API_KEY` и `LLM_MODEL` через тот же `required`. `CURSOR_API_KEY` не читается. Поле `cursor` в `MiraConfig` заменить на блок LLM (`baseUrl`, `apiKey`, `model`), иначе `SecretRuntime` и `main.ts` останутся на старом имени.

Отдельного теста `loadConfig` сейчас нет. Образец проверки ошибки — `src/core/policy/policy.test.ts` (`assert.ok(err instanceof PolicyConfigError)`). `ConfigError` уже экспортируется из `src/config/index.ts` (строка 58).

Кейсы CUR-03: с `LLM_API_KEY` + `LLM_MODEL` и прежними GitLab/Kaiten, без `CURSOR_API_KEY`, не бросает. Без ключа или модели — `ConfigError`.

---

### `src/config/runtime-secrets.ts` и `src/entrypoints/api/admin-secrets.ts` (план 01-02)

**Ротация** (`runtime-secrets.ts`, строки 12–20 и 90–97). Имя ключа сменить на `LLM_API_KEY`. Массив не принимать. Хук на смену ключа модели не обязателен: движок читает ключ на вызов из конфига, как CLI читал `env`.

```typescript
export interface RotatableConfig {
  cursor: { apiKey: string };
  gitlab: { token: string };
  kaiten: { token: string };
}

export const ROTATABLE_KEYS = ['CURSOR_API_KEY', 'GITLAB_TOKEN', 'KAITEN_TOKEN'] as const;

const cursor = patch.CURSOR_API_KEY?.trim();
if (cursor !== undefined && cursor !== '') {
  this.#config.cursor.apiKey = cursor;
  this.#env['CURSOR_API_KEY'] = cursor;
  updated.push('CURSOR_API_KEY');
}
```

**Разбор PUT** (`admin-secrets.ts`, строки 46–75 и 112–131). Ветка массива только у `CURSOR_API_KEY`. Для `LLM_API_KEY` оставить общий путь «непустая строка» (строки 66–69). Массив — отказ.

```typescript
if (key === 'CURSOR_API_KEY') {
  const parsed = parseCursorKeyValue(value);
  if (!parsed.ok) {
    return parsed;
  }
  patch.CURSOR_API_KEY = parsed.raw;
  continue;
}
if (typeof value !== 'string' || value.trim() === '') {
  return { ok: false, error: `${key} must be a non-empty string` };
}
```

Импорт `parseCursorApiKeys` / `serializeCursorApiKeys` (строка 7) убрать вместе с `cursor-keys.ts`.

Тесты: `admin-secrets.test.ts` (массив ключей сейчас успешен, строки около 79–83 — станет отказом), `runtime-secrets.test.ts` (`sampleConfig().cursor`, запись `CURSOR_API_KEY` в `.env`). Авторизация loopback / `MIRA_ADMIN_TOKEN` не менять (`authorizeAdmin`, строки 37–44).

Редэкшн уже гасит поля `apiKey` и `authorization` (`src/observability/redact.ts`, строки 9–17). Новый логгер не нужен. В поля лога не класть заголовок целиком.

```typescript
function isSecretFieldName(name: string): boolean {
  const normalized = name.toLowerCase().replace(/_/g, '');
  return (
    normalized === 'token' ||
    normalized === 'apikey' ||
    normalized === 'authorization' ||
    normalized.endsWith('token') ||
    normalized.endsWith('apikey')
  );
}
```

---

### `src/entrypoints/main.ts` и `src/entrypoints/cli/poc.ts` (план 01-02)

Связка только здесь. Сейчас `main.ts` собирает пул ключей (строки 391–428):

```typescript
function createCursorEngine(
  workspaceDir: string,
  policy: ProjectPolicy,
  config: { cursor: { apiKey: string } },
  profiles: ProfileSet,
  sticky: CursorKeySticky,
  logger: Logger,
): KeyFailoverEngine {
  return new KeyFailoverEngine({
    keys: () => parseCursorApiKeys(config.cursor.apiKey),
    create: (apiKey) =>
      new CliHeadlessEngine(
        engineOptions(workspaceDir, apiKey, policy, profiles.guidanceFor(policy.profile)),
      ),
    logger,
    sticky,
  });
}

function engineOptions(...): CliHeadlessEngineOptions {
  const options: CliHeadlessEngineOptions = {
    workspaceDir,
    model: policy.model,
    env: { CURSOR_API_KEY: apiKey },
  };
  const bin = process.env['CURSOR_AGENT_BIN'];
  if (bin !== undefined && bin.trim() !== '') {
    options.cursorAgentBin = bin;
  }
  return options;
}
```

Замена: один `OpenAiChatEngine`. `model: policy.model.trim() || llm.model`. Флаги `--cursor-bin` и `CURSOR_AGENT_BIN` убрать. `KeyFailoverEngine`, `parseCursorApiKeys`, `CursorKeySticky` из импортов `main.ts` (строки 22 и 62–63) уходят.

`poc.ts`, `defaultDeps` (строки 368–388) и `toEngineFactoryOptions` (391–402) устроены так же: `KeyFailoverEngine` вокруг `CliHeadlessEngine` и `env: { CURSOR_API_KEY }`. Usage (строки 360–362) всё ещё обещает `--cursor-bin` и дефолт `cursor-grok-4.6-high-fast` — поправить вместе с `poc.test.ts`.

---

### `src/core/policy/defaults.ts` (план 01-02)

```typescript
export const DEFAULT_CURSOR_MODEL = 'cursor-grok-4.6-high-fast';

export const defaultProjectPolicy: ProjectPolicy = {
  model: DEFAULT_CURSOR_MODEL,
};
```

Пустая строка в `model`: «взять `LLM_MODEL`». Константу со slug не оставлять дефолтом политики и не подставлять slug другого вендора. Реэкспорт в `src/core/policy/index.ts` (строка 4) поправить, если константа исчезнет. `policy.test.ts` ждёт `cursor-grok-4.6-high-fast` (около строк 14, 40, 80) — ожидание сменить на пустую строку. В `deploy/config.example.yml` строка 16 `model: "cursor-grok-4.6-high-fast"` — ключ опустить, чтобы сработал env.

---

### `src/core/unavailable-review.ts` (план 01-02)

Регулярки `classifyUnavailableError` (строки 87–109) не менять: они уже ловят `status code 401`, `timed out`, `rejected model`.

```typescript
export function classifyUnavailableError(message: string): UnavailableKind {
  if (
    /cannot use this model|rejected model|unknown model|model .* not (available|found)/i.test(
      message,
    )
  ) {
    return 'model';
  }
  if (
    /timed out|econn|enotfound|econnreset|econnrefused|cannot resolve xray|socks|proxychains|network/i.test(
      message,
    )
  ) {
    return 'network';
  }
  if (
    /unauthorized|authentication|invalid api key|invalid user api key|api key is invalid|permission_denied|not available in your region|status code 401|status code 403/i.test(
      message,
    )
  ) {
    return 'auth';
  }
  return 'output';
}
```

Переписать русские фразы, где сказано «Cursor», «CURSOR» или «xray»: `UNAVAILABLE_MODEL_MESSAGES` (65–68), `UNAVAILABLE_NETWORK_MESSAGES` (70–73), футер `network` (строка 83), строка 49 в `UNAVAILABLE_REVIEW_MESSAGES` («кто выдаёт CURSOR»). Смысл четырёх видов сохранить: ключ модели, сеть, auth, пустой вывод. `unavailable-review.test.ts` (строки 14–19) сейчас кормит классификатор фразами `cursor-agent` — оставить общие куски (`rejected model`, `timed out`, `invalid api key`) или добавить новые фразы адаптера, не ломая четыре вида.

---

### ADR 023 и точечная дока (план 01-02)

**Analog:** `docs/04-architecture/adr/022-cursor-grok-4-6-high-fast-slug.md` и rule `.cursor/rules/adr.mdc`.

Шапка и объём до ~40 строк. Статус в настоящем времени. Обязательные блоки: Status, Date, Scope, Context, Decision, Alternatives (таблица), Consequences, References.

```markdown
# 022. Фиксированная модель `cursor-grok-4.6-high-fast`

- Статус: Принято (Accepted)
- Дата: 2026-09
- Контекст-ссылки: [021-fixed-model-cursor-grok-4-6-fast.md](./021-fixed-model-cursor-grok-4-6-fast.md)

> Заменяет [021-fixed-model-cursor-grok-4-6-fast.md](./021-fixed-model-cursor-grok-4-6-fast.md).
```

Новый файл: `docs/04-architecture/adr/023-openai-chat-engine.md` (номер max+1 = 023). В шапках 004, 020 и 022 — `> **Superseded by** [023-openai-chat-engine.md](./023-openai-chat-engine.md)`. Текст 002 не переписывать. Строка в `docs/04-architecture/adr/README.md` (сейчас 022 на строке 32); у 004, 020, 022 статус «Заменено», как у 021.

Справочник env — `docs/03-reference/environment.md`, таблица обязательных (строки 11–17): `CURSOR_API_KEY` заменить на `LLM_API_KEY` и `LLM_MODEL`, `LLM_BASE_URL` в опциональные, строку `CURSOR_AGENT_BIN` убрать.

`docs/_ai/` — короткая выжимка, не копия гайда: `architecture.md` (слой C и пул ключей), `tech-stack.md`, `integrations.md`, `codebase-map.md` (дерево `engine/cli/` → `engine/http/`). Длинные how-to в `docs/00`–`docs/05` и `docs/05-operations/deployment.md` этой фазой не переписывать: образ и compose — фаза 2. Исключение — `environment.md` и `deploy/config.example.yml`, их research называет явно.

Сторож CUR-04: `src/config/dev-cursor-dir.test.ts`, `existsSync('.cursor/rules')`. Каркас как у `cursor-keys.test.ts`. Каталог разработки не удалять.

## Shared Patterns

### Гексагон

**Source:** `docs/_ai/architecture.md`, `src/entrypoints/main.ts`
**Apply to:** новый движок, конфиг, связка

`core` не импортирует `adapters`. Движок — `src/adapters/engine/http/`. Общий рендер — `src/adapters/engine/render-prompt.ts`, не в `core`. Связка — только `main.ts` и `poc.ts`.

### Ошибки конфига

**Source:** `src/config/index.ts`, строки 23–30
**Apply to:** `readLlmSettings`, `loadConfig` в 01-02

Пустая обязательная переменная → `ConfigError` с текстом `Missing required environment variable: ${name}`. Ранний fail на старте, не в середине ревью.

### Тесты без сети

**Source:** `cli-headless-engine.test.ts`, строки 1–7; `kaiten/http.ts`, строки 3–5
**Apply to:** `openai-chat-engine.test.ts`, `llm.test.ts`, `llm-config.test.ts`

`node:test`, коллокация `src/**/*.test.ts`. Транспорт внедряется. `npm test` = `node --test "src/**/*.test.ts"`. Перед коммитом плана: `npm run typecheck`, `npm run lint`, `npm test`.

### Секреты в логах

**Source:** `src/observability/redact.ts`, строки 9–17
**Apply to:** ошибки HTTP-движка и ротация `LLM_API_KEY`

Ключ не в URL, не в `Error.message`, не в `process.env` внутри тела запроса. Поля `*apiKey*` и `authorization` уже маскируются.

## No Analog Found

| File | Role | Data Flow | Reason |
|------|------|-----------|--------|
| Чтение слоя C в HTTP-адаптере (`AGENTS.md`, `.cursor/rules` чекаута) | utility | file-I/O | CLI отдавал это `cursor-agent` через cwd. Готового обхода с лимитом 48 КиБ и проверкой `realpath` нет |
| Разбор `choices[0].message` chat completions | utility | transform | `extractEnvelopeText` близок по форме content, но конверт другой (stdout CLI, не OpenAI). Писать разбор по RESEARCH Pattern 2–5, не по stdout-парсеру CLI |

## Metadata

**Analog search scope:** `src/adapters/engine/`, `src/adapters/tracker/kaiten/`, `src/adapters/vcs/gitlab/client.ts`, `src/config/`, `src/entrypoints/`, `src/core/ports/`, `src/core/findings/`, `src/core/unavailable-review.ts`, `src/core/orchestrator/pipeline.ts`, `src/core/policy/`, `src/observability/redact.ts`, `docs/04-architecture/adr/`, `docs/03-reference/environment.md`, `docs/_ai/`, `deploy/config.example.yml`
**Files scanned:** адаптеры движка (6 ts), конфиг (8 ts), порты, пайплайн, Kaiten HTTP, GitLab client, ADR 004/022, env reference
**Pattern extraction date:** 2026-12-09
