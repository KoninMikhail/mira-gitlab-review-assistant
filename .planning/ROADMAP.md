# Roadmap: Mira Review Bot

## Overview

Код фаз 0–2 уже в репозитории: polling, webhook, ChatOps, CLI-движок, dry-run и GitLab-публикатор. Эта веха их не описывает. Она закрывает 11 требований v1 тремя срезами, чтобы на пилоте ревью не терялось, сбой не выглядел полным результатом, а секреты не попадали в агент и на диск. Дальше по каждой фазе: сначала спецификация, потом план, потом код через красный тест, зелёный тест и рефакторинг. v2 и то, что вне скоупа, в карту не входят.

## Phases

**Phase Numbering:**
- Integer phases (1, 2, 3): Planned milestone work
- Decimal phases (2.1, 2.2): Urgent insertions (marked with INSERTED)

Decimal phases appear between their surrounding integers in numeric order.

- [ ] **Phase 1: Надёжность** - Упавшее ревью снова попадает в очередь и не выполняется дважды
- [ ] **Phase 2: Честный результат** - Пропуск карточки, `--full`, строка diff и уборка checkout честны и видны
- [ ] **Phase 3: Секреты** - Агент и диск не видят лишние секреты, пустой webhook не слушает

## Phase Details

### Phase 1: Надёжность
**Goal:** Упавшее ревью не теряется и не выполняется дважды
**Mode:** mvp
**Depends on:** Nothing (first phase)
**Requirements:** REL-01, REL-02, REL-03, REL-04
**Success Criteria** (what must be TRUE):
  1. После ошибки ревью того же открытого MR и того же SHA задача снова попадает в очередь без перезапуска процесса
  2. Если очередь не приняла webhook или команду `@mira`, ошибка видна в логе, а webhook не отвечает успехом
  3. Пока один воркер ревьюит SHA, второй не начинает ревью того же SHA
  4. Падение процесса на полпути работы с Redis не теряет задачу и не блокирует этот SHA навсегда
**Plans:** 1 plan

Plans:
- [ ] 01-01: Спецификация, план и TDD по повторной постановке, ошибке очереди, одному SHA и сбою Redis

### Phase 2: Честный результат
**Goal:** Ревьюер видит честный результат: пропуск карточки назван, повтор по `--full` проходит, находка стоит на строке diff, checkout после сбоя не остаётся
**Mode:** mvp
**Depends on:** Phase 1
**Requirements:** COR-01, COR-02, COR-03, COR-04
**Success Criteria** (what must be TRUE):
  1. Если карточка Kaiten не найдена, опубликованный результат прямо об этом говорит и не выглядит полным
  2. Команда `@mira review --full` заново ревьюит SHA, который уже записан, и не останавливается как уже виденный
  3. Находка с файлом и строкой публикуется обсуждением на этой строке diff
  4. Каталоги checkout, оставшиеся после сбоя, удаляются по таймеру без ручной чистки
**Plans:** 1 plan

Plans:
- [ ] 02-01: Спецификация, план и TDD по деградации карточки, `--full`, inline и таймеру checkout

### Phase 3: Секреты
**Goal:** Агент и диск не видят лишние секреты, а роль api без секрета webhook не слушает
**Mode:** mvp
**Depends on:** Phase 2
**Requirements:** SEC-01, SEC-02, SEC-03
**Success Criteria** (what must be TRUE):
  1. Процесс `cursor-agent` получает только разрешённый набор переменных окружения, без токенов GitLab и Kaiten
  2. Роль api не начинает слушать webhook, если секрет пустой
  3. URL репозитория, который остаётся на диске, не содержит токен GitLab
**Plans:** 1 plan

Plans:
- [ ] 03-01: Спецификация, план и TDD по окружению агента, пустому секрету webhook и URL без токена

## Progress

**Execution Order:**
Phases execute in numeric order: 1 → 2 → 3

| Phase | Plans Complete | Status | Completed |
|-------|----------------|--------|-----------|
| 1. Надёжность | 0/1 | Not started | - |
| 2. Честный результат | 0/1 | Not started | - |
| 3. Секреты | 0/1 | Not started | - |
