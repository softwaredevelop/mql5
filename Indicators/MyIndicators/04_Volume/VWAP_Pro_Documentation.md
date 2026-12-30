# Volume Weighted Average Price (VWAP) Pro (v3.40)

Institutional Anchored Fair-Value Benchmark with Atomic Zero-Lag MTF Fast-Path & Odd/Even Gapped Dual-Buffer Engine

**Associated Source Files:**

- Wrapper Indicator: `MQL5\Indicators\VWAP_Pro.mq5` (`v3.40`)
- Core Calculation Engine: `MQL5\Include\MyIncludes\VWAP_Calculator.mqh` (`v3.40`)
- Shared Infrastructure: `MQL5\Include\MyIncludes\DataSync_Tools.mqh` (`v1.20`), `MQL5\Include\MyIncludes\HeikinAshi_Tools.mqh` (`v3.10`)

---

## 1. Executive Summary & Architecture

**VWAP Pro** is an institutional-grade price-volume benchmark that computes the **Volume-Weighted Average Price (VWAP)** anchored to discrete, deterministic temporal cycles: Daily Sessions, Weekly Opens, Monthly Opens, or Custom Intraday Windows.

Unlike unweighted moving averages that assign identical weight to every bar, **VWAP measures the true volume-weighted average transaction price since the active anchor boundary**. Execution desks and algorithmic routing frameworks (TWAP/VWAP) treat this level as the session liquidity equilibrium.

```text
┌────────────────────────────────────────────────────────────────────────┐
│                   ANCHORED VWAP ODD/EVEN GAPPED MODEL                  │
├────────────────────────────────────────────────────────────────────────┤
│                                                                        │
│   Session 1 (Odd Period: Buffer 0 Active, Buffer 1 = EMPTY_VALUE)      │
│   ════════════════════════════════════════                             │
│                                           │ (Clean Gap Across Reset)   │
│                                           ▼                            │
│                               Session 2 (Even Period: Buffer 1 Active) │
│                               ════════════════════════════════════     │
│                                                                        │
│   • Eliminates Diagonal Connector Lines Across Session Resets          │
│   • Apex v3.40: Atomic CopyRates + O(N+M) Two-Pointer MTF Sweep        │
└────────────────────────────────────────────────────────────────────────┘
```

### The Odd/Even Gapped Alternation Paradigm

Connecting a single `DRAW_LINE` buffer across midnight, weekend, or custom session resets produces misleading diagonal connector segments between the previous session close and the newly anchored opening price. **VWAP Pro** eliminates these artifacts through two alternating `INDICATOR_DATA` plots:

- **Odd Periods (1, 3, 5, ...):** Plot 1 (`BufferVWAP_Odd`) carries active prices; Plot 2 is set to `EMPTY_VALUE`.
- **Even Periods (2, 4, 6, ...):** Plot 2 (`BufferVWAP_Even`) carries active prices; Plot 1 is set to `EMPTY_VALUE`.
- **Result:** Clean, segmented fair-value curves with zero visual bleed across temporal boundaries.

### Engine vs. Wrapper Layered Architecture

