# Roadmap: Runtime

## Overview

Отдельная дорожка от v1. Сервис перестаёт звать Cursor и запускается одним `docker compose up`. Сначала замена движка и выпил Cursor из кода, потом образ и compose без установщика Cursor и прокси. Надёжность и честный результат вехи v1 не входят сюда.

## Phases

- [ ] **Phase 1: Избавление от Cursor** - Ревью и чат идут в обычный API модели, процесс Cursor больше не нужен
- [ ] **Phase 2: Переезд в Docker** - Образ и compose поднимают бота без Cursor и без прокси

## Phase Details

### Phase 1: Избавление от Cursor
**Goal:** Ревью и ответ в треде идут в OpenAI-совместимый API, а рантайм больше не знает про Cursor
**Mode:** mvp
**Depends on:** Nothing (first phase)
**Requirements:** CUR-01, CUR-02, CUR-03, CUR-04
**Success Criteria** (what must be TRUE):
  1. Ревью и ответ ассистента уходят в OpenAI-совместимый HTTP. По умолчанию OpenRouter: адрес, ключ и модель из конфига
  2. Находки остаются по текущей JSON-схеме. Невалидный ответ деградирует и не выглядит полным результатом
  3. Процесс не запускает `cursor-agent` и не требует `CURSOR_API_KEY`. Ключ модели, политика и ротация секретов говорят про новый ключ
  4. Каталог `.cursor/` для разработки репозитория остаётся
**Plans:** 2 plans

Plans:
- [ ] 01-01: HTTP-адаптер ревью и чата, ключ и модель из конфига
- [ ] 01-02: Убрать Cursor из процесса, конфига и секретов

### Phase 2: Переезд в Docker
**Goal:** `docker compose up` собирает и поднимает бота без установки Cursor и без прокси
**Mode:** mvp
**Depends on:** Phase 1
**Requirements:** DOCK-01, DOCK-02, DOCK-03
**Success Criteria** (what must be TRUE):
  1. Образ собирается на Node 24 и git, без установщика Cursor, proxychains и обёртки прокси
  2. Compose поднимает один сервис с GitLab, Kaiten, ключом модели, политикой, томами базы и воркспейсов и проверкой живости
  3. Прод-compose больше не поднимает sidecar прокси для Cursor
**Plans:** 2 plans

Plans:
- [ ] 02-01: Образ без установщика Cursor и прокси
- [ ] 02-02: Compose поднимает бота с ключом модели

## Progress

**Execution Order:**
Phases execute in numeric order: 1 → 2

| Phase | Plans Complete | Status | Completed |
|-------|----------------|--------|-----------|
| 1. Избавление от Cursor | 0/2 | Planned | - |
| 2. Переезд в Docker | 0/2 | Planned | - |
