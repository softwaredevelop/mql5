# Chaos Weighted RSI Pro (v3.10)

## Institutional Fractal-Adaptive Relative Strength Index, Modular Signal Smoothing & Non-Repainting Divergence Suite

**Enterprise Apex Edition — Zero-Heap, Thread-Safe Adaptive DSP Engine for MetaTrader 5*

---

## 1. Executive Summary & Architecture Overview

**Chaos Weighted RSI Pro (v3.10)** is an adaptive momentum oscillator for MetaTrader 5 that modulates RSI smoothing speed in real time using the market's local **Fractal Dimension Index (FDI)** via the Sevcik (1998) waveform length method.

Classical fixed-period RSI responds identically during clean directional impulses and choppy mean-reverting noise, producing frequent false overbought/oversold signals in ranging markets. **Chaos Weighted RSI Pro** measures short-term price disorder on a normalized $[0.0, 1.0]$ scale and dynamically dampens the smoothing factor $\alpha$ whenever fractal chaos rises—freezing noise spikes while preserving responsiveness during structured trends.

```text
┌───────────────────────────────────────────────────────────────────────────────┐
│               CHAOS WEIGHTED RSI PRO 4-TIER COMPONENT ARCHITECTURE            │
├───────────────────────────────────────────────────────────────────────────────┤
│ 1. Fractal_Engine.mqh (v1.00)            • Canonical Sevcik FDI (1998)        │
│                                          • Unit-Square Path Length Kernel     │
│                                          • Precomputed ALU Log Invariants     │
├───────────────────────────────────────────────────────────────────────────────┤
│ 2. ChaosWeightedRSI_Calculator.mqh(v2.40)• Adaptive Alpha Modulation          │
│                                          • Algebraic Zero-Div RSI & 1e-12 Shield│
│                                          • Standard & Single-Pass HA Support  │
├───────────────────────────────────────────────────────────────────────────────┤
│ 3. Divergence_Engine.mqh (v2.01)         • Non-Repainting Closed-Bar Scanner  │
│                                          • Regular & Hidden Regimes           │
│                                          • Neighbor EMPTY_VALUE & Dup Guards  │
├───────────────────────────────────────────────────────────────────────────────┤
│ 4. ChaosWeightedRSI_Pro.mq5 (v3.10)      • Invariant 3-Buffer DRAW_COLOR_LINE │
│                                          • Stack-Embedded Zero-Heap Engines   │
│                                          • Two-Pointer MTF & Instance ID Guard│
└───────────────────────────────────────────────────────────────────────────────┘
```

### Supporting Core Infrastructure

- **`MovingAverage_Engine.mqh` (`v3.60`):** Modular micro-kernel facade powering the optional Signal Line with 9 validated MA algorithms (`SMA`, `EMA`, `SMMA`, `LWMA`, `TMA`, `DEMA`, `TEMA`, `VWMA`, `HMA`).
- **`HeikinAshi_Tools.mqh` (`v3.10`):** Chronological Heikin Ashi candle synthesizer supporting all 7 Standard and 7 Heikin Ashi price sources (`ENUM_APPLIED_PRICE_HA_ALL`).
- **`DataSync_Tools.mqh` (`v1.20`):** Asynchronous higher-timeframe readiness verification (`EnsureHTFDataReady`) and timer-driven synchronization daemon (`OnTimerUpdate`).

---

## 2. Mathematical Foundations & DSP Optimizations

```text
           RAW PRICE SERIES: Standard (7 Modes) or Heikin Ashi (7 Modes)
                                         │
                  ┌──────────────────────┴──────────────────────┐
                  ▼                                             ▼
    Sevcik FDI Window (Length N)                   Bar-to-Bar Delta: Δ = P[i] - P[i-1]
    Unit-Square Path Length L                      Gain = max(Δ, 0), Loss = max(-Δ, 0)
                  │                                             │
                  ▼                                             │
     Chaos = clamp((D - 1.0) / 0.5, 0, 1)                       │
                  │                                             │
                  ▼                                             │
     α_adj = clamp((1/P) · (1 - Chaos)^S, 0.001, 1)             │
                  └──────────────────────┬──────────────────────┘
                                         ▼
                       Adaptive EMA on AvgGain & AvgLoss
                                         │
                                         ▼
                     Algebraic Zero-Division Protected WRSI
                       (100 · AvgGain) / (AvgGain + AvgLoss)
                                         │
                  ┌──────────────────────┴──────────────────────┐
                  ▼                                             ▼
    Invariant DRAW_COLOR_LINE                     Optional 9-Model Signal Line
  (Monochrome or Bull > 50 / Bear <= 50)          (Lazy Volume Routing for VWMA)
```