```text
┌────────────────────────────────────────────────────────────────────────┐
│                      HeikinAshi_Tools.mqh (v3.10)                      │
│           Optional CHeikinAshi_Calculator Typical Price Feed           │
└──────────────────────────────────┬─────────────────────────────────────┘
                                   │
                                   ▼
┌────────────────────────────────────────────────────────────────────────┐
│                      VWAP_Calculator.mqh (v3.40)                       │
│   • Headless, thread-safe O(1) incremental stateful DSP engine         │
│   • Reserve-backed caches (2048) & state-safe resizing                 │
│   • Integer day/week boundary arithmetic & gap-safe custom sessions    │
│   • Backward-compatible 11-param & fused 12-param (TP export) APIs     │
└──────────────────────────────────┬─────────────────────────────────────┘
                                   │ Delivers Odd / Even VWAP streams
                                   ▼
┌────────────────────────────────────────────────────────────────────────┐
│                        VWAP_Pro.mq5 (v3.40)                            │
│   Thin graphical & MTF shell (zero chart objects, zero local static)   │
├──────────────────────────────────┬─────────────────────────────────────┤
│  Visual / Buffer Layer (2 Plots) │  Sync & MTF Layer                   │
│  • Buffer 0: BufferVWAP_Odd      │  • DataSync_Tools.mqh (v1.20)       │
│  • Buffer 1: BufferVWAP_Even     │  • Atomic CopyRates (Mode 2A / 2B)  │
│  • Chronological indexing        │  • Two-Pointer O(N+M) sweep         │
│  • Native redraw (no ChartRedraw)│  • ArrayBsearch O(log N) live snap  │
└──────────────────────────────────┴─────────────────────────────────────┘
```

### Multi-Instance & Thread-Safety Profile

- Designed for high-density terminals (**>180 concurrent indicator instances** across 14+ charts).
- Zero `static` mutable arrays inside class member methods; every cache array is strictly instance-scoped.
- Zero heap allocations on live ticks (`ArrayResize(..., rates_total, 2048)` reserve capacity on all internal caches and HTF staging arrays).
- Zero repainting of finalized closed bars.

---

## 2. Mathematical Foundations

### 2.1. Source Typical Price ($\text{TP}_k$)

In **Standard OHLC mode** (`CANDLE_STANDARD`):

$$\text{TP}_k = \left(\text{High}_k + \text{Low}_k + \text{Close}_k\right) \cdot \frac{1}{3}$$

In **Heikin Ashi mode** (`CANDLE_HEIKIN_ASHI`), computed via `CHeikinAshi_Calculator` (`CVWAPCalculator_HA`):

$$\text{TP}_{\text{HA}, k} = \left(\text{High}_{\text{HA}, k} + \text{Low}_{\text{HA}, k} + \text{Close}_{\text{HA}, k}\right) \cdot \frac{1}{3}$$

In source code, division by `3.0` is hoisted to reciprocal multiplication (`VWAP_INV_THREE = 0.3333333333333333`). When a single bar arrives (`rates_total == 1`), `CVWAPCalculator_HA` explicitly seeds bar `0` directly because `CHeikinAshi_Calculator::Calculate` skips arrays with fewer than 2 bars.

### 2.2. Cumulative Volume-Weighted Formulation

At bar $t$ belonging to the active anchor interval starting at bar $a(t)$:

$$C_{\text{TPV}}(t) = \sum_{k=a(t)}^{t} \left(\text{TP}_k \cdot V_k^{\star}\right), \qquad C_V(t) = \sum_{k=a(t)}^{t} V_k^{\star}$$

$$\mu_{\text{VWAP}}(t) = \begin{cases} \dfrac{C_{\text{TPV}}(t)}{C_V(t)}, & \text{if } C_V(t) > 10^{-12} \\ \text{EMPTY\_VALUE}, & \text{otherwise} \end{cases}$$

where effective volume $V_k^{\star}$ is floored at `1` to prevent zero-volume stalls on illiquid opening bars:

$$V_k^{\star} = \max\left(1, \; V_k\right)$$

Real volume (`volume[k]`) is selected when `InpVolumeType == VOLUME_REAL` and `(long)SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_LIMIT) > 0`; otherwise the engine falls back to `tick_volume[k]` with an explicit diagnostic `PrintFormat` warning in the Journal.

### 2.3. O(1) Incremental State Seeding

For every processed bar $i$, the engine commits four scalar state registers into persistent chronological arrays (`m_cache_tpv[]`, `m_cache_vol[]`, `m_cache_period_idx[]`, `m_cache_in_session[]`):

