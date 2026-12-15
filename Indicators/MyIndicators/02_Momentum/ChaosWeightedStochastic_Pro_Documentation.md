# Chaos Weighted Stochastic Pro (v2.00)

## Institutional Fractal-Adaptive Stochastic Oscillator, Modular %D Smoothing & Non-Repainting Divergence Suite

**Enterprise Apex Edition — Zero-Heap, Thread-Safe Adaptive DSP Engine for MetaTrader 5*

---

## 1. Executive Summary & Architecture Overview

**Chaos Weighted Stochastic Pro (v2.00)** is a quantitative momentum oscillator for MetaTrader 5 that blends **Fast Stochastic** responsiveness during directional trends with **Slow Stochastic** noise immunity during range-bound chop.

By embedding the **Canonical Sevcik (1998) Fractal Dimension Index (`Fractal_Engine.mqh`)**, the oscillator dynamically modulates the `%K` internal smoothing alpha on every bar. When price action becomes orderly and directional, fractal chaos drops and `%K` tracks raw price extremes rapidly; when price becomes erratic and mean-reverting, fractal chaos rises and `%K` automatically dampens whipsaws.

```text
┌───────────────────────────────────────────────────────────────────────────────┐
│            CHAOS WEIGHTED STOCHASTIC PRO 4-TIER ARCHITECTURE                │
├───────────────────────────────────────────────────────────────────────────────┤
│ 1. Fractal_Engine.mqh (v1.00)                  • Canonical Sevcik FDI (1998)  │
│                                                • Normalized Chaos Ratio [0,1] │
│                                                • Precomputed Log Invariants   │
├───────────────────────────────────────────────────────────────────────────────┤
│ 2. ChaosWeightedStochastic_Calculator.mqh(2.10)• Standard / HA OHLC Triplet   │
│                                                • Adaptive Slowing %K EMA      │
│                                                • Lazy VWMA %D Signal Routing  │
├───────────────────────────────────────────────────────────────────────────────┤
│ 3. Divergence_Engine.mqh (v2.01)               • Non-Repainting %K Scanner    │
│                                                • Regular & Hidden Regimes     │
│                                                • Neighbor EMPTY_VALUE Guards  │
├───────────────────────────────────────────────────────────────────────────────┤
│ 4. ChaosWeightedStochastic_Pro.mq5 (v2.00)     • Clean Monochrome 2-Buffer UI │
│                                                • Stack-Embedded Zero-Heap Core│
│                                                • Two-Pointer MTF & InstanceID │
└───────────────────────────────────────────────────────────────────────────────┘
```

### Supporting Core Infrastructure

- **`MovingAverage_Engine.mqh` (`v3.60`):** Modular micro-kernel facade powering the `%D` signal line with 9 validated MA algorithms (`SMA`, `EMA`, `SMMA`, `LWMA`, `TMA`, `DEMA`, `TEMA`, `VWMA`, `HMA`).
- **`HeikinAshi_Tools.mqh` (`v3.10`):** Chronological Heikin Ashi candle synthesizer providing full OHLC candle triplets when `InpCandleSource = CANDLE_HEIKIN_ASHI`.
- **`DataSync_Tools.mqh` (`v1.20`):** Asynchronous higher-timeframe readiness verification (`EnsureHTFDataReady`) and 1-second timer-driven background synchronization (`OnTimerUpdate`).

---

## 2. Mathematical Foundations & DSP Optimizations

```text
           CANDLE SOURCE: Standard OHLC or Synthesized Heikin Ashi Triplet
                                         │
                  ┌──────────────────────┴──────────────────────┐
                  ▼                                             ▼
    Stochastic Lookback (Length K)                 Sevcik FDI Window (Length N)
    H = max(High, K), L = min(Low, K)              Unit-Square Path Length L
                  │                                             │
                  ▼                                             ▼
     %K_raw = clamp((C - L)/(H - L)·100, 0, 100)    Chaos = clamp((D - 1.0)/0.5, 0, 1)
                  │                                             │
                  │                                             ▼
                  │                                α_adj = clamp(α_base·(1-Chaos)^S, 0.005, 1)
                  └──────────────────────┬──────────────────────┘
                                         ▼
                        Adaptive Slowing EMA -> %K Line
                                         │
                                         ▼
                      9-Model Moving Average Engine -> %D Line
```

### 2.1. Raw Stochastic Extremes (`%K_raw`)

