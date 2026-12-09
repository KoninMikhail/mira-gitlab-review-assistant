---
phase: 2
slug: docker
status: draft
nyquist_compliant: false
wave_0_complete: false
created: 2026-12-09
---

# Phase 2 — Validation Strategy

> Per-phase validation contract for feedback sampling during execution.

---

## Test Infrastructure

| Property | Value |
|----------|-------|
| **Framework** | node:test (Node 24) |
| **Config file** | none — `npm test` смотрит только `src/**/*.test.ts` |
| **Quick run command** | `node --test src/deploy/dockerfile-contract.test.ts src/deploy/compose-contract.test.ts` |
| **Full suite command** | `npm test` |
| **Estimated runtime** | ~15 seconds |

---

## Sampling Rate

- **After every task commit:** Run `node --test src/deploy/*.test.ts`
- **After every plan wave:** Run `npm test`
- **Before `/gsd-verify-work`:** `npm test` green, plus compose config checks below
- **Max feedback latency:** 30 seconds

---

## Per-Task Verification Map

| Task ID | Plan | Wave | Requirement | Threat Ref | Secure Behavior | Test Type | Automated Command | File Exists | Status |
|---------|------|------|-------------|------------|-----------------|-----------|-------------------|-------------|--------|
| 02-01 | 01 | 1 | DOCK-01 | T-02-IMAGE | В образе нет установщика Cursor, proxychains и обёртки прокси. Git остаётся | unit | `node --test src/deploy/dockerfile-contract.test.ts` | ❌ W0 | ⬜ pending |
| 02-02 | 02 | 2 | DOCK-02 | T-02-SECRETS | Compose: GitLab, Kaiten, ключ модели, тома, healthcheck. Секреты без непустого дефолта. Нет `CURSOR_API_KEY` | unit | `node --test src/deploy/compose-contract.test.ts` | ❌ W0 | ⬜ pending |
| 02-02 | 02 | 2 | DOCK-03 | T-02-PROXY | Prod compose не печатает сервис `xray`. Postgres и Redis остаются | unit | `node --test src/deploy/compose-contract.test.ts` | ❌ W0 | ⬜ pending |

*Status: ⬜ pending · ✅ green · ❌ red · ⚠️ flaky*

---

## Wave 0 Requirements

- [ ] `src/deploy/dockerfile-contract.test.ts` — DOCK-01
- [ ] `src/deploy/compose-contract.test.ts` — DOCK-02, DOCK-03
- [ ] Каркас ставить не нужно

*Демон Docker для этих тестов не нужен. Живой `docker compose up` в гейт не входит.*

---

## Manual-Only Verifications

| Behavior | Requirement | Why Manual | Test Instructions |
|----------|-------------|------------|-------------------|
| Сборка образа и отсутствие бинарей внутри | DOCK-01 | На машине планирования демон Docker выключен | Если демон есть: `docker build -f deploy/Dockerfile -t mira-review-bot:test .` и проверка, что в контейнере есть git и node и нет proxychains4 и cursor-agent |

---

## Validation Sign-Off

- [ ] All tasks have `<automated>` verify or Wave 0 dependencies
- [ ] Sampling continuity: no 3 consecutive tasks without automated verify
- [ ] Wave 0 covers all MISSING references
- [ ] No watch-mode flags
- [ ] Feedback latency < 30s
- [ ] `nyquist_compliant: true` set in frontmatter

**Approval:** pending