$$C_{\text{TPV}}(t) = \begin{cases} \text{TP}_t \cdot V_t^{\star}, & \text{if } \text{Reset}(t) = \text{true} \\ C_{\text{TPV}}(t-1) + \text{TP}_t \cdot V_t^{\star}, & \text{if } \text{Reset}(t) = \text{false} \end{cases}$$

On live ticks, `start_index = prev_calculated - 1`, so only the forming bar (and newly closed bar on bar transitions) is evaluated in strict $O(1)$ time. If `prev_calculated <= 0` or `prev_calculated > rates_total` (e.g., history shrink or reconnect), the engine performs a safe full recalculation from bar `0`.

### 2.4. Temporal Reset Boundaries (Shifted Integer Arithmetic)

Let the timezone-shifted Unix timestamp (in seconds, clamped non-negative) be:

$$t_{\text{s}}(i) = \max\left(0, \; t(i) + 3600 \cdot \Delta T_{\text{tz}}\right), \qquad d(i) = \left\lfloor \frac{t_{\text{s}}(i)}{86400} \right\rfloor$$

All four reset modes apply `m_tz_shift_seconds` consistently:

1. **`PERIOD_SESSION` (Daily Reset):**
   $$\text{Reset}(i) \iff d(i) \ne d(i - 1)$$
   Uses pure integer day indices (`0` calls to `TimeToStruct`).

2. **`PERIOD_WEEK` (Weekly Reset — Sunday-Aligned Broker Week):**
   Because Unix epoch day `0` (`1970-01-01`) was Thursday, offsetting by `+4` maps Sunday (`day_of_week = 0`) cleanly to week boundaries:
   $$w(i) = \left\lfloor \frac{d(i) + 4}{7} \right\rfloor, \qquad \text{Reset}(i) \iff w(i) \ne w(i - 1)$$
   Matches Forex Sunday-evening market opens while remaining strictly monotonic across multi-week data gaps (unlike naive `day_of_week < prev_day_of_week` comparisons) with `0` calls to `TimeToStruct`.

3. **`PERIOD_MONTH` (Monthly Reset):**
   Evaluated strictly when $d(i) \ne d(i - 1)$ (skipping `TimeToStruct` on intra-day bars):
   $$\text{Reset}(i) \iff \text{Month}(t_{\text{s}}(i)) \ne \text{Month}(t_{\text{s}}(i - 1)) \;\lor\; \text{Year}(t_{\text{s}}(i)) \ne \text{Year}(t_{\text{s}}(i - 1))$$

4. **`PERIOD_CUSTOM_SESSION` (Intraday Custom Window `[S, E)` in minutes):**
   Let $m(i) = \left\lfloor (t_{\text{s}}(i) \bmod 86400) / 60 \right\rfloor$:
   - **Daytime Window ($E > S$, e.g., `09:30` to `16:00`):** Inside when $S \le m(i) < E$. Resets on session entry **or** when $d(i) \ne d(i - 1)$ (protecting against missing off-session bars across weekends/holidays).
   - **Overnight Window ($E < S$, e.g., `22:00` to `06:00`):** Inside when $m(i) \ge S$ or $m(i) < E$. Resets on session entry **or** when $t_{\text{s}}(i) - t_{\text{s}}(i - 1) \ge 86400$.
   - **24-Hour Rolling Window ($E = S$):** Always inside; resets daily when crossing minute $S$ or after a gap $\ge 86400$ seconds.

### 2.5. Alternating Odd/Even Buffer Allocation

Let $p(i)$ be the cumulative count of reset boundaries encountered from bar `0` through bar $i$. If `in_session` is true and `time[i] >= cutoff_time` (optional `max_history_days` filter):

$$\left(\text{Odd}[i], \; \text{Even}[i]\right) = \begin{cases} \left(\mu_{\text{VWAP}}(i), \; \text{EMPTY\_VALUE}\right), & \text{if } p(i) \bmod 2 = 1 \\ \left(\text{EMPTY\_VALUE}, \; \mu_{\text{VWAP}}(i)\right), & \text{if } p(i) \bmod 2 = 0 \end{cases}$$