Given the selected candle source (`CANDLE_STANDARD` or `CANDLE_HEIKIN_ASHI`) and lookback period $K$ (`InpKPeriod`, minimum `1`), the local price extremes at bar $i$ are:
$$H_i = \max_{0 \le j < K} \text{High}_{i-j}, \quad\quad L_i = \min_{0 \le j < K} \text{Low}_{i-j}, \quad\quad R_i = H_i - L_i$$

To guarantee numerical stability during flat or illiquid bars ($R_i \le 1.0 \times 10^{-9}$), the raw stochastic value preserves the prior valid `%K_raw` (or defaults to `50.0`):
$$\%K_{\text{raw}}(i) = \begin{cases} \max\left(0.0,\; \min\left(100.0,\; \dfrac{\text{Close}_i - L_i}{R_i} \cdot 100.0\right)\right), & \text{if } R_i > 1.0 \times 10^{-9} \\ \%K_{\text{raw}}(i - 1)\;\text{(or } 50.0\text{)}, & \text{otherwise} \end{cases}$$

### 2.2. Canonical Sevcik Fractal Chaos Modulation (`Fractal_Engine.mqh`)

Over a sliding window of length $N$ (`InpDisorderLength`, minimum `5`) on the source `Close` series, the waveform path length $L$ in the unit square $[0, 1] \times [0, 1]$ and Canonical Sevcik Fractal Dimension $D$ are evaluated as:
$$L = \sum_{k=1}^{N-1} \sqrt{\left(\frac{1}{N - 1}\right)^2 + \left(\frac{P_k - P_{k-1}}{P_{\max} - P_{\min}}\right)^2}, \quad\quad D = 1.0 + \frac{\ln(L)}{\ln(2 \cdot (N - 1))}$$
$$\text{Chaos} = \max\left(0.0,\; \min\left(1.0,\; \frac{D - 1.0}{0.5}\right)\right)$$

### 2.3. Adaptive Slowing EMA (`%K`) & `%D` Signal Line

Using the base EMA slowing rate $\alpha_{\text{base}} = \dfrac{2.0}{\text{Slowing} + 1}$ (`InpSlowingPeriod`, minimum `1`) and sensitivity exponent $S$ (`InpSensitivity`), the instantaneous smoothing alpha is:
$$\alpha_{\text{adj}} = \max\left(0.005,\; \min\left(1.0,\; \alpha_{\text{base}} \cdot (1.0 - \text{Chaos})^S\right)\right)$$

- **ALU Power Pruning (`ChaosWeightedStochastic_Calculator.mqh v2.10`):** Eliminates `MathPow()` calls for $S = 1.0$ and $S = 2.0$, and guards general exponents with $(1.0 - \text{Chaos}) > 1.0 \times 10^{-12}$.
- **Adaptive Slowing Filter:**
  $$\%K_i = \%K_{i-1} + \alpha_{\text{adj}} \cdot \left(\%K_{\text{raw}}(i) - \%K_{i-1}\right)$$
- **`%D` Signal Line:** Computed via `CMovingAverageCalculator::CalculateOnArray()` starting at `actual_start`. When `InpDMAType != VWMA`, the engine uses the zero-overhead 5-argument array path without allocating or filling unit-weight volume buffers.

---

## 3. Mode Matrices & Strict Non-Repainting Divergence Mechanics

### 3.1. Candle Source, Divergence Filter & Signal MA Matrices

#### Candle Source Modes (`ENUM_CANDLE_SOURCE`)

| Source Enum | Input OHLC Pipeline | Characteristics |
| :--- | :--- | :--- |
| `CANDLE_STANDARD` | Raw chart `Open`, `High`, `Low`, `Close` | Classic responsiveness to exact wick extremes |
| `CANDLE_HEIKIN_ASHI` | Single-pass synthesized `CHeikinAshi_Calculator` OHLC | Smoothed range boundaries with reduced intrabar noise |

#### Divergence Filter Modes (`ENUM_DIV_FILTER_MODE`)

| Filter Enum | Active Regimes | Use Case |
| :--- | :--- | :--- |
| `DIV_FILTER_REGULAR_ONLY` | Regular Bullish & Regular Bearish | Reversal & exhaustion detection near `80`/`20` extremes |
| `DIV_FILTER_HIDDEN_ONLY` | Hidden Bullish & Hidden Bearish | Trend-continuation pullback timing |
| `DIV_FILTER_BOTH` | All 4 Regimes | Complete structural divergence monitoring on `%K` |

#### Supported `%D` Signal MA Algorithms (`ENUM_MA_TYPE`)

