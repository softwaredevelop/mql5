---
name: mql5-coding-and-events
description: Core MQL5 coding standards, event-handler lifecycle rules (OnInit, OnDeinit, OnTick, OnCalculate, OnTradeTransaction, OnTimer), indicator essentials, sandbox file I/O, chart object hygiene, and standardized file header template. Use whenever creating, refactoring, or reviewing any .mq5 or .mqh file.
---

# MQL5 Coding Essentials, Event Handlers & File/Object Rules

## Coding Essentials

### Prefer

Explicit types, checked return values, small focused helpers, `input group "=== ... ==="` sections for user settings, `enum` for modes, named constants instead of magic literals, symbol/account properties (`_Digits`, `SYMBOL_TRADE_TICK_SIZE`) instead of hard-coded assumptions, one responsibility per function, and stack-embedded calculators (`CMyCalc g_calc;`) when polymorphism is not required.

### Avoid

- MQL4-style trading code (`OrderSend` with legacy signatures, `OrderSelect` loops over `OrdersTotal()` without filters).
- Unchecked `OrderSend` / `CTrade` results.
- Uninitialized, unused, or shadowed variables; hidden side effects; unreachable code.
- Monolithic functions; broad refactoring without explicit request.
- Indicator handles created on every tick; full-history recalculation on live ticks.
- Calling `ArrayInitialize()` on active/bound buffers during live expansion.
- Hard-coded digits / pip sizes / lot steps; `MathPow(x, 2)` in inner loops.
- Excessive `NormalizeDouble` instead of tick-size (`SYMBOL_TRADE_TICK_SIZE`) or volume-step normalization.

### Comments

Use comments for **intent, assumptions, and trading risk**. Never add comments that merely restate obvious syntax.

## Event-Handler Rules

| Handler | Rules |
| --- | --- |
| `OnInit` | Validate all inputs (`INIT_PARAMETERS_INCORRECT`), create indicator handles, bind indicator buffers (`ArraySetAsSeries(..., false)`) and lock plot-to-buffer layout, set `PLOT_EMPTY_VALUE`, configure `INDICATOR_MINIMUM = 0.0` for zero-based oscillators, explicitly configure `INDICATOR_LEVELS` and loop over every level index for value/color/style/width, initialize `CTrade` (for EAs), set magic/deviation/timers, generate deterministic `g_prefix` (`ChartID()` + params + `InpInstanceID`) and persist `g_indicator_shortname`. Return meaningful `INIT_*` codes. |
| `OnDeinit` | Release indicator handles (`IndicatorRelease`), kill timers, close files, delete **only program-owned** chart objects (`ObjectsDeleteAll(0, g_prefix)`), safely delete dynamic pointers via `CheckPointer()`, `ChartRedraw(0)`. |
| `OnTick` | **Expert Advisors only.** Avoid heavy per-tick work; use new-bar / state guards for bar-based logic; separate signal generation from execution; prevent duplicate entries. |
| `OnCalculate` | **Indicators only.** One valid signature; check `rates_total`; handle `prev_calculated`; return `(prev_calculated > 0) ? prev_calculated : 0` on transient MTF data gaps (never `return 0` once primed); avoid unnecessary full recalculation; fill invalid values with `EMPTY_VALUE`; return `rates_total` on success; **never trade from indicators**. |
| `OnTradeTransaction` | Use when behavior depends on actual fills, partial fills, order changes, deals, or broker-side transaction details. |
| `OnTimer` | Only for throttled/background work (data sync, GUI refresh). **No local polling loops** — delegate strictly to `CDataSync::OnTimerUpdate(...)`. |

## Indicator Essentials

- Set explicitly: indicator window, buffer count, plot count, plot label/type/style/color/width, short name.
- Bind dynamic `double` buffers with `SetIndexBuffer`. **Do not resize indicator buffers manually after binding.**
- Call `ArraySetAsSeries` explicitly; default is chronological `false`.
- Always `PlotIndexSetDouble(idx, PLOT_EMPTY_VALUE, EMPTY_VALUE)`.
- For oscillators rising from zero: `IndicatorSetDouble(INDICATOR_MINIMUM, 0.0)`.
- Precision integrity: `IndicatorSetInteger(INDICATOR_DIGITS, _Digits + 2)` for scale-sensitive values.
- **Level configuration trap:** Calling `IndicatorSetInteger(INDICATOR_LEVELS, n)` in `OnInit()` wipes all `#property indicator_level*` values to `0.0`. Always set `INDICATOR_LEVELVALUE`, `INDICATOR_LEVELCOLOR`, `INDICATOR_LEVELSTYLE`, and `INDICATOR_LEVELWIDTH` explicitly in `OnInit()` *after* setting `INDICATOR_LEVELS`, omitting `INDICATOR_LEVELTEXT` clutter and omitting redundant `0.0` lines in Histogram mode.
- Indicator handles: create in `OnInit`, check `INVALID_HANDLE`, verify readiness via `BarsCalculated` or copied counts, read with `CopyBuffer`, release in `OnDeinit`.
- **Unless the user explicitly requests repainting, never change finalized closed-bar signals.** Warn whenever current-bar values can change before bar close.

## Market Data, Files & Chart Objects

- Use `CopyRates`, `CopyTime`, `CopyOpen`, `CopyHigh`, `CopyLow`, `CopyClose`, `CopyBuffer`, `CopyTickVolume` **with checked return values**. Set `ArraySetAsSeries` explicitly when indexing depends on it.
- MQL5 file I/O runs inside the terminal sandbox — never assume arbitrary disk access. Use correct `FileOpen` flags, delimiters, encoding, and sharing flags; **always `FileClose`** every handle (including on early-exit paths).
- Chart objects: use a unique program-owned prefix (`ChartID()`-derived). **Never delete user or other-program objects.** Perform in-place zero-flicker upserts instead of recreating objects every tick.
- Runtime data belongs in `MQL5/Files`, temporary tooling in `MQL5/Files/Temp`, backups in `MQL5/Files/Backup`. Do not create backup/temp/generated files next to the project unless requested.

## Standardized File Header Template

- Zero tolerance: every file compiles with **0 errors and 0 warnings** under strict 64-bit rules.

```mql5
//+------------------------------------------------------------------+
//|                                                   [FileName].mq5 |
//|                                          Copyright 2026, xxxxxxxx|
//+------------------------------------------------------------------+
#property copyright   "Copyright 2026, xxxxxxxx"
#property version     "1.00" // Apex Edition: O(1) vectorized, zero-heap, thread-safe
#property description "Professional MQL5 Suite - 2026 Enterprise Apex Edition"
```