When outside a custom session window, both buffers receive `EMPTY_VALUE`.

---

## 3. Mode & Version Comparison Matrices

### 3.1. Architecture Evolution Matrix (`v3.00` vs. `v3.30` vs. `v3.40`)

| Engineering Dimension | Legacy (`v3.00`) | Previous Refactor (`v3.30`) | Apex Edition (`v3.40`) |
| :--- | :--- | :--- | :--- |
| **Live-Tick Time Complexity** | $O(N)$ full history pass | $O(1)$ incremental | **$O(1)$ incremental (zero-heap, reserve `2048`)** |
| **MTF Mode 2A History Fetch** | Multiple `Copy*` API calls | 6 separate `Copy*` + unchecked `CopyRealVolume` | **1 atomic `CopyRates()` query** |
| **MTF Mode 2A LTF Projection** | `iBarShift()` inside loop | `iBarShift()` inside loop ($O(N \log M)$ API) | **Two-Pointer Sweep ($O(N + M)$, 0 API calls)** |
| **MTF Mode 2B Live Tick Update** | `iBarShift()` polling | 1 `CopyRates` + `ArrayBsearch` (boundary bug at `count == min`) | **1 `CopyRates` + timestamp match guard + `ArrayBsearch`** |
| **Transient MTF Sync Failure** | `return 0` (wipes chart) | `return 0` (wipes chart) | **Returns `prev_calculated` once primed** |
| **Stale `g_last_htf_time` Guard** | N/A | Updated before `Copy*` (silent stale risk) | **Committed strictly after successful calc** |
| **Non-Bound Buffer Expansion** | Full reset risk | `ArrayInitialize` wiped history | **Fills only newly added tail range** |
| **Calendar Reset Performance** | `TimeToStruct` every bar | `TimeToStruct` every bar (no TZ on Week/Month) | **Integer day/week IDs, TZ-consistent, gap-safe** |
| **HA Single-Bar Safety** | Unprotected | Uninitialized slot if `rates_total == 1` | **Direct bar-0 HA seeding** |
| **Custom Session Validation** | Unchecked | Silent fallback on malformed string | **Strict `HH:MM` range check (`INIT_PARAMETERS_INCORRECT`)** |

### 3.2. Reset Period Behavior Matrix

| Enum Mode | Boundary Trigger | Uses `InpSessionTimezoneShift` | Gap-Safe (`>= 7d` / Missing Off-Session) | Recommended Use Case |
| :--- | :--- | :---: | :---: | :--- |
| `PERIOD_SESSION` | Midnight (`00:00`) day index change | Yes | Yes | Intraday FX, Metals, Crypto, Indices |
| `PERIOD_WEEK` | Sunday-aligned week index change | Yes | Yes | Swing intraday, weekly balance framing |
| `PERIOD_MONTH` | Calendar month or year change | Yes | Yes | Macro positioning, institutional value |
| `PERIOD_CUSTOM_SESSION` | `InpCustomSessionStart` to `InpCustomSessionEnd` | Yes | Yes (daytime, overnight, 24h) | Cash Equity RTH (`09:30–16:00`), Asian/London/NY windows |

---

## 4. MTF & Synchronization Protocol

`VWAP_Pro.mq5` unifies native and higher-timeframe execution in a single binary without separate `_MTF.mq5` wrappers.

### 4.1. Mode Routing

- **Mode 1 (`InpTimeframe == PERIOD_CURRENT` or equals `Period()`):** Direct zero-lag $O(1)$ call into `g_calculator.Calculate(...)` on chart buffers. No timer is started.
- **Mode 2 (`InpTimeframe > Period()`):** Activates the synchronized MTF Fast-Path engine and registers a 1-second background timer (`EventSetTimer(1)`).
- **Direction Guard:** Selecting `InpTimeframe < Period()` is rejected in `OnInit()` with `INIT_PARAMETERS_INCORRECT`.

