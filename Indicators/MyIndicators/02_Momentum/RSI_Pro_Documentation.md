# RSI Pro (v6.21)

## Institutional Multi-Timeframe Relative Strength Index, Volatility Envelopes & Dual-Chart Divergence Suite

**Enterprise Apex Edition — High-Concurrency DSP Engine for MetaTrader 5*

---

## 1. Executive Summary & Architecture Overview

**RSI Pro (v6.21)** is an institutional-grade momentum, volatility, and divergence analysis suite built for MetaTrader 5. Engineered under a **Decoupled Component Architecture**, the suite separates low-level digital signal processing (DSP), statistical overlay modeling, Heikin Ashi synthesis, MTF synchronization, and non-repainting geometric divergence detection into specialized, isolated modules.

Standard RSI implementations suffer from high ALU division overhead, division-by-zero runtime exceptions during illiquid bars, repainting divergence signals, heap churn on live ticks, and chart-object/subwindow collisions when multiple oscillator instances run concurrently. **RSI Pro resolves these issues through the following component stack**:

```text
┌──────────────────────────────────────────────────────────────────────────────┐
│                     RSI PRO 4-TIER COMPONENT ARCHITECTURE                    │
├──────────────────────────────────────────────────────────────────────────────┤
│ 1. RSI_Engine.mqh (v2.10)        • Wilder's RMA with FMA Reciprocals         │
│                                  • Zero-Division Algebraic Simplification    │
│                                  • 1.0e-12 Epsilon Guard & Synthetic HA      │
├──────────────────────────────────────────────────────────────────────────────┤
│ 2. RSI_Pro_Calculator.mqh (v5.10)• Modular 9-Algorithm Signal Line           │
│                                  • Transcendental-Free Bollinger Dispersion  │
│                                  • EMPTY_VALUE Warmup Safety Guard           │
├──────────────────────────────────────────────────────────────────────────────┤
│ 3. Divergence_Engine.mqh (v2.01) • Non-Repainting Closed-Bar Pivot Scanner   │
│                                  • Neighbor EMPTY_VALUE & Duplicate Guards   │
│                                  • 4-Regime Classification (Reg & Hidden)    │
├──────────────────────────────────────────────────────────────────────────────┤
│ 4. RSI_Pro.mq5 (v6.21 Wrapper)   • Two-Pointer MTF Fast-Path & DataSync      │
│                                  • Deterministic InpInstanceID Isolation     │
│                                  • Resilient Subwindow Auto-Locator          │
└──────────────────────────────────────────────────────────────────────────────┘
```

### Supporting Core Infrastructure

- **`MovingAverage_Engine.mqh` (`v3.60`):** Modular micro-kernel facade providing 9 validated moving average algorithms (`SMA`, `EMA`, `SMMA`, `LWMA`, `TMA`, `DEMA`, `TEMA`, `VWMA`, `HMA`).
- **`HeikinAshi_Tools.mqh` (`v3.10`):** High-speed chronological Heikin Ashi candle synthesizer supporting all 7 standard and 7 HA applied price sources (`ENUM_APPLIED_PRICE_HA_ALL`).
- **`DataSync_Tools.mqh` (`v1.20`):** Centralized MTF readiness verification (`EnsureHTFDataReady`) and timer-driven background synchronization (`OnTimerUpdate`).

---

## 2. Mathematical Foundations & DSP Optimizations

```text
           RAW PRICE SERIES: Standard (7 Modes) or Heikin Ashi (7 Modes)
                                         │
                                         ▼
                          Change: Δ = Price[i] - Price[i-1]
                              ┌──────────┴──────────┐
                              ▼                     ▼
                     Positive: Gain        Negative: Loss
                              └──────────┬──────────┘
                                         ▼
                           Wilder's RMA Smoothing (FMA)
                                         │
                                         ▼
                           Optimized Algebraic RSI
                     (100 · AvgGain) / (AvgGain + AvgLoss)
                                         │
             ┌───────────────────────────┴───────────────────────────┐
             ▼                                                       ▼
     9-Model Signal Line                                 Bollinger Dispersion Bands
   (SMA, EMA, HMA, TEMA...)                              MA ± Multiplier · StDev(RSI)
```

### 2.1. Wilder's RSI with Zero-Division Algebraic Simplification