| Enum Identifier | Algorithm | Volume Buffer Allocation |
| :--- | :--- | :--- |
| `SMA` | Simple Moving Average | None (default classic `%D`) |
| `EMA` | Exponential Moving Average | None |
| `SMMA` | Smoothed Moving Average | None |
| `LWMA` | Linear Weighted Moving Average | None |
| `TMA` | Triangular Moving Average | None |
| `DEMA` | Double Exponential Moving Average | None |
| `TEMA` | Triple Exponential Moving Average | None |
| `VWMA` | Volume-Weighted Moving Average | Unit-weight `1.0` array allocated only when selected |
| `HMA` | Hull Moving Average | None |

#### Mathematical Divergence Classification (Evaluated on `%K`)

Evaluated between consecutive confirmed `%K` pivot pairs $(P_1, K_1)$ and $(P_2, K_2)$, where index $1$ is historical and index $2$ is newly confirmed:

| Regime | Market Context | Price Structural Action | `%K` Action | Trading Bias |
| :--- | :---: | :---: | :---: | :--- |
| **Regular Bullish** | Reversal | Lower Low: $P_2 < P_1$ | Higher Low: $K_2 > K_1$ | Long (Exhaustion) |
| **Regular Bearish** | Reversal | Higher High: $P_2 > P_1$ | Lower High: $K_2 < K_1$ | Short (Exhaustion) |
| **Hidden Bullish** | Continuation | Higher Low: $P_2 > P_1$ | Lower Low: $K_2 < K_1$ | Long (Trend Pullback) |
| **Hidden Bearish** | Continuation | Lower High: $P_2 < P_1$ | Higher High: $K_2 > K_1$ | Short (Trend Pullback) |

### 3.2. Non-Repainting Pivot Confirmation (`Divergence_Engine.mqh v2.01`)

```text
                  PIVOT FORMATION TIMELINE (Non-Repainting)
  Bar:       p - L        p (Pivot Peak)        p + R (Confirmation Bar)
               │                 │                        │
  %K Line:     ▲                 ▲                        ▲
             Lower             PEAK                     Lower
                                 └────── R Bars ──────────┘
                                      (Right Filter)
```

1. **Closed-Bar Immutability:** `CDivergenceEngine::ProcessBar()` enforces `closed_limit = rates_total - 2` and tracks `m_last_processed_bar` so forming candles (`rates_total - 1`) are never evaluated and pivots cannot repaint or duplicate.
2. **Asymmetric Plateau-Safe Fractal Radius:** A `%K` pivot at $p = \text{current\_bar} - R$ is confirmed only when all $L$ (`InpPivotLeftBars`) left neighbors and $R$ (`InpPivotRightBars`) right neighbors are non-`EMPTY_VALUE` and satisfy strict left inequality plus non-strict right inequality.
3. **Distance Bounds:** Consecutive pivots of matching polarity are paired only when $\text{InpMinDistance} \le (p_2 - p_1) \le \text{InpMaxDistance}$.
4. **In-Place Dual Rendering:** `DrawDivergenceLine()` creates or updates `OBJ_TREND` lines via `ObjectMove()` across both the Stochastic subwindow (`Osc_`) and the main price chart (`Price_`). `ChartRedraw(0)` runs strictly when `drew_any == true`.

---

## 4. Multi-Timeframe (MTF) Fast-Path & Multi-Instance Isolation Protocol

### 4.1. Two-Pointer MTF Fast-Path Engine

When `InpTimeframe > Period()`, the indicator switches automatically to the synchronized MTF pipeline (selecting a timeframe lower than the current chart period fails in `OnInit()` with `INIT_PARAMETERS_INCORRECT`):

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

1. **Background Sync Daemon:** `OnTimer()` executes every 1 second and delegates to `CDataSync::OnTimerUpdate()`. Transient data gaps return `(prev_calculated > 0) ? prev_calculated : 0` to preserve existing state.
2. **Atomic Bulk HTF Sync (`Mode 2A`):** On startup or HTF bar closure, one `CopyRates()` call synchronizes up to `MathMin(htf_bars, 3000)` HTF bars into pre-reserved chronological caches (`2048` capacity reserve). `%K`, `%D`, and HTF divergences are computed in the HTF domain, then mapped onto LTF bars via an $O(N)$ two-pointer sweep without `iBarShift()`.
3. **Incremental HTF Divergence Tracking:** Tracks `g_first_htf_time` so regular HTF bar closures scan only `MathMax(0, g_htf_count - 2)` instead of deleting and redrawing historical lines.
4. **Live-Tick RAM Mocking (`Mode 2B`):** Intra-bar ticks refresh only the forming HTF candle (`CopyRates(..., 0, 1, htf_rate)`) at `live_idx = g_htf_count - 1` and locate the forming LTF block start with $O(\log N)$ `ArrayBsearch()`.