### 4.2. Background Daemon & Transient Gap Policy

- `OnTimer()` delegates strictly to `CDataSync::OnTimerUpdate(_Symbol, g_calc_timeframe, VWAP_PRO_MIN_HTF_BARS, g_data_synced)` — no local polling loops.
- `OnCalculate()` verifies readiness via `CDataSync::EnsureHTFDataReady(...)`.
- On any transient gap (`EnsureHTFDataReady` false, invalid `iTime`, insufficient `iBars`, or short `CopyRates`), the indicator returns `(prev_calculated > 0) ? prev_calculated : 0` so already rendered data is never cleared.

### 4.3. Mode 2A — HTF Bar Closure / Cold Start

Triggered when `htf_time_current != g_last_htf_time`, `prev_calculated == 0`, or `!g_data_ready`:

1. Requests `request_count = MathMin(htf_bars, VWAP_PRO_MAX_HTF_BARS)` (`MAX_HTF_BARS = 3000`, `MIN_HTF_BARS = 10`).
2. Fetches OHLCV in **one atomic `CopyRates()` call** into chronological `h_rates[]` (reserve capacity `2048`).
3. Unpacks into `h_time`, `h_open`, `h_high`, `h_low`, `h_close`, `h_tick_vol`, and `h_vol` (unified `g_use_real_vol` arbitration).
4. Evaluates `g_calculator.Calculate(g_htf_count, 0, ...)`.
5. Commits `g_last_htf_time = h_time[g_htf_count - 1]` and `g_data_ready = true` **strictly after** step 4 completes.
6. Projects HTF results onto chart buffers via a **Two-Pointer Chronological Sweep** ($O(N + M)$, zero `iBarShift()` calls). Chart bars older than `h_time[0]` receive `EMPTY_VALUE`.

### 4.4. Mode 2B — Live Tick Fast-Path

Triggered on intra-bar ticks when no new HTF candle has opened:

1. Verifies `live_idx >= 0 && g_htf_count >= VWAP_PRO_MIN_HTF_BARS` (where `live_idx = g_htf_count - 1`).
2. Reads strictly the forming HTF bar via `CopyRates(_Symbol, g_calc_timeframe, 0, 1, htf_rate)`.
3. Guards against rollover race conditions by verifying `htf_rate[0].time == h_time[live_idx]` before updating RAM caches.
4. Calls `g_calculator.Calculate(g_htf_count, g_htf_count, ...)` (recomputing only 1 HTF bar).
5. Locates the start of the active HTF block on the LTF chart with `O(log N)` `ArrayBsearch(time, g_last_htf_time)` and writes `odd_val` / `even_val` forward to `rates_total - 1`.

---

## 5. Parameters Reference

Input group titles are standardized (`=== ... ===`). Parameter ordering, names, and types remain 100% compatible with `v3.30` templates and `iCustom()` calls.

### `=== Timeframe Settings ===`

| Parameter | Type | Default | Range / Notes |
| :--- | :--- | :--- | :--- |
| `InpTimeframe` | `ENUM_TIMEFRAMES` | `PERIOD_CURRENT` | Must be `PERIOD_CURRENT` or `>= Period()`. Lower timeframes return `INIT_PARAMETERS_INCORRECT`. |

### `=== Period Settings ===`

| Parameter | Type | Default | Range / Notes |
| :--- | :--- | :--- | :--- |
| `InpResetPeriod` | `ENUM_VWAP_PERIOD` | `PERIOD_SESSION` | `PERIOD_SESSION`, `PERIOD_WEEK`, `PERIOD_MONTH`, or `PERIOD_CUSTOM_SESSION`. |
| `InpSessionTimezoneShift` | `int` | `0` | Hours vs. broker server time. Validated strictly within `-24` to `+24`. Applied to all four reset modes. |
| `InpCustomSessionStart` | `string` | `"09:30"` | Valid `HH:MM` (`00:00`–`23:59`). Used when `InpResetPeriod == PERIOD_CUSTOM_SESSION`. |
| `InpCustomSessionEnd` | `string` | `"16:00"` | Valid `HH:MM` (`00:00`–`23:59`). Supports daytime (`E > S`), overnight (`E < S`), and 24h rolling (`E == S`). |

