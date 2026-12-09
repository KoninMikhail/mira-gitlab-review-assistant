---
phase: 1
slug: cursor-out
status: draft
nyquist_compliant: false
wave_0_complete: false
created: 2026-12-09
---

# Phase 1 — Validation Strategy

> Per-phase validation contract for feedback sampling during execution.

---

## Test Infrastructure

| Property | Value |
|----------|-------|
| **Framework** | node:test (Node 24) |
| **Config file** | none — `npm test` = `node --test "src/**/*.test.ts"` |
| **Quick run command** | `node --test src/adapters/engine/http/openai-chat-engine.test.ts src/config/llm.test.ts src/config/llm-config.test.ts` |
| **Full suite command** | `npm test` |
| **Estimated runtime** | ~30 seconds |

---

## Sampling Rate

- **After every task commit:** Run the quick command for the files that task touched, then `npm run typecheck`
- **After every plan wave:** Run `npm test`
- **Before `/gsd-verify-work`:** `npm run typecheck`, `npm run lint`, `npm test` must be green
- **Max feedback latency:** 60 seconds

---

## Per-Task Verification Map

| Task ID | Plan | Wave | Requirement | Threat Ref | Secure Behavior | Test Type | Automated Command | File Exists | Status |
|---------|------|------|-------------|------------|-----------------|-----------|-------------------|-------------|--------|
| 01-01 | 01 | 1 | CUR-01 | T-01-SSRF | POST только на base URL из конфига, Bearer из ключа, не из текста MR | unit | `node --test src/adapters/engine/http/openai-chat-engine.test.ts` | ❌ W0 | ⬜ pending |
| 01-01 | 01 | 1 | CUR-02 | T-01-OUTPUT | Невалидный JSON — два вызова и throw про деградацию. 401 — один вызов и throw, без пустого результата | unit | `node --test --test-name-pattern "degrad" src/adapters/engine/http/openai-chat-engine.test.ts` | ❌ W0 | ⬜ pending |
| 01-02 | 02 | 2 | CUR-03 | T-01-KEY | `loadConfig` принимает `LLM_API_KEY` и не требует `CURSOR_API_KEY`. По `src/` нет `cursor-agent` | unit | `node --test src/config/llm-config.test.ts` | ❌ W0 | ⬜ pending |
| 01-02 | 02 | 2 | CUR-04 | — | Каталог `.cursor/rules` на месте | unit | `node --test src/config/dev-cursor-dir.test.ts` | ❌ W0 | ⬜ pending |

*Status: ⬜ pending · ✅ green · ❌ red · ⚠️ flaky*

---

## Wave 0 Requirements

- [ ] `src/adapters/engine/http/openai-chat-engine.test.ts` — CUR-01, CUR-02
- [ ] `src/config/llm.test.ts` — разбор адреса, ключа и модели
- [ ] `src/config/llm-config.test.ts` — CUR-03
- [ ] `src/config/dev-cursor-dir.test.ts` — CUR-04
- [ ] Каркас ставить не нужно: `node:test` уже есть

---

## Manual-Only Verifications

| Behavior | Requirement | Why Manual | Test Instructions |
|----------|-------------|------------|-------------------|
| Живой ответ OpenRouter | CUR-01 | Для планов достаточно фейкового fetch | Не входит в гейт |

*Боевой ключ для приёмки планов не нужен.*

---

## Validation Sign-Off

- [ ] All tasks have `<automated>` verify or Wave 0 dependencies
- [ ] Sampling continuity: no 3 consecutive tasks without automated verify
- [ ] Wave 0 covers all MISSING references
- [ ] No watch-mode flags
- [ ] Feedback latency < 60s
- [ ] `nyquist_compliant: true` set in frontmatter

**Approval:** pending