The classical formulation of the Relative Strength Index relies on computing the Relative Strength ratio ($RS$) followed by a secondary division:
$$RS = \frac{\text{AvgGain}}{\text{AvgLoss}}, \quad\quad RSI = 100 - \frac{100}{1 + RS}$$

When $\text{AvgLoss} \to 0$ (e.g., during strong parabolic bull runs or flat/illiquid bars), standard code risks division-by-zero exceptions or floating-point infinity (`+inf`).

**RSI Pro applies an algebraic reduction that eliminates the intermediate ratio completely**:
$$RSI = 100 - \frac{100}{1 + \frac{\text{AvgGain}}{\text{AvgLoss}}} = \frac{100 \cdot \text{AvgGain}}{\text{AvgGain} + \text{AvgLoss}}$$

- **ALU Advantage:** Reduces two floating-point divisions to a single division.
- **Epsilon Immunity Guard:** During warmup ($i < P$), `rsi_buffer[i]` is initialized to `50.0` while accumulating gains and losses. At $i = P$, the initial SMA seed is computed (`* (1.0 / P)`). Whenever $\text{AvgGain} + \text{AvgLoss} \le 1.0 \times 10^{-12}$, the engine safely outputs `50.0` (neutral equilibrium).

### 2.2. FMA-Friendly Wilder Smoothing (RMA)

Wilder's smoothing is a first-order Infinite Impulse Response (IIR) filter. During `Init()`, the engine precomputes the exact reciprocals:
$$\alpha = \frac{1}{P}, \quad\quad \beta = (P - 1) \cdot \frac{1}{P}$$
For $i > P$, the update equations execute via pipelined Multiply-Add operations with zero runtime divisions:
$$\text{AvgGain}_i = \text{AvgGain}_{i-1} \cdot \beta + \text{Gain}_i \cdot \alpha$$
$$\text{AvgLoss}_i = \text{AvgLoss}_{i-1} \cdot \beta + \text{Loss}_i \cdot \alpha$$

### 2.3. Transcendental-Free Bollinger Dispersion Bands

In `RSI_Pro_Calculator.mqh`, standard deviation is computed directly with ALU multiplication rather than slow transcendental `MathPow(diff, 2.0)` calls, and protected against extended MA warmup `EMPTY_VALUE` samples:
$$\text{diff} = \text{RSI}_{i-j} - \text{SignalMA}_i$$
$$\text{SumSq} = \sum_{j=0}^{M-1} (\text{diff} \cdot \text{diff})$$
$$\sigma_i = \sqrt{\text{SumSq} \times \frac{1}{M}}$$
$$\text{UpperBand}_i = \text{SignalMA}_i + D \cdot \sigma_i, \quad\quad \text{LowerBand}_i = \text{SignalMA}_i - D \cdot \sigma_i$$

If `SignalMA[i] == EMPTY_VALUE` (for example, during extended warmup of multi-stage MAs like `DEMA`, `TEMA`, or `HMA`), `ma_out[i]`, `upper_out[i]`, and `lower_out[i]` are explicitly assigned `EMPTY_VALUE`.

### 2.4. Heikin Ashi Applied-Price Mapping

Because `ENUM_APPLIED_PRICE_HA_ALL` defines Heikin Ashi modes using negative enum integers (`PRICE_HA_CLOSE = -1` down to `PRICE_HA_WEIGHTED = -7`), `RSI_Pro.mq5` converts HA selections into standard `ENUM_APPLIED_PRICE` constants via:
$$\text{price\_type} = -(\text{int})(\text{InpSourcePrice}) - 1 \quad (\text{when } \text{InpSourcePrice} \le -1)$$
This ensures an exact 1:1 mapping into `CRSIEngine_HA::PrepareData()`, where Heikin Ashi OHLC candles are computed once chronologically without double-pass filtering.

### 2.5. Mode, Filter & Divergence Classification Matrices

#### Display Mode & Divergence Filter Comparison