### `=== Calculation Settings ===`

| Parameter | Type | Default | Range / Notes |
| :--- | :--- | :--- | :--- |
| `InpVolumeType` | `ENUM_APPLIED_VOLUME` | `VOLUME_TICK` | `VOLUME_TICK` or `VOLUME_REAL`. Automatic fallback to tick volume with Journal warning when broker `SYMBOL_VOLUME_LIMIT <= 0`. |
| `InpCandleSource` | `ENUM_CANDLE_SOURCE` | `CANDLE_STANDARD` | `CANDLE_STANDARD` (raw OHLC typical price) or `CANDLE_HEIKIN_ASHI` (smoothed typical price via `CHeikinAshi_Calculator`). |

### `=== Visual Settings ===`

| Parameter | Type | Default | Range / Notes |
| :--- | :--- | :--- | :--- |
| `InpColorVWAP` | `color` | `clrOrange` | Shared line color for both Odd and Even segments. |
| `InpStyleVWAP` | `ENUM_LINE_STYLE` | `STYLE_SOLID` | Line style for both segments. |
| `InpWidthVWAP` | `int` | `2` | Validated strictly within `1` to `5`. |

---

## 6. Quantitative Trading Playbooks & Risk Disclaimer

```text
┌────────────────────────────────────────────────────────────────────────┐
│                     VWAP INSTITUTIONAL PLAYBOOKS                       │
├────────────────────────────────────────────────────────────────────────┤
│ 1. Session Open Gap Fade:      Mean-revert opening overextensions back │
│                                toward the developing anchor VWAP.      │
│ 2. Institutional Value Retest: Trade pullbacks to VWAP in directional  │
│                                regimes with closed-bar confirmation.   │
│ 3. Multi-Timeframe Alignment:  Filter LTF entries against H1 / D1      │
│                                VWAP regime (Mode 2 Fast-Path).         │
└────────────────────────────────────────────────────────────────────────┘
```

### 6.1. Session Open Mean Reversion Fade

- **Context:** Large opening gaps push early price action away from the newly anchored VWAP while liquidity is still discovering equilibrium.
- **Execution:** Wait for initial volume stabilization and lower-timeframe reversal structure (confirmed on closed bars), then target the developing VWAP anchor. Invalidate promptly if sustained expansion accepts beyond the opening drive extreme.

### 6.2. Institutional Value Retest (Trend Continuation)

- **Bullish Setup:** Price establishes acceptance above an upward-sloping VWAP, pulls back into VWAP from above, and prints a closed-bar bullish rejection (e.g., wick rejection or Heikin Ashi shift). Stop loss below the rejection swing low.
- **Bearish Setup:** Price accepts below a downward-sloping VWAP, rallies back into VWAP from below, and prints a closed-bar bearish rejection. Stop loss above the rejection swing high.

### 6.3. Multi-Timeframe Fair-Value Alignment

- Attach one `VWAP_Pro` instance on `PERIOD_CURRENT` (e.g., M5 session VWAP) and a second instance set to `PERIOD_H4` or `PERIOD_D1` (or weekly reset).
- Restrict directional trend-continuation entries to trades aligned with both anchor regimes, treating counter-regime signals as tactical mean-reversion only.

### Out-of-Sample Testing & Risk Disclaimer