### 2.1. Canonical Sevcik Fractal Dimension & Chaos Ratio (`Fractal_Engine.mqh`)

Over a sliding lookback window of length $N$ (`InpDisorderLength`, minimum `5`), the price series $P_k$ ($k = 0 \dots N-1$) is projected onto the unit square $[0, 1] \times [0, 1]$:
$$\Delta x = \frac{1}{N - 1}, \quad\quad \Delta y_k = \frac{P_k - P_{k-1}}{P_{\max} - P_{\min}}$$
(If $P_{\max} - P_{\min} \le 1.0 \times 10^{-9}$, the segment is flat and the path length defaults to $L = 1.0$.)

The normalized Euclidean waveform path length $L$ and Canonical Sevcik (1998) Fractal Dimension $D$ are computed as:
$$L = \sum_{k=1}^{N-1} \sqrt{(\Delta x)^2 + (\Delta y_k)^2}, \quad\quad D = 1.0 + \frac{\ln(L)}{\ln(2 \cdot (N - 1))}$$

All invariants ($\Delta x$, $(\Delta x)^2$, and $1 / \ln(2(N-1))$) are precomputed once inside `CFractalEngine::Init()`. The normalized disorder ratio $\text{Chaos} \in [0.0, 1.0]$ is then derived as:
$$\text{Chaos} = \max\left(0.0,\; \min\left(1.0,\; \frac{D - 1.0}{0.5}\right)\right)$$

### 2.2. Adaptive Smoothing Modulation & ALU Power Pruning

Given the base Wilder alpha $\alpha_{\text{base}} = 1 / P$ (`InpRSILength`) and sensitivity exponent $S$ (`InpSensitivity`), the instantaneous smoothing rate $\alpha_{\text{adj}}$ is modulated by market orderliness $(1.0 - \text{Chaos})$:
$$\alpha_{\text{adj}} = \max\left(0.001,\; \min\left(1.0,\; \alpha_{\text{base}} \cdot (1.0 - \text{Chaos})^S\right)\right)$$

- **Low Chaos (Clean Trend, $\text{Chaos} \to 0$):** $\alpha_{\text{adj}} \approx \alpha_{\text{base}}$, allowing the oscillator to track momentum swiftly.
- **High Chaos (Choppy Noise, $\text{Chaos} \to 1$):** $\alpha_{\text{adj}} \to 0.001$, heavily dampening whipsaws.
- **ALU Pruning (`ChaosWeightedRSI_Calculator.mqh v2.40`):** Avoids expensive transcendental `MathPow()` calls for the common cases $S = 1.0$ (direct identity) and $S = 2.0$ (direct squaring), and guards `MathPow` inputs with $(1.0 - \text{Chaos}) > 1.0 \times 10^{-12}$.

### 2.3. Adaptive EMA & Algebraic RSI Zero-Division Guard

For each bar $i \ge \text{actual\_start}$, gains and losses are smoothed recursively using $\alpha_{\text{adj}}$:
$$\text{AvgGain}_i = \text{AvgGain}_{i-1} + \alpha_{\text{adj}} \cdot (\text{Gain}_i - \text{AvgGain}_{i-1})$$
$$\text{AvgLoss}_i = \text{AvgLoss}_{i-1} + \alpha_{\text{adj}} \cdot (\text{Loss}_i - \text{AvgLoss}_{i-1})$$

Instead of evaluating an intermediate $RS = \text{AvgGain} / \text{AvgLoss}$ ratio (which risks division by zero or returning a spurious `100.0` when both gain and loss are zero on flat bars), **v2.40** uses the single-division algebraic identity:
$$\text{WRSI}_i = \begin{cases} \dfrac{100.0 \cdot \text{AvgGain}_i}{\text{AvgGain}_i + \text{AvgLoss}_i}, & \text{if } \text{AvgGain}_i + \text{AvgLoss}_i > 1.0 \times 10^{-12} \\ 50.0, & \text{otherwise} \end{cases}$$