### 4.2. Multi-Instance Isolation & Subwindow Auto-Location

1. **Deterministic Namespace (`InpInstanceID`):**
   - `g_prefix`: `CWSTOCH_<ChartID>_<CalcTimeframe>_<InpKPeriod>_<InpSlowingPeriod>_<InpDisorderLength>_<InpInstanceID>_`
   - `g_indicator_shortname`: `Chaos Weighted Stoch[ HA][ [<TF>]](<K>,<Slow>,<D>)[ #<InpInstanceID>]`
   - Using unique `InpInstanceID` values allows running multiple `ChaosWeightedStochastic_Pro` instances (or pairing with `RSI_Pro` / `ChaosWeightedRSI_Pro`) without object collisions.
2. **Exact Subwindow Resolution (`GetSubwindow()`):** Calls zero-parameter `ChartWindowFind()` first, falling back to `ChartWindowFind(0, g_indicator_shortname)`. If binding is temporarily pending (`subwin <= 0`), `g_divergences_ready` remains `false` and automatically retries on the next tick.

---

## 5. Parameters Reference

### === Timeframe Settings ===

- **`InpTimeframe`** (*default: `PERIOD_CURRENT`*): Calculation timeframe (`PERIOD_CURRENT` or any timeframe `>= Period()`).
- **`InpInstanceID`** (*default: `1`*, *min: `1`*): Unique instance ID for chart object and shortname isolation.

### === Stochastic & Chaos Settings ===

- **`InpKPeriod`** (*default: `14`*, *min: `1`*): Lookback window ($K$) for raw High/Low range calculation.
- **`InpSlowingPeriod`** (*default: `3`*, *min: `1`*): Base slowing period defining $\alpha_{\text{base}} = 2 / (\text{Slowing} + 1)$.
- **`InpDPeriod`** (*default: `3`*, *min: `1`*): Smoothing period for the `%D` signal line.
- **`InpDMAType`** (*default: `SMA`*): Moving average algorithm for `%D` (`SMA`, `EMA`, `SMMA`, `LWMA`, `TMA`, `DEMA`, `TEMA`, `VWMA`, `HMA`).
- **`InpDisorderLength`** (*default: `20`*, *min: `5`*): Lookback window ($N$) for the Sevcik Fractal Dimension calculation.
- **`InpSensitivity`** (*default: `1.0`*, *must be `> 0.0`*): Exponential sensitivity ($S$) controlling how strongly chaos dampens `%K` slowing.
- **`InpCandleSource`** (*default: `CANDLE_STANDARD`*): OHLC source (`CANDLE_STANDARD` or `CANDLE_HEIKIN_ASHI`).
- **`InpHistoryBars`** (*default: `1000`*, *min: `0`*): Maximum historical bars calculated on initial load (`0` = full chart history). Earlier bars are assigned `EMPTY_VALUE`.

### === %D Signal Line Settings & Visuals ===

- **`InpShowSignal`** (*default: `true`*): Displays or hides the `%D` Signal Line (Plot `1` / Buffer `1`).
- **`InpColorD`** (*default: `clrMagenta`*): `%D` line color.
- **`InpStyleD`** (*default: `STYLE_SOLID`*): `%D` line style.
- **`InpWidthD`** (*default: `2`*): `%D` line thickness.

### === Divergence Engine Settings ===

- **`InpEnableDivergence`** (*default: `true`*): Master toggle for the closed-bar divergence scanner on `%K`.
- **`InpDivMode`** (*default: `DIV_FILTER_BOTH`*): Regime filter (`DIV_FILTER_REGULAR_ONLY`, `DIV_FILTER_HIDDEN_ONLY`, `DIV_FILTER_BOTH`).
- **`InpPivotLeftBars`** (*default: `5`*, *min: `1`*): Left confirmation bars ($L$) required for a `%K` pivot.
- **`InpPivotRightBars`** (*default: `3`*, *min: `1`*): Right confirmation bars ($R$) required before non-repainting registration.
- **`InpMinDistance`** (*default: `5`*, *min: `2`*): Minimum bar separation between paired pivots.
- **`InpMaxDistance`** (*default: `120`*, *must be `> InpMinDistance`*): Maximum bar separation between paired pivots.
- **`InpDrawSubwindowLines`** (*default: `true`*): Draws divergence trendlines across `%K` pivots in the indicator subwindow.
- **`InpDrawMainChartLines`** (*default: `true`*): Draws corresponding divergence trendlines across candle `High`/`Low` prices on the main chart.