This indicator and its accompanying integration example implement deterministic mathematical logic for analytical and educational purposes only. **No profitability, edge, or risk-free performance is promised or implied.** Always validate any strategy built on VWAP signals with out-of-sample testing, walk-forward evaluation, realistic spread/commission/slippage modeling, and disciplined position sizing with explicit Stop Loss protection. Historical backtests and simulated executions do not guarantee future trading results.

---

## 7. Buffer / Object Map & `iCustom()` EA Integration Snippet

### 7.1. Indicator Buffer Allocation

| Buffer Index | Identifier | Buffer Type | Visual Plot | Content Description |
| :---: | :--- | :--- | :--- | :--- |
| `0` | `BufferVWAP_Odd` | `INDICATOR_DATA` | Plot 1 (`DRAW_LINE`) | Active VWAP values during odd-numbered periods (`1, 3, 5, ...`); `EMPTY_VALUE` otherwise. |
| `1` | `BufferVWAP_Even` | `INDICATOR_DATA` | Plot 2 (`DRAW_LINE`) | Active VWAP values during even-numbered periods (`2, 4, 6, ...`); `EMPTY_VALUE` otherwise. |

**Chart Objects:** None. `VWAP_Pro` creates zero graphical chart objects and never invokes `ChartRedraw()` inside `OnCalculate()`.

**Public Engine API (for downstream `.mq5`/`.mqh` consumers):**

- `CVWAPCalculator::Init(period, vol_type, tz_shift_hours=0, enabled=true, max_history_days=0)`
- `CVWAPCalculator::Init(start_time, end_time, vol_type, enabled=true, max_history_days=0, tz_shift_hours=0)`
- `CVWAPCalculator::Calculate(rates_total, prev_calculated, time, open, high, low, close, tick_volume, volume, vwap_odd, vwap_even)` (11-param)
- `CVWAPCalculator::Calculate(..., vwap_odd, vwap_even, typical_price_out)` (12-param fused typical-price export)
- `CVWAPCalculator::GetTypicalPrice(index)` / `CVWAPCalculator::CopyTypicalPrice(dest)` / `CVWAPCalculator::IsTimeInSession(bar_time)`

### 7.2. Merged Odd/Even `iCustom()` EA Integration Snippet

Because only **one** buffer holds a valid price on any given bar while the other holds `EMPTY_VALUE`, Expert Advisors must read **both Buffer 0 and Buffer 1** and select the active value. Note that `ENUM_CANDLE_SOURCE` is defined in `VWAP_Pro.mq5` (not `VWAP_Calculator.mqh`), so it is declared with an `#ifndef` guard below.