---

## 3. Mode Matrices & Strict Non-Repainting Divergence Mechanics

### 3.1. WRSI Coloring, Divergence & Signal Line Matrices

#### WRSI Coloring Modes (`ENUM_WRSI_COLOR_MODE`)

| Mode | Color Indexes Used | Segment Coloring Rule | Plot–Buffer Layout |
| :--- | :---: | :--- | :--- |
| `WRSI_COLOR_MONOCHROME` | `1` (`InpColorRSI`) | Uniform single color across all bars (`BufferWRSIColor = 0.0`) | Buffers `0` & `1` (`DRAW_COLOR_LINE`) |
| `WRSI_COLOR_BULL_BEAR` | `2` (`InpColorBull`, `InpColorBear`) | `0.0` (Bullish) when `WRSI > 50.0`; `1.0` (Bearish) when `WRSI <= 50.0` | Buffers `0` & `1` (`DRAW_COLOR_LINE`) |

*Architectural Note:* Plot `0` permanently uses `DRAW_COLOR_LINE` regardless of the selected color mode so Plot `1` (`Signal Line`) remains strictly locked to Buffer `2` at all times.

#### Divergence Filter Modes (`ENUM_DIV_FILTER_MODE`)

| Filter Enum | Active Regimes | Use Case |
| :--- | :--- | :--- |
| `DIV_FILTER_REGULAR_ONLY` | Regular Bullish & Regular Bearish | Counter-trend exhaustion & reversal setups |
| `DIV_FILTER_HIDDEN_ONLY` | Hidden Bullish & Hidden Bearish | Pullback entries aligned with macro trend continuation |
| `DIV_FILTER_BOTH` | All 4 Regimes | Comprehensive structural momentum monitoring |

#### Supported Signal MA Algorithms (`ENUM_MA_TYPE`)

| Enum Identifier | Algorithm | Volume Dependency |
| :--- | :--- | :--- |
| `SMA` | Simple Moving Average | None (5-arg array path) |
| `EMA` | Exponential Moving Average | None (5-arg array path) |
| `SMMA` | Smoothed Moving Average | None (5-arg array path) |
| `LWMA` | Linear Weighted Moving Average | None (5-arg array path) |
| `TMA` | Triangular Moving Average | None (5-arg array path) |
| `DEMA` | Double Exponential Moving Average | None (5-arg array path) |
| `TEMA` | Triple Exponential Moving Average | None (5-arg array path) |
| `VWMA` | Volume-Weighted Moving Average | Lazy real/tick volume conversion (6-arg path) |
| `HMA` | Hull Moving Average | None (5-arg array path) |

#### Mathematical Divergence Classification

Evaluated between consecutive confirmed pivot pairs $(P_1, O_1)$ and $(P_2, O_2)$, where index $1$ is the prior pivot and index $2$ is the newly confirmed pivot:

| Regime | Market Context | Price Structural Action | WRSI Action | Trading Bias |
| :--- | :---: | :---: | :---: | :--- |
| **Regular Bullish** | Reversal | Lower Low: $P_2 < P_1$ | Higher Low: $O_2 > O_1$ | Long (Exhaustion) |
| **Regular Bearish** | Reversal | Higher High: $P_2 > P_1$ | Lower High: $O_2 < O_1$ | Short (Exhaustion) |
| **Hidden Bullish** | Continuation | Higher Low: $P_2 > P_1$ | Lower Low: $O_2 < O_1$ | Long (Trend Pullback) |
| **Hidden Bearish** | Continuation | Lower High: $P_2 < P_1$ | Higher High: $O_2 > O_1$ | Short (Trend Pullback) |

### 3.2. Non-Repainting Pivot Confirmation (`Divergence_Engine.mqh v2.01`)

```text
                  PIVOT FORMATION TIMELINE (Non-Repainting)
  Bar:       p - L        p (Pivot Peak)        p + R (Confirmation Bar)
               │                 │                        │
  WRSI:        ▲                 ▲                        ▲
             Lower             PEAK                     Lower
                                 └────── R Bars ──────────┘
                                      (Right Filter)
```

