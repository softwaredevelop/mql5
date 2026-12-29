---
name: mql5-docs-and-qa
description: Technical Markdown documentation standards (7 mandatory English sections, Markdown pipe escaping, risk disclaimers) and the full pre-delivery sensitivity and code-integrity audit checklist. Use whenever writing .md documentation or performing final QA before delivering code.
---

# Technical Documentation Standards & Pre-Delivery Audit Checklist

## Technical Documentation Standards (`.md`)

1. **Language:** strictly **English** for the artifact itself (analytical summary stays Hungarian per dual-language protocol).
2. **Mandatory 7 Sections:**
   1. Executive Summary & Architecture
   2. Mathematical Foundations (LaTeX)
   3. Mode / Matrix Comparison Tables
   4. MTF / Sync Protocol
   5. Parameters Reference
   6. Quantitative Trading Playbooks + Out-of-Sample Testing & Risk Disclaimer
   7. Buffer / Object Map & `iCustom()` EA Integration Snippet
3. **Markdown Table Escaping Rule:** never place raw pipe `|` characters (such as `|x| < T`) inside Markdown table cells — they break column rendering. Write explicit inequalities instead (e.g., `-T < x < T`).
4. Never promise profitability; include the testing / out-of-sample / backtest disclaimer.

## Sensitivity & Code-Integrity Pre-Delivery Checklist

Before finalizing any implementation, independently verify — and explicitly summarize the result in `## 2. Kód Részletes Bemutatása`:

- [ ] **Chronological ordering:** `ArraySetAsSeries(..., false)` on all price inputs, caches, and buffers, applied before any math loop.
- [ ] **O(1) liveness:** no full-history loop on live ticks; `prev_calculated` respected; recursive registers never wiped (`ArrayInitialize` not called on active/bound buffers); Chan O(1) moments used where applicable.
- [ ] **Zero heap on ticks:** no `new`/`delete`, no non-reserved `ArrayResize` in `OnCalculate`/`OnTick` (reserve `2048`; `512` for lightweight dashboards).
- [ ] **Thread safety:** no `static` arrays inside member methods; all caches are instance members.
- [ ] **Plot-buffer & level invariants:** 2-buffer colored plots vs. 1-buffer `DRAW_LINE` never mixed; `INDICATOR_LEVELS` explicitly configured in `OnInit()`.
- [ ] **HA mapping:** exact `(-((int)InpSourcePrice) - 1)` formula used; `m_source_price` forwarded, never overwritten with `PRICE_CLOSE_STD`; no double HA pass.
- [ ] **Backward compatibility:** existing class names / `Init()` overloads / `Calculate()` signatures / `virtual` hooks preserved.
- [ ] **Library reuse & grounding:** every referenced engine exists in the verified catalog or was verified in context; nothing duplicated, guessed, or invented.
- [ ] **Type hygiene:** no jagged arrays (wrapped in `struct`); shared enums wrapped in `#ifndef` guards.
- [ ] **Numerical guards:** `1e-12`/`1e-16` epsilon-guarded divisions; `> 1e-12` `MathLog` guard; `[-1, +1]` clamp; `EMPTY_VALUE` instead of `NaN`/`inf`; DSP constants at 3-digit precision.
- [ ] **0 errors, 0 warnings:** clean compile in MetaEditor under strict 64-bit rules.
- [ ] **Pointer safety:** explicit `CheckPointer(ptr) != POINTER_INVALID && ptr != NULL`.
- [ ] **Baseline anchoring & subwindow:** `IndicatorSetDouble(INDICATOR_MINIMUM, 0.0)` for zero-based oscillators; `GetSubwindow()` starts with 0-param `ChartWindowFind()`.
- [ ] **Rendering throttle:** GUI updates/`ChartRedraw(0)` throttled `>= 250 ms` via `GetTickCount64()`, or gated by `drew_any == true`.
- [ ] **Deterministic seeding:** stochastic algorithms seed via `MathSrand((uint)time[win_start] ^ SeedConstant)`.
- [ ] **Volume integrity:** real-vs-tick volume arbitrated via `SYMBOL_VOLUME_LIMIT`; explicit Mute & Alert when real volume is mandatory.
- [ ] **No repainting:** closed-bar signals & structural state machines immutable (`<= rates_total - 2`, `m_last_processed_bar`) unless explicitly requested.
- [ ] **No code truncation:** 100% complete, immediately compilable files with standardized `Copyright 2026, xxxxxxxx` header.
- [ ] **Safety:** SL present (or explicit user waiver + warning); magic filtering; no secrets in source; no unauthorized external data transfer.
