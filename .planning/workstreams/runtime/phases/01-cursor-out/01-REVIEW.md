# Phase 1 Plan Review

**Phase:** 01-cursor-out
**Plans checked:** 2
**Status:** VERIFICATION PASSED

Повторная проверка после правки планов. Прежние блокеры закрыты.

1. В красном шаге `01-01` есть отдельные тесты: `layer C rules`, `layer C truncated`, `layer C escape`, `json mode 400`, `no schema retry timeout`, `no schema retry empty choices`, `no schema retry refusal`, `no schema retry 500`. Зелёный шаг не считается сделанным, пока они не проходят.
2. В `01-02` тест `degradation messages` проверяет четыре пула и футеры на отсутствие `cursor` и `xray`, не читая исходник. Регулярка `classifyUnavailableError` остаётся: приёмка ищет в ней `cannot resolve xray` и `proxychains`. Тест сначала обязан упасть на старых фразах.
3. В `01-RESEARCH.md` оба открытых вопроса помечены Resolved, статус секции — RESOLVED.

Планы можно исполнять.