1. **Closed-Bar Immutability:** `CDivergenceEngine::ProcessBar()` enforces `closed_limit = rates_total - 2` and skips any bar already processed (`current_bar <= m_last_processed_bar`). Forming bars (`rates_total - 1`) are never evaluated.
2. **Asymmetric Plateau-Safe Fractal Radius:** A candidate pivot at $p = \text{current\_bar} - R$ is confirmed only when all $L$ (`InpPivotLeftBars`) and $R$ (`InpPivotRightBars`) neighboring WRSI values are non-`EMPTY_VALUE` and satisfy strict left inequality plus non-strict right inequality (preventing duplicate detections on flat plateaus).
3. **Distance Bounds:** Consecutive pivots of matching polarity are paired only if $\text{InpMinDistance} \le (p_2 - p_1) \le \text{InpMaxDistance}$.
4. **Zero-Flicker In-Place Rendering:** `DrawDivergenceLine()` updates existing `OBJ_TREND` objects via `ObjectMove()` rather than deleting and recreating them, and `ChartRedraw(0)` is invoked strictly when `drew_any == true` (zero unnecessary redraws on intra-bar ticks).

---

## 4. Multi-Timeframe (MTF) Fast-Path & Multi-Instance Isolation Protocol

### 4.1. Two-Pointer MTF Fast-Path Engine

Setting `InpTimeframe > Period()` enables the synchronized MTF pipeline (timeframes lower than the current chart period are rejected in `OnInit()` with `INIT_PARAMETERS_INCORRECT`):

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

1. **Timer-Driven Background Synchronization:** `OnTimer()` fires every 1 second and delegates to `CDataSync::OnTimerUpdate()`. During transient history gaps, `OnCalculate()` returns `(prev_calculated > 0) ? prev_calculated : 0` to preserve previously computed bars.
2. **Atomic Bulk HTF Sync (`Mode 2A`):** On cold start or HTF bar closure, a single `CopyRates()` call synchronizes up to `MathMin(htf_bars, 3000)` HTF bars into pre-reserved chronological arrays (`2048` capacity reserve). WRSI, optional Signal MA, and HTF divergences are computed in the HTF domain, then mapped onto LTF bars via a single $O(N)$ two-pointer sweep without `iBarShift()`.
3. **Incremental HTF Divergence Tracking:** Monitors `g_first_htf_time` so normal HTF bar closures scan only the latest closed HTF bars (`g_htf_count - 2`) instead of wiping and redrawing historical lines.
4. **Live-Tick RAM Mocking (`Mode 2B`):** Between HTF bar closes, only the forming HTF candle (`CopyRates(..., 0, 1, htf_rate)`) is updated at `live_idx = g_htf_count - 1`, and an $O(\log N)$ `ArrayBsearch(time, htf_time_current)` snaps directly to the start of the active LTF block.

### 4.2. Multi-Instance Isolation & Subwindow Auto-Location

When attaching multiple instances (e.g., two `ChaosWeightedRSI_Pro` indicators with different settings or alongside `RSI_Pro`):

1. **Deterministic Instance Namespace (`InpInstanceID`):**
   - `g_prefix`: `CWRSI_<ChartID>_<CalcTimeframe>_<InpRSILength>_<InpDisorderLength>_<InpInstanceID>_`
   - `g_indicator_shortname`: `Chaos Weighted RSI[ HA][ [<TF>]](<RSILen>,<DisorderLen>)[ #<InpInstanceID>]`
   - Assigning unique `InpInstanceID` values (`1`, `2`, `3`...) guarantees complete object isolation during parameter edits, timeframe switches, and deinitialization (`ObjectsDeleteAll(0, g_prefix)`).
2. **Exact Subwindow Resolution (`GetSubwindow()`):** Calls zero-parameter `ChartWindowFind()` first to retrieve the calling instance's exact subwindow index, with `ChartWindowFind(0, g_indicator_shortname)` as fallback. If subwindow binding is still pending during a rapid timeframe switch, `g_divergences_ready` stays `false` and automatically retries once the subwindow index resolves (`subwin > 0`).

---

## 5. Parameters Reference

### === Timeframe Settings ===