### === Divergence Visual Settings ===

- **`InpColorRegBull`** (*default: `clrMediumSeaGreen`*): Regular Bullish divergence line color.
- **`InpColorRegBear`** (*default: `clrCrimson`*): Regular Bearish divergence line color.
- **`InpColorHidBull`** (*default: `clrDodgerBlue`*): Hidden Bullish divergence line color.
- **`InpColorHidBear`** (*default: `clrOrangeRed`*): Hidden Bearish divergence line color.
- **`InpDivLineWidth`** (*default: `1`*): Divergence trendline width.
- **`InpDivLineStyle`** (*default: `STYLE_DOT`*): Divergence trendline style.

### === Visual Settings (Core %K Line) ===

- **`InpColorK`** (*default: `clrDodgerBlue`*): Monochrome `%K` line color.
- **`InpStyleK`** (*default: `STYLE_SOLID`*): `%K` line style.
- **`InpWidthK`** (*default: `2`*): `%K` line thickness.

---

## 6. Quantitative Trading Playbooks

```text
┌────────────────────────────────────────────────────────────────────────┐
│            CHAOS WEIGHTED STOCHASTIC PRO TRADING PLAYBOOKS             │
├────────────────────────────────────────────────────────────────────────┤
│ 1. Adaptive %K/%D Crossovers:  Trade %K crossing %D out of 20/80 zones │
│                                with reduced false signals in chop.     │
│ 2. Range-Breakout Thrust:      When Chaos drops, %K accelerates from   │
│                                mid-range (50.0) into 80/20 momentum.   │
│ 3. Dual-Chart Divergences:     Regular (reversals at 80/20) and Hidden │
│                                (pullback continuations) on %K.         │
│ 4. MTF Momentum Alignment:     Require HTF %K > %D (or > 50) before    │
│                                executing LTF entry triggers.           │
└────────────────────────────────────────────────────────────────────────┘
```

### 6.1. Playbook 1: Noise-Dampened `%K` / `%D` Crossovers

- **Market Context:** Mean-reverting swings or post-pullback trend resumption.
- **Setup:** `%K` dips below `20.0` (oversold) or rises above `80.0` (overbought).
- **Execution:** Enter on a closed-bar `%K` crossing above `%D` (`BufferK[1] > BufferD[1]` after `BufferK[2] <= BufferD[2]`) while `%K` exits the `20.0` level upward (or vice versa below `80.0`). Because high-chaos chop suppresses $\alpha_{\text{adj}}$, minor single-bar noise spikes rarely trigger premature crosses.

### 6.2. Playbook 2: Trend-Resumption Thrust via `50.0` Equilibrium

- **Setup:** During tight consolidation, `%K` remains muted near `50.0`.
- **Trigger:** As price breaks out cleanly, fractal dimension falls toward `1.0`, accelerating $\alpha_{\text{adj}}$ toward $\alpha_{\text{base}}$ and driving a sharp `%K` cross above `50.0` with expanding `%K - %D` separation.

### 6.3. Playbook 3: Non-Repainting `%K` Divergences

- **Reversal (`DIV_FILTER_REGULAR_ONLY` or `BOTH`):** Look for Regular Bullish divergences where price prints a Lower Low while confirmed `%K` prints a Higher Low near `20.0` (or Regular Bearish near `80.0`). Wait for right-bar confirmation (`p + InpPivotRightBars` closed) and confirm with `%K` crossing `%D`.
- **Continuation (`DIV_FILTER_HIDDEN_ONLY` or `BOTH`):** Use Hidden divergences during established trends to identify deep stochastic resets (`%K` lower low against price higher low) that signal pullback completion.

### 6.4. Playbook 4: Multi-Timeframe Stochastic Bias Gate

- Attach an **H1 `ChaosWeightedStochastic_Pro`** (`InpTimeframe = PERIOD_H1`, `InpInstanceID = 2`) to an **M15** chart.
- Restrict long entries to regimes where $\text{BufferK}_{\text{H1}} > \text{BufferD}_{\text{H1}}$ and $\text{BufferK}_{\text{H1}} > 50.0$ (mirrored below `50.0` for shorts).