| Mode / Enum | Option | Behavior & Buffer / Plot State |
| :--- | :--- | :--- |
| **`ENUM_DISPLAY_MODE`** | `DISPLAY_RSI_ONLY` | Plot 0 (`DRAW_LINE`) active; Plots 1–3 set to `DRAW_NONE` (buffers still computed). |
| **`ENUM_DISPLAY_MODE`** | `DISPLAY_RSI_AND_MA` | Plots 0 & 1 (`DRAW_LINE`) active; Bollinger Bands hidden (`DRAW_NONE`). |
| **`ENUM_DISPLAY_MODE`** | `DISPLAY_RSI_AND_BANDS` | All 4 plots (`RSI`, `Signal MA`, `Upper Band`, `Lower Band`) rendered. |
| **`ENUM_DIV_FILTER_MODE`** | `DIV_FILTER_REGULAR_ONLY` | Emits only reversal divergences (`DIV_REGULAR_BULLISH`, `DIV_REGULAR_BEARISH`). |
| **`ENUM_DIV_FILTER_MODE`** | `DIV_FILTER_HIDDEN_ONLY` | Emits only trend-continuation divergences (`DIV_HIDDEN_BULLISH`, `DIV_HIDDEN_BEARISH`). |
| **`ENUM_DIV_FILTER_MODE`** | `DIV_FILTER_BOTH` | Scans and plots both regular and hidden divergences concurrently. |

#### Supported Signal MA Algorithms (`ENUM_MA_TYPE`)

| Enum Identifier | Algorithm | Typical Use Case on RSI |
| :--- | :--- | :--- |
| `SMA` | Simple Moving Average | Classic baseline & Bollinger Band midpoint |
| `EMA` | Exponential Moving Average | Faster response to recent momentum shifts |
| `SMMA` | Smoothed Moving Average | Heavy noise filtering in choppy markets |
| `LWMA` | Linear Weighted Moving Average | Linear recency bias without exponential overshoot |
| `TMA` | Triangular Moving Average | Double-smoothed cycle baseline |
| `DEMA` | Double Exponential Moving Average | Low-lag signal crossovers |
| `TEMA` | Triple Exponential Moving Average | Ultra-responsive signal crossovers |
| `VWMA` | Volume-Weighted Moving Average | Unit-weight fallback (`1.0`) on array-based RSI series |
| `HMA` | Hull Moving Average | Minimal-lag trend confirmation on RSI slope |

#### Mathematical Divergence Classification

Evaluated between consecutive confirmed pivot pairs $(P_1, O_1)$ and $(P_2, O_2)$, where index $1$ is historical and index $2$ is newly confirmed:

| Regime | Market Context | Price Structural Action | Oscillator Action | Trading Bias |
| :--- | :---: | :---: | :---: | :--- |
| **Regular Bullish** | Reversal | Lower Low: $P_2 < P_1$ | Higher Low: $O_2 > O_1$ | Long (Exhaustion) |
| **Regular Bearish** | Reversal | Higher High: $P_2 > P_1$ | Lower High: $O_2 < O_1$ | Short (Exhaustion) |
| **Hidden Bullish** | Continuation | Higher Low: $P_2 > P_1$ | Lower Low: $O_2 < O_1$ | Long (Trend Pullback) |
| **Hidden Bearish** | Continuation | Lower High: $P_2 < P_1$ | Higher High: $O_2 > O_1$ | Short (Trend Pullback) |

---

## 3. Strict Non-Repainting Divergence Mechanics

Standard divergence indicators often evaluate the currently forming bar (`rates_total - 1`), causing lines to appear and vanish intrabar. **RSI Pro (`Divergence_Engine.mqh v2.01`) enforces strict closed-bar immutability**:

```text
                  PIVOT FORMATION TIMELINE (Non-Repainting)
  Bar:       p - L        p (Pivot Peak)        p + R (Confirmation Bar)
               │                 │                        │
  Oscillator:  ▲                 ▲                        ▲
             Lower             PEAK                     Lower
                                 └────── R Bars ──────────┘
                                      (Right Filter)
```

1. **Strictly Closed-Bar Limit:** `ProcessBar()` enforces `closed_limit = rates_total - 2` and skips any `current_bar > closed_limit` or `current_bar <= m_last_processed_bar`. Live forming bars are never scanned for pivots.
2. **Asymmetric Plateau-Safe Fractal Confirmation:** A candidate pivot at $p = \text{current\_bar} - R$ (`InpPivotRightBars`) must have valid non-`EMPTY_VALUE` neighbors across $L$ (`InpPivotLeftBars`) bars to the left and $R$ bars to the right:
   - **High Pivot:** strictly greater than left neighbors ($\text{osc}[p - i] < \text{osc}[p]$) and greater than or equal to right neighbors ($\text{osc}[p + i] \le \text{osc}[p]$), preventing duplicate detections across flat plateaus while confirming peak formation.
   - **Low Pivot:** strictly lower than left neighbors ($\text{osc}[p - i] > \text{osc}[p]$) and less than or equal to right neighbors ($\text{osc}[p + i] \ge \text{osc}[p]$).