- **`InpTimeframe`** (*default: `PERIOD_CURRENT`*): Calculation timeframe (`PERIOD_CURRENT` or any timeframe `>= Period()`).
- **`InpInstanceID`** (*default: `1`*, *min: `1`*): Unique instance identifier for isolating chart objects and shortnames across concurrent instances.

### === RSI & Chaos Settings ===

- **`InpRSILength`** (*default: `14`*, *min: `2`*): Base Wilder lookback period ($P$) before chaos dampening.
- **`InpDisorderLength`** (*default: `20`*, *min: `5`*): Lookback window ($N$) for the Sevcik Fractal Dimension Index.
- **`InpSensitivity`** (*default: `1.0`*, *must be `> 0.0`*): Exponential sensitivity ($S$) controlling how aggressively fractal chaos slows the smoothing rate.
- **`InpPriceSource`** (*default: `PRICE_CLOSE_STD`*): Applied price source (`ENUM_APPLIED_PRICE_HA_ALL`), supporting 7 Standard and 7 Heikin Ashi prices (`PRICE_HA_CLOSE` through `PRICE_HA_WEIGHTED`).
- **`InpHistoryBars`** (*default: `1000`*, *min: `0`*): Maximum historical bars to compute on initial load (`0` = full available chart history). Bars prior to the limit are set to `EMPTY_VALUE`.

### === Signal Line Settings & Visuals ===

- **`InpShowSignal`** (*default: `false`*): Toggles visibility and computation of the Signal Moving Average line (Plot `1` / Buffer `2`).
- **`InpSignalPeriod`** (*default: `9`*, *min: `1`*): Smoothing period for the Signal MA.
- **`InpSignalType`** (*default: `EMA`*): Signal MA algorithm (`SMA`, `EMA`, `SMMA`, `LWMA`, `TMA`, `DEMA`, `TEMA`, `VWMA`, `HMA`).
- **`InpColorSignal`** (*default: `clrMagenta`*): Signal line color.
- **`InpStyleSignal`** (*default: `STYLE_SOLID`*): Signal line style.
- **`InpWidthSignal`** (*default: `2`*): Signal line thickness.

### === Divergence Engine Settings ===

- **`InpEnableDivergence`** (*default: `true`*): Master toggle for the closed-bar divergence scanner.
- **`InpDivMode`** (*default: `DIV_FILTER_BOTH`*): Regime filter (`DIV_FILTER_REGULAR_ONLY`, `DIV_FILTER_HIDDEN_ONLY`, `DIV_FILTER_BOTH`).
- **`InpPivotLeftBars`** (*default: `5`*, *min: `1`*): Left confirmation bars ($L$) required for an oscillator pivot.
- **`InpPivotRightBars`** (*default: `3`*, *min: `1`*): Right confirmation bars ($R$) required before non-repainting pivot registration.
- **`InpMinDistance`** (*default: `5`*, *min: `2`*): Minimum bar separation between paired pivots.
- **`InpMaxDistance`** (*default: `120`*, *must be `> InpMinDistance`*): Maximum bar separation between paired pivots.
- **`InpDrawSubwindowLines`** (*default: `true`*): Draws divergence trendlines across WRSI pivots in the indicator subwindow.
- **`InpDrawMainChartLines`** (*default: `true`*): Draws corresponding divergence trendlines across price `High`/`Low` pivots on the main chart.

### === Divergence Visual Settings ===

- **`InpColorRegBull`** (*default: `clrMediumSeaGreen`*): Color for Regular Bullish divergences.
- **`InpColorRegBear`** (*default: `clrCrimson`*): Color for Regular Bearish divergences.
- **`InpColorHidBull`** (*default: `clrDodgerBlue`*): Color for Hidden Bullish divergences.
- **`InpColorHidBear`** (*default: `clrOrangeRed`*): Color for Hidden Bearish divergences.
- **`InpDivLineWidth`** (*default: `1`*): Thickness of divergence trendlines.
- **`InpDivLineStyle`** (*default: `STYLE_DOT`*): Line style of divergence trendlines.

### === Visual Settings (Core WRSI Line) ===