### Risk & Validation Disclaimer

This indicator and its playbooks implement deterministic signal-processing and geometric rules only. They do **not** guarantee profitability or risk-free trading. Any strategy built around `ChaosWeightedStochastic_Pro` must undergo rigorous historical backtesting, walk-forward / out-of-sample validation on target instruments, and strict stop-loss and position-sizing risk controls before live deployment. Past backtest performance does not guarantee future results.

---

## 7. Indicator Buffer Map, Chart Object Namespace & Developer API

### Output Buffer Indexing

Both buffers use chronological indexing (`ArraySetAsSeries = false`), where `rates_total - 1` is the currently forming bar and `rates_total - 2` is the latest closed bar. Warmup/disabled cells contain `EMPTY_VALUE`.

| Buffer Index | Identifier | Buffer Type | Plot Mapping | Description |
| :---: | :--- | :--- | :--- | :--- |
| **0** | `BufferK` | `INDICATOR_DATA` | Plot `0` (`DRAW_LINE`) | Chaos-Weighted `%K` oscillator (`0.0` to `100.0`) |
| **1** | `BufferD` | `INDICATOR_DATA` | Plot `1` (`DRAW_LINE` / `DRAW_NONE`) | `%D` Signal MA (`EMPTY_VALUE` when `InpShowSignal == false`) |

### Chart Object Namespace (`g_prefix`)

- **Prefix Format:** `CWSTOCH_<ChartID>_<CalcTimeframe>_<InpKPeriod>_<InpSlowingPeriod>_<InpDisorderLength>_<InpInstanceID>_`
- **Subwindow Lines:** `<g_prefix>Osc_<RegBull|RegBear|HidBull|HidBear>_<PivotUnixTime>`
- **Main Chart Lines:** `<g_prefix>Price_<RegBull|RegBear|HidBull|HidBear>_<PivotUnixTime>`
- On `OnDeinit()`, `ObjectsDeleteAll(0, g_prefix)` removes strictly the objects belonging to that indicator instance.

### Expert Advisor / Scanner Integration (`iCustom`)

Notice that **`InpInstanceID` is the 2nd input parameter** immediately after `InpTimeframe`, and `Buffer 0` (`%K`) and `Buffer 1` (`%D`) are directly adjacent:

```mql5
//--- Create handle for ChaosWeightedStochastic_Pro (v2.00)
int handle = iCustom(_Symbol, _Period, "ChaosWeightedStochastic_Pro",
                     PERIOD_CURRENT,    // 1.  InpTimeframe
                     1,                 // 2.  InpInstanceID
                     14,                // 3.  InpKPeriod
                     3,                 // 4.  InpSlowingPeriod
                     3,                 // 5.  InpDPeriod
                     SMA,               // 6.  InpDMAType (ENUM_MA_TYPE)
                     20,                // 7.  InpDisorderLength
                     1.0,               // 8.  InpSensitivity
                     CANDLE_STANDARD,   // 9.  InpCandleSource (ENUM_CANDLE_SOURCE)
                     1000,              // 10. InpHistoryBars
                     true               // 11. InpShowSignal (must be true to populate Buffer 1)
                     // Remaining visual & divergence inputs use defaults
                    );

if(handle == INVALID_HANDLE)
  {
   Print("Critical Error: Failed to create ChaosWeightedStochastic_Pro handle.");
   return;
  }

//--- Ensure calculated bars are ready
if(BarsCalculated(handle) < 50)
   return;

double k_val[], d_val[];
ArraySetAsSeries(k_val, true);
ArraySetAsSeries(d_val, true);

//--- Read latest two finalized closed bars (shift 1 and 2)
if(CopyBuffer(handle, 0, 1, 2, k_val) == 2 &&
   CopyBuffer(handle, 1, 1, 2, d_val) == 2)
  {
   double k_curr = k_val[0];
   double k_prev = k_val[1];
   double d_curr = d_val[0];
   double d_prev = d_val[1];

   if(k_curr != EMPTY_VALUE && k_prev != EMPTY_VALUE &&
      d_curr != EMPTY_VALUE && d_prev != EMPTY_VALUE)
     {
      // Example Signal: Closed-bar bullish %K / %D crossover from oversold zone
      if(k_prev <= d_prev && k_curr > d_curr && k_prev < 25.0)
        {
         // Forward signal to EA execution layer (with Stop Loss & risk checks)
        }
     }
  }
```
