# Requirements: Runtime

**Defined:** 2026-12-09
**Core Value:** Бот ревьюит MR без Cursor и стартует одной командой compose.

## v1 Requirements

Эта дорожка заменяет движок и делает запуск контейнером. Надёжность очереди и честность результата остаются в workstream `v1`.

### Движок

- [ ] **CUR-01**: Ревью и ответ ассистента идут в OpenAI-совместимый HTTP. По умолчанию OpenRouter: адрес, ключ и модель из конфига
- [ ] **CUR-02**: Находки остаются по текущей JSON-схеме. Невалидный ответ деградирует и не выглядит полным результатом
- [ ] **CUR-03**: Процесс не запускает `cursor-agent` и не требует `CURSOR_API_KEY`
- [ ] **CUR-04**: Каталог `.cursor/` для разработки репозитория не удаляется

### Запуск

- [ ] **DOCK-01**: Образ собирается без установщика Cursor, proxychains и обёртки прокси
- [ ] **DOCK-02**: `docker compose up` поднимает сервис с GitLab, Kaiten, ключом модели, томами и healthcheck
- [ ] **DOCK-03**: Прод-compose не поднимает sidecar прокси для Cursor

## Out of Scope

| Feature | Reason |
|---------|--------|
| Надёжность очереди и честный результат | Уже фазы 1–2 workstream `v1` |
| Очистка окружения процесса `cursor-agent` | Процесса больше не будет. SEC-01 вехи v1 этим закрывается |
| LangChain и прочие фреймворки агентов | Обычный HTTP-вызов, без нового рантайма |
| Обязательный Approve и запись в Kaiten | Не эта дорожка |
| Смена модели на конкретный slug | Модель задаётся конфигом, не фазой |

## Traceability

| Requirement | Phase | Status |
|-------------|-------|--------|
| CUR-01 | Phase 1 | Pending |
| CUR-02 | Phase 1 | Pending |
| CUR-03 | Phase 1 | Pending |
| CUR-04 | Phase 1 | Pending |
| DOCK-01 | Phase 2 | Pending |
| DOCK-02 | Phase 2 | Pending |
| DOCK-03 | Phase 2 | Pending |

**Coverage:**
- Requirements: 7 total
- Mapped to phases: 7
- Unmapped: 0

---
*Requirements defined: 2026-12-09*
*Last updated: 2026-12-09 after roadmap*