```mql5
//+------------------------------------------------------------------+
//|                                         EA_VWAP_Pro_Interface.mq5|
//|                                          Copyright 2026, xxxxxxxx|
//+------------------------------------------------------------------+
#property copyright   "Copyright 2026, xxxxxxxx"
#property version     "1.10"
#property description "Reference iCustom() integration example for VWAP_Pro v3.40 (Odd/Even buffer merge)."

//--- Shared VWAP period enum definition
#include <MyIncludes\VWAP_Calculator.mqh>

//--- Mirror candle-source enum from VWAP_Pro.mq5 with include guard
#ifndef ENUM_CANDLE_SOURCE_DEFINED
#define ENUM_CANDLE_SOURCE_DEFINED
enum ENUM_CANDLE_SOURCE
  {
   CANDLE_STANDARD,      // Use standard OHLC data
   CANDLE_HEIKIN_ASHI    // Use Heikin Ashi smoothed data
  };
#endif

//--- EA Inputs
input group "=== VWAP Indicator Parameters ==="
input ENUM_TIMEFRAMES     InpVWAPTimeframe = PERIOD_CURRENT;  // Indicator Calculation Timeframe
input ENUM_VWAP_PERIOD    InpVWAPReset     = PERIOD_SESSION;  // Reset Period
input int                 InpVWAPTzShift   = 0;               // Timezone Shift (hours)
input string              InpSessionStart  = "09:30";         // Custom Session Start (HH:MM)
input string              InpSessionEnd    = "16:00";         // Custom Session End (HH:MM)
input ENUM_APPLIED_VOLUME InpVWAPVolume    = VOLUME_TICK;     // Volume Source
input ENUM_CANDLE_SOURCE  InpVWAPSource    = CANDLE_STANDARD; // Candle Source

//--- Global Indicator Handle
int g_vwap_handle = INVALID_HANDLE;

//+------------------------------------------------------------------+
//| Expert initialization function                                   |
//+------------------------------------------------------------------+
int OnInit()
  {
   if(g_vwap_handle != INVALID_HANDLE)
      IndicatorRelease(g_vwap_handle);

   // Instantiate on chart _Period so MTF projection indices match chart shifts directly
   g_vwap_handle = iCustom(_Symbol,
                           _Period,
                           "VWAP_Pro",
                           InpVWAPTimeframe,
                           InpVWAPReset,
                           InpVWAPTzShift,
                           InpSessionStart,
                           InpSessionEnd,
                           InpVWAPVolume,
                           InpVWAPSource,
                           clrOrange,
                           STYLE_SOLID,
                           2);

   if(g_vwap_handle == INVALID_HANDLE)
     {
      PrintFormat("EA Error: Failed to create VWAP_Pro handle. Error Code: %d", GetLastError());
      return INIT_FAILED;
     }

   return INIT_SUCCEEDED;
  }

//+------------------------------------------------------------------+
//| Expert deinitialization function                                 |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
  {
   if(g_vwap_handle != INVALID_HANDLE)
     {
      IndicatorRelease(g_vwap_handle);
      g_vwap_handle = INVALID_HANDLE;
     }
  }

//+------------------------------------------------------------------+
//| Helper: Extract Merged Active VWAP Value from Odd/Even Buffers   |
//+------------------------------------------------------------------+
double GetActiveVWAP(const int shift)
  {
   if(g_vwap_handle == INVALID_HANDLE || BarsCalculated(g_vwap_handle) <= shift)
      return EMPTY_VALUE;

   double odd_buf[1], even_buf[1];
   if(CopyBuffer(g_vwap_handle, 0, shift, 1, odd_buf)  < 1 ||
      CopyBuffer(g_vwap_handle, 1, shift, 1, even_buf) < 1)
      return EMPTY_VALUE;

   if(odd_buf[0] != EMPTY_VALUE && odd_buf[0] > 0.0)
      return odd_buf[0];

   if(even_buf[0] != EMPTY_VALUE && even_buf[0] > 0.0)
      return even_buf[0];

   return EMPTY_VALUE;
  }

//+------------------------------------------------------------------+
//| Expert tick function (telemetry read-only example; no orders)    |
//+------------------------------------------------------------------+
void OnTick()
  {
   const double closed_vwap = GetActiveVWAP(1);
   const double live_vwap   = GetActiveVWAP(0);

   if(closed_vwap == EMPTY_VALUE || closed_vwap <= 0.0)
      return;

   double close_arr[2];
   ArraySetAsSeries(close_arr, true);
   if(CopyClose(_Symbol, _Period, 0, 2, close_arr) < 2)
      return;

   const double closed_close = close_arr[1];
   const string regime = (closed_close > closed_vwap) ? "BULLISH BIAS (Above VWAP)" :
                         (closed_close < closed_vwap) ? "BEARISH BIAS (Below VWAP)" :
                                                        "EQUILIBRIUM";

   Comment(StringFormat("VWAP Pro v3.40 Telemetry:\n"
                        "Live VWAP (Shift 0):   %.*f\n"
                        "Closed VWAP (Shift 1): %.*f | Closed Close: %.*f\n"
                        "Regime: %s",
                        _Digits, live_vwap,
                        _Digits, closed_vwap, _Digits, closed_close,
                        regime));
  }
//+------------------------------------------------------------------+
```