3. **Duplicate Pivot Protection:** `m_last_processed_bar` and monotonic index checks (`last.bar_index < p_bar`) guarantee each pivot is registered at most once, even across multi-tick updates.
4. **Distance Window Filtering:** Consecutive pivots of the same polarity are paired only when:
   $$\text{InpMinDistance} \le (p_2 - p_1) \le \text{InpMaxDistance}$$
5. **In-Place Dual Geometric Projection:**
   - **Subwindow Projection:** Draws `OBJ_TREND` (`Osc_<Type>_<Timestamp>`) across the oscillator values inside the exact subwindow resolved via `GetSubwindow()`.
   - **Main Chart Projection:** Draws `OBJ_TREND` (`Price_<Type>_<Timestamp>`) across candle `High`/`Low` prices in window `0`.
   - Objects are created once and updated via `ObjectMove()` if re-evaluated; `ChartRedraw(0)` is triggered only when at least one divergence line was actually drawn (`drew_any == true`).

---

## 4. Multi-Timeframe (MTF) Fast-Path & Multi-Instance Isolation Protocol

### 4.1. Two-Pointer MTF Fast-Path Engine

When `InpTimeframe > Period()`, `RSI_Pro.mq5` switches automatically to the MTF Fast-Path mode (setting a lower timeframe than the chart's period is rejected in `OnInit()` with `INIT_PARAMETERS_INCORRECT`):

```text
  HTF Domain (e.g. H1)
  [ HTF Bar 0 ]────────────────────────>[ HTF Bar 1 ]────────────────────────>[ HTF Forming ]
        │                                     │                                     │
        ▼ (Chronological 2-Pointer Projection)▼                                     ▼
  LTF Domain (e.g. M5)
  [m5][m5][m5][m5][m5][m5][m5][m5][m5][m5][m5][m5][m5][m5][m5][m5][m5][m5][m5][m5][m5][m5][m5]
  └───────────────────┘ └───────────────────┘ └───────────────────┘ └───────────────────────┘
     Flat Step 0           Flat Step 1           Flat Step 2           Forming Block (Live)
```

1. **Timer-Driven Background Synchronization:** `OnTimer()` executes at a 1-second interval and delegates strictly to `CDataSync::OnTimerUpdate(_Symbol, g_calc_timeframe, required_bars, g_data_synced)` without blocking polling loops.
2. **Atomic Bulk HTF Sync (`htf_updated || prev_calculated == 0`):** Reads up to `MathMin(htf_bars, 3000)` HTF bars in a single `CopyRates()` call into pre-reserved chronological caches (`2048` capacity reserve). Computes HTF RSI, Signal MA, Bands, and runs divergence detection directly on the HTF series (`h_time`, `h_high`, `h_low`, `h_rsi`).
3. **Two-Pointer Chronological Sweep ($O(N)$ Projection):** Maps HTF results onto LTF chart bars in a single forward pass with zero `iBarShift()` calls. Bars predating `h_time[0]` are assigned `EMPTY_VALUE`.
4. **Live-Tick RAM Mocking (`Mode 2B`):** On intra-bar ticks, only the forming HTF bar (`CopyRates(..., 0, 1, htf_rate)`) is refreshed at `live_idx = g_htf_count - 1`. An $O(\log N)$ `ArrayBsearch(time, htf_time_current)` snaps directly to the first LTF bar of the forming HTF block and updates only the live block.

### 4.2. Multi-Instance Isolation & Subwindow Auto-Location

When running multiple instances of `RSI_Pro` (for example, `RSI(14)` with Regular divergences in Subwindow 1 and `RSI(14)` with Hidden divergences in Subwindow 2, or alongside other divergence oscillators):

1. **Unique Instance Namespace (`InpInstanceID`):** Both the chart object prefix and the indicator shortname incorporate `InpInstanceID`:
   - `g_prefix`: `RSIDiv_<ChartID>_<CalcTimeframe>_<InpPeriodRSI>_<InpInstanceID>_`
   - `g_indicator_shortname`: `RSI Pro[ HA][ [<TF>]](<Period>)[ #<InpInstanceID>]`
   - Assigning a distinct `InpInstanceID` (e.g., `1`, `2`, `3`) to each instance guarantees that modifying inputs or removing one instance (`ObjectsDeleteAll(0, g_prefix)`) never erases or overwrites another instance's divergence lines.
2. **Exact Subwindow Resolution (`GetSubwindow()`):** Uses zero-parameter `ChartWindowFind()` first—which natively returns the exact subwindow index of the calling indicator instance regardless of duplicate shortnames—falling back to `ChartWindowFind(0, g_indicator_shortname)` only if needed.

---

## 5. Parameters Reference

### === Timeframe Settings ===

- **`InpTimeframe`** (*default: `PERIOD_CURRENT`*): Calculation timeframe. Use `PERIOD_CURRENT` for native single-timeframe O(1) calculation, or select any higher timeframe (`>= Period()`).
- **`InpInstanceID`** (*default: `1`*): Unique integer identifier for multi-instance isolation. Must be set to distinct values (e.g., `1`, `2`) when attaching multiple `RSI_Pro` instances with the same timeframe and RSI period onto the same chart.

### === RSI Core Settings ===

- **`InpPeriodRSI`** (*default: `14`*, *min: `1`*): Wilder lookback smoothing period ($P$).
- **`InpSourcePrice`** (*default: `PRICE_CLOSE_STD`*): Applied price source (`ENUM_APPLIED_PRICE_HA_ALL`). Supports all 7 Standard prices (`PRICE_CLOSE_STD` through `PRICE_WEIGHTED_STD`) and all 7 Heikin Ashi prices (`PRICE_HA_CLOSE` through `PRICE_HA_WEIGHTED`).

### === Overlay & Volatility Settings ===

- **`InpDisplayMode`** (*default: `DISPLAY_RSI_AND_BANDS`*): Controls plot visibility (`DISPLAY_RSI_ONLY`, `DISPLAY_RSI_AND_MA`, `DISPLAY_RSI_AND_BANDS`).
- **`InpPeriodMA`** (*default: `20`*, *min: `1`*): Smoothing period for the Signal MA and Bollinger Dispersion Bands.
- **`InpMethodMA`** (*default: `SMA`*): Signal MA algorithm (`SMA`, `EMA`, `SMMA`, `LWMA`, `TMA`, `DEMA`, `TEMA`, `VWMA`, `HMA`).
- **`InpBandsDev`** (*default: `2.0`*, *must be `> 0.0`*): Standard deviation multiplier ($D$) for Upper and Lower Bands.

### === Divergence Engine Settings ===

- **`InpEnableDivergence`** (*default: `true`*): Master toggle for the divergence scanner.
- **`InpDivMode`** (*default: `DIV_FILTER_BOTH`*): Filter mode (`DIV_FILTER_REGULAR_ONLY`, `DIV_FILTER_HIDDEN_ONLY`, `DIV_FILTER_BOTH`).
- **`InpPivotLeftBars`** (*default: `3`*, *min: `1`*): Left confirmation bars ($L$) required for an oscillator pivot.
- **`InpPivotRightBars`** (*default: `2`*, *min: `1`*): Right confirmation bars ($R$) required before non-repainting pivot registration.
- **`InpMinDistance`** (*default: `5`*, *min: `2`*): Minimum bar separation between paired pivots.
- **`InpMaxDistance`** (*default: `60`*, *must be `> InpMinDistance`*): Maximum lookback separation between paired pivots.
- **`InpDrawSubwindowLines`** (*default: `true`*): Enables drawing divergence trendlines inside the RSI subwindow.
- **`InpDrawMainChartLines`** (*default: `true`*): Enables drawing corresponding divergence trendlines on the main price chart.

### === Divergence Visual Settings ===

- **`InpColorRegBull`** (*default: `clrDeepSkyBlue`*): Regular Bullish divergence line color.
- **`InpColorRegBear`** (*default: `clrCrimson`*): Regular Bearish divergence line color.
- **`InpColorHidBull`** (*default: `clrDodgerBlue`*): Hidden Bullish divergence line color.
- **`InpColorHidBear`** (*default: `clrOrangeRed`*): Hidden Bearish divergence line color.
- **`InpDivLineWidth`** (*default: `1`*): Line width for divergence trendlines.
- **`InpDivLineStyle`** (*default: `STYLE_SOLID`*): Line style for divergence trendlines.

### === Visual Settings (Core Lines) ===

- **`InpColorRSI`** (*default: `clrDodgerBlue`*): RSI line color.
- **`InpStyleRSI`** (*default: `STYLE_SOLID`*): RSI line style.
- **`InpWidthRSI`** (*default: `1`*): RSI line width.
- **`InpColorMA`** (*default: `clrOrangeRed`*): Signal MA line color.
- **`InpStyleMA`** (*default: `STYLE_DOT`*): Signal MA line style.
- **`InpWidthMA`** (*default: `1`*): Signal MA line width.
- **`InpColorBandsUpper`** (*default: `clrGray`*): Upper Bollinger Band color.
- **`InpColorBandsLower`** (*default: `clrGray`*): Lower Bollinger Band color.
- **`InpStyleBands`** (*default: `STYLE_DOT`*): Bollinger Bands line style.
- **`InpWidthBands`** (*default: `1`*): Bollinger Bands line width.

---

## 6. Quantitative Trading Playbooks

```text
┌────────────────────────────────────────────────────────────────────────┐
│                        RSI PRO TRADING PLAYBOOKS                       │
├────────────────────────────────────────────────────────────────────────┤
│ 1. Volatility Squeeze Breakout: RSI pinching inside narrow Bollinger   │
│                                 Bands followed by decisive expansion.  │
│ 2. Regular Reversal Divergence: Price Lower Low + RSI Higher Low       │
│                                 near oversold (< 30) -> Long trigger.  │
│ 3. Hidden Trend Continuation:   Price Higher Low + RSI Lower Low       │
│                                 during an established bull markup.     │
│ 4. MTF Macro Step Alignment:    Permit M5 longs only when H1 RSI is    │
│                                 holding above the 50.0 equilibrium.    │
└────────────────────────────────────────────────────────────────────────┘
```

### 6.1. Playbook 1: Volatility Squeeze & Dynamic Band Expansion

- **Market Context:** Consolidation phase where momentum volatility contracts.
- **Setup:** Upper and Lower Bollinger Bands pinch tightly around the Signal MA.
- **Trigger:** RSI closes decisively outside the envelope:
  - **Bullish Expansion:** RSI breaks above `Upper Band` while `Upper Band > 50.0`.
  - **Bearish Expansion:** RSI breaks below `Lower Band` while `Lower Band < 50.0`.

### 6.2. Playbook 2: Regular Divergence Exhaustion Reversal

- **Market Context:** Mature directional move showing weakening momentum.
- **Setup:** Price prints a Lower Low (LL) while confirmed RSI prints a Higher Low (HL) near or below `30.0` (bullish), or Price prints a Higher High (HH) with RSI Lower High (LH) near or above `70.0` (bearish).
- **Execution:** Wait for the right-bar confirmation (`p + InpPivotRightBars` closed) so the divergence line is permanently committed, then confirm momentum shift via RSI crossing the **Signal MA**.

### 6.3. Playbook 3: Hidden Divergence Trend Continuation

- **Market Context:** Established higher-timeframe trend undergoing a counter-trend pullback.
- **Setup:** In an uptrend, price forms a Higher Low (HL) while RSI retraces deeply to form a Lower Low (LL).
- **Execution:** Enter in the direction of the dominant trend once RSI hooks back upward above its Signal MA, using a protective stop below the structural swing low.

### 6.4. Playbook 4: Multi-Timeframe Macro Alignment Filter

- Attach an **H1 `RSI_Pro`** onto an **M5 execution chart** (e.g., with `InpInstanceID = 2` if an M5 `RSI_Pro` with `InpInstanceID = 1` is already loaded).
- **Quantitative Execution Rule:**
  $$\text{BufferRSI}_{\text{H1}} > 50.0 \implies \text{Long Regime Bias Only}$$
  $$\text{BufferRSI}_{\text{H1}} < 50.0 \implies \text{Short Regime Bias Only}$$

### Risk & Validation Disclaimer

This indicator and its playbooks implement deterministic signal-processing and geometric pattern logic only. They do **not** guarantee profitability or risk-free trading. All strategies derived from `RSI_Pro` require rigorous historical backtesting, walk-forward / out-of-sample validation across target instruments, and explicit position sizing and stop-loss risk controls before live deployment. Past backtest performance does not guarantee future results.

---

## 7. Indicator Buffer Map, Object Namespace & Developer API

### Output Buffer Indexing

All 4 buffers are bound as `INDICATOR_DATA` in chronological ordering (`ArraySetAsSeries = false`), where index `rates_total - 1` represents the currently forming bar and `rates_total - 2` is the latest finalized closed bar. Empty/warmup cells use `EMPTY_VALUE`.

| Buffer Index | Identifier | Type | Display Mode Dependency | Description |
| :---: | :--- | :--- | :--- | :--- |
| **0** | `BufferRSI` | `INDICATOR_DATA` | Always Active | Relative Strength Index (`0.0` to `100.0`) |
| **1** | `BufferSignalMA` | `INDICATOR_DATA` | Computed always; plotted in Modes 1 & 2 | Signal Moving Average |
| **2** | `BufferUpperBand` | `INDICATOR_DATA` | Computed always; plotted in Mode 2 | Upper Bollinger Dispersion Band |
| **3** | `BufferLowerBand` | `INDICATOR_DATA` | Computed always; plotted in Mode 2 | Lower Bollinger Dispersion Band |

### Chart Object Namespace (`g_prefix`)

- **Prefix Format:** `RSIDiv_<ChartID>_<CalcTimeframe>_<InpPeriodRSI>_<InpInstanceID>_`
- **Subwindow Lines:** `<g_prefix>Osc_<RegBull|RegBear|HidBull|HidBear>_<PivotUnixTime>`
- **Main Chart Lines:** `<g_prefix>Price_<RegBull|RegBear|HidBull|HidBear>_<PivotUnixTime>`
- On `OnDeinit()`, `ObjectsDeleteAll(0, g_prefix)` removes strictly the objects owned by that exact instance.

### Expert Advisor / Scanner Integration (`iCustom`)

Notice that **`InpInstanceID` is the 2nd input parameter** immediately after `InpTimeframe`. Always supply it when invoking `iCustom()`:

```mql5
//--- Create handle for Native or MTF RSI Pro (v6.21)
int handle = iCustom(_Symbol, _Period, "RSI_Pro",
                     PERIOD_CURRENT,         // 1. InpTimeframe
                     1,                      // 2. InpInstanceID
                     14,                     // 3. InpPeriodRSI
                     PRICE_CLOSE_STD,        // 4. InpSourcePrice
                     DISPLAY_RSI_AND_BANDS,  // 5. InpDisplayMode
                     20,                     // 6. InpPeriodMA
                     SMA,                    // 7. InpMethodMA (ENUM_MA_TYPE)
                     2.0                     // 8. InpBandsDev
                     // Remaining divergence & visual inputs use defaults
                    );

if(handle == INVALID_HANDLE)
  {
   Print("Critical Error: Failed to create RSI_Pro handle.");
   return;
  }

//--- Verify readiness & read the latest finalized (closed bar: shift 1) values
if(BarsCalculated(handle) < 50)
   return;

double rsi_val[], signal_val[], upper_band[], lower_band[];
ArraySetAsSeries(rsi_val,    true);
ArraySetAsSeries(signal_val, true);
ArraySetAsSeries(upper_band, true);
ArraySetAsSeries(lower_band, true);

if(CopyBuffer(handle, 0, 1, 1, rsi_val)    == 1 &&
   CopyBuffer(handle, 1, 1, 1, signal_val) == 1 &&
   CopyBuffer(handle, 2, 1, 1, upper_band) == 1 &&
   CopyBuffer(handle, 3, 1, 1, lower_band) == 1)
  {
   double rsi    = rsi_val[0];
   double signal = signal_val[0];
   double upper  = upper_band[0];
   double lower  = lower_band[0];

   if(rsi != EMPTY_VALUE && upper != EMPTY_VALUE && signal != EMPTY_VALUE)
     {
      // Example Signal: Bullish Volatility Breakout on Closed Bar
      if(rsi > upper && rsi > signal)
        {
         // Route validated signal to EA execution layer (with Stop Loss & risk checks)
        }
     }
  }
```