- **`InpColorMode`** (*default: `WRSI_COLOR_MONOCHROME`*): Line coloring mode (`WRSI_COLOR_MONOCHROME` or `WRSI_COLOR_BULL_BEAR`).
- **`InpColorRSI`** (*default: `clrDodgerBlue`*): Line color when `WRSI_COLOR_MONOCHROME` is active.
- **`InpColorBull`** (*default: `clrMediumSeaGreen`*): Line color for `WRSI > 50.0` in `WRSI_COLOR_BULL_BEAR` mode.
- **`InpColorBear`** (*default: `clrCrimson`*): Line color for `WRSI <= 50.0` in `WRSI_COLOR_BULL_BEAR` mode.
- **`InpStyleRSI`** (*default: `STYLE_SOLID`*): WRSI line style.
- **`InpWidthRSI`** (*default: `2`*): WRSI line thickness.

---

## 6. Quantitative Trading Playbooks

```text
┌────────────────────────────────────────────────────────────────────────┐
│                CHAOS WEIGHTED RSI PRO TRADING PLAYBOOKS                │
├────────────────────────────────────────────────────────────────────────┤
│ 1. Chop-Immune Regime Filter:   Dampened WRSI resists 50-cross whipsaws│
│                                 during high-FDI range compressions.    │
│ 2. Signal Line Momentum Cross:  Enter momentum shifts when WRSI crosses│
│                                 its Signal MA with rising orderliness. │
│ 3. Structural Divergences:      Use Regular (exhaustion) at 70/30 or   │
│                                 Hidden (continuation) on trend pullbacks.│
│ 4. MTF Macro Regime Gating:     Filter LTF setups using HTF WRSI > 50  │
│                                 (Bullish) or HTF WRSI <= 50 (Bearish). │
└────────────────────────────────────────────────────────────────────────┘
```

### 6.1. Playbook 1: Chop-Resistant Trend Persistence

- **Market Context:** Transition from noisy consolidation into a directional breakout.
- **Behavior:** During high-chaos sideways chop, $(1 - \text{Chaos})^S$ shrinks $\alpha_{\text{adj}}$, keeping WRSI anchored near equilibrium and avoiding premature `70`/`30` extremes. Once a clean impulse begins, fractal dimension drops toward `1.0`, $\alpha_{\text{adj}}$ expands back toward `1/P`, and WRSI accelerates decisively through `50.0` (visually highlighted when `InpColorMode = WRSI_COLOR_BULL_BEAR`).

### 6.2. Playbook 2: Signal Line Crossover Timing

- **Setup:** Enable `InpShowSignal = true` (e.g., `InpSignalPeriod = 9`, `EMA` or `HMA`).
- **Execution:** Look for WRSI crossing above the Signal Line from oversold territory (`< 30.0`) for long momentum triggers, or crossing below from overbought (`> 70.0`) for short triggers.

### 6.3. Playbook 3: Non-Repainting Dual-Chart Divergence Confirmation

- **Reversal Setup (`DIV_FILTER_REGULAR_ONLY` or `BOTH`):** Wait for bar $p + \text{InpPivotRightBars}$ to close and paint a Regular Bullish or Bearish trendline on both the WRSI subwindow and main price chart; confirm entry with a break of local market structure or Signal Line cross.
- **Continuation Setup (`DIV_FILTER_HIDDEN_ONLY` or `BOTH`):** During an established trend, use Hidden Divergences with higher `InpPivotLeftBars` / `InpPivotRightBars` values (e.g., `10–20` for rare, high-significance swings) to time trend-resumption pullbacks.

### 6.4. Playbook 4: Multi-Timeframe Macro Bias Filter

- Attach an **H1 `ChaosWeightedRSI_Pro`** (`InpTimeframe = PERIOD_H1`, `InpInstanceID = 2`) to an **M5/M15** execution chart.
- Permit long trend-following trades only while $\text{BufferWRSI}_{\text{H1}} > 50.0$, and short trend-following trades only while $\text{BufferWRSI}_{\text{H1}} \le 50.0$.

### Risk & Validation Disclaimer

This indicator and the accompanying playbooks implement deterministic mathematical and geometric calculations only. They do **not** guarantee profitability or risk-free trading. Every trading rule derived from `ChaosWeightedRSI_Pro` requires thorough historical backtesting, out-of-sample / walk-forward validation across target symbols and sessions, and strict stop-loss and position-sizing risk management prior to live capital deployment. Backtest results do not guarantee future performance.

---

## 7. Indicator Buffer Map, Chart Object Namespace & Developer API

### Output Buffer Indexing

All buffers use strict chronological ordering (`ArraySetAsSeries = false`), with the currently forming bar at `rates_total - 1` and the most recent closed bar at `rates_total - 2`.

| Buffer Index | Identifier | Buffer Type | Plot Mapping | Description |
| :---: | :--- | :--- | :--- | :--- |
| **0** | `BufferWRSI` | `INDICATOR_DATA` | Plot `0` (`DRAW_COLOR_LINE`) | Chaos-Weighted RSI value (`0.0` to `100.0`, or `EMPTY_VALUE` before history start) |
| **1** | `BufferWRSIColor` | `INDICATOR_COLOR_INDEX` | Plot `0` Color Index | `0.0` = Monochrome / Bullish (`> 50.0`), `1.0` = Bearish (`<= 50.0`) |
| **2** | `BufferSignal` | `INDICATOR_DATA` | Plot `1` (`DRAW_LINE` / `DRAW_NONE`) | Optional Signal Moving Average (`EMPTY_VALUE` when `InpShowSignal == false`) |

### Chart Object Namespace (`g_prefix`)

- **Prefix Format:** `CWRSI_<ChartID>_<CalcTimeframe>_<InpRSILength>_<InpDisorderLength>_<InpInstanceID>_`
- **Subwindow Lines:** `<g_prefix>Osc_<RegBull|RegBear|HidBull|HidBear>_<PivotUnixTime>`
- **Main Chart Lines:** `<g_prefix>Price_<RegBull|RegBear|HidBull|HidBear>_<PivotUnixTime>`
- On `OnDeinit()`, `ObjectsDeleteAll(0, g_prefix)` deletes only objects owned by that specific indicator instance.

### Expert Advisor / Scanner Integration (`iCustom`)

Note that **`Buffer 1` is reserved for `INDICATOR_COLOR_INDEX`**, so automated EAs must query **`Buffer 0`** for `WRSI` and **`Buffer 2`** for the `Signal Line` (with `InpShowSignal = true`):

```mql5
//--- Create handle for ChaosWeightedRSI_Pro (v3.10)
int handle = iCustom(_Symbol, _Period, "ChaosWeightedRSI_Pro",
                     PERIOD_CURRENT,    // 1. InpTimeframe
                     1,                 // 2. InpInstanceID
                     14,                // 3. InpRSILength
                     20,                // 4. InpDisorderLength
                     1.0,               // 5. InpSensitivity
                     PRICE_CLOSE_STD,   // 6. InpPriceSource
                     1000,              // 7. InpHistoryBars
                     true,              // 8. InpShowSignal (must be true to populate Buffer 2)
                     9,                 // 9. InpSignalPeriod
                     EMA                // 10. InpSignalType (ENUM_MA_TYPE)
                     // Remaining divergence & visual inputs use defaults
                    );

if(handle == INVALID_HANDLE)
  {
   Print("Critical Error: Failed to create ChaosWeightedRSI_Pro handle.");
   return;
  }

//--- Ensure sufficient calculated bars before querying buffers
if(BarsCalculated(handle) < 50)
   return;

double wrsi_val[], signal_val[];
ArraySetAsSeries(wrsi_val,   true);
ArraySetAsSeries(signal_val, true);

//--- Read the latest two closed bars (shift 1 and 2) from Buffer 0 (WRSI) and Buffer 2 (Signal)
if(CopyBuffer(handle, 0, 1, 2, wrsi_val)   == 2 &&
   CopyBuffer(handle, 2, 1, 2, signal_val) == 2)
  {
   double wrsi_curr = wrsi_val[0];
   double wrsi_prev = wrsi_val[1];
   double sig_curr  = signal_val[0];
   double sig_prev  = signal_val[1];

   if(wrsi_curr != EMPTY_VALUE && wrsi_prev != EMPTY_VALUE &&
      sig_curr  != EMPTY_VALUE && sig_prev  != EMPTY_VALUE)
     {
      // Example Signal: Closed-bar bullish crossover above 50.0 regime filter
      if(wrsi_prev <= sig_prev && wrsi_curr > sig_curr && wrsi_curr > 50.0)
        {
         // Forward signal to EA execution module (with Stop Loss & risk checks)
        }
     }
  }
```
