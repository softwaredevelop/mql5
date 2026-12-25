# DMI Stochastic Pro (v4.10)

## Institutional Barbara Star DMI Stochastic Oscillator with Fused DMI, Modular 9-MA Smoothing, Heikin Ashi, MTF Fast-Path & Non-Repainting Divergences

**Enterprise Apex Edition — Zero-Heap State-Safe DSP, Lazy VWMA Routing & Central Divergence Engine for MetaTrader 5*

---

## 1. Executive Summary & Architecture Overview

**DMI Stochastic Pro (v4.10)** implements Barbara Star's DMI Stochastic Oscillator for MetaTrader 5—combining Welles Wilder's Directional Movement (`+DI`, `-DI`) with fast Stochastic `[0, 100]` range normalization, modular multi-algorithm smoothing (`%K` and `%D`), and non-repainting geometric divergence detection (`Divergence_Engine.mqh v2.01`).

Unlike raw directional indicators that drift across arbitrary ranges, **DMI Stochastic Pro** bounds directional spread momentum strictly inside `[0.0, 100.0]`, enabling crisp `10/20/50/80/90` overbought/oversold timing, trend-pullback crossovers, and dual-chart Regular/Hidden divergence tracking on `%K`.

```text
┌──────────────────────────────────────────────────────────────────────────────┐
│                DMI STOCHASTIC PRO (v4.10) 4-TIER ARCHITECTURE                │
├───────────────────────────────────────────────────────────────────────────────┤
│ 1. DMI_Engine.mqh (v1.40)              • Fused +DM, -DM, TR & Wilder RMA     │
│                                        • Standard & Single-Pass HA (_HA)     │
│                                        • 1.0e-12 Epsilon & Clean Warmup      │
├───────────────────────────────────────────────────────────────────────────────┤
│ 2. DMIStochastic_Calculator.mqh (v3.40)• Shared ComputeFastK() Pipeline      │
│                                        • Exact GetDrawBeginK/D (HMA/TEMA)    │
│                                        • Lazy Volume Routing for VWMA Only   │
├───────────────────────────────────────────────────────────────────────────────┤
│ 3. Divergence_Engine.mqh (v2.01)       • Non-Repainting %K Pivot Scanner     │
│                                        • Regular & Hidden + Polarity Shield  │
├───────────────────────────────────────────────────────────────────────────────┤
│ 4. DMIStochastic_Pro.mq5 (v4.10)       • Atomic CopyRates() & 2-Pointer MTF  │
│                                        • InpInstanceID & ChartWindowFind()   │
│                                        • Explicit 5-Level Setup (10..90)     │
└───────────────────────────────────────────────────────────────────────────────┘
```

### Supporting Core Infrastructure

- **`MovingAverage_Engine.mqh` (`v3.60`):** Modular micro-kernel facade powering `%K` and `%D` smoothing across 9 MA algorithms (`SMA`, `EMA`, `SMMA`, `LWMA`, `TMA`, `DEMA`, `TEMA`, `VWMA`, `HMA`).
- **`HeikinAshi_Tools.mqh` (`v3.10`):** Computes smoothed Heikin Ashi OHLC candles in one chronological pass inside `CDMIEngine_HA` when `InpCandleSource = CANDLE_HEIKIN_ASHI`.
- **`DataSync_Tools.mqh` (`v1.20`):** Manages asynchronous higher-timeframe history readiness (`EnsureHTFDataReady`) and 1-second timer-driven synchronization (`OnTimerUpdate`).

---

## 2. Mathematical Foundations & DSP Pipeline

```text
           CANDLE SOURCE: Standard OHLC or Single-Pass Heikin Ashi
                                      │
                                      ▼
           Fused DMI Engine (Period P = InpDMIPeriod) -> +DI[i], -DI[i]
                                      │
                                      ▼
           DMI Oscillator: (+DI - -DI) or (-DI - +DI)  (ENUM_DMI_OSC_TYPE)
                                      │
                                      ▼
           Fast %K Normalization over K_fast (InpFastKPeriod) -> [0.0, 100.0]
                                      │
                                      ▼
           Slow %K Smoothing (InpSlowKPeriod, InpStochMethod) -> BufferK (Plot 0)
                                      │
                  ┌───────────────────┴───────────────────┐
                  ▼                                       ▼
    %D Signal Smoothing -> BufferD (Plot 1)     CDivergenceEngine on %K
  (InpSmoothPeriod, InpSignalMethod)           (Regular & Hidden, Closed-Bar)
```

### 2.1. DMI Oscillator Construction (`DMI_Engine.mqh v1.40`)

Using Welles Wilder's smoothed `+DI` and `-DI` (`0.0` to `100.0`, `EMPTY_VALUE` for `i < P`), the raw directional oscillator is formed according to `InpOscType`:
$$\text{Osc}_i = \begin{cases} (+DI_i) - (-DI_i), & \text{if } \texttt{OSC\_PDI\_MINUS\_NDI} \\ (-DI_i) - (+DI_i), & \text{if } \texttt{OSC\_NDI\_MINUS\_PDI} \end{cases}$$

### 2.2. Fast `%K` Stochastic Range Normalization

Starting at $\text{fast\_k\_start} = P + K_{\text{fast}} - 1$ (`InpDMIPeriod + InpFastKPeriod - 1`), the oscillator is normalized across its trailing $K_{\text{fast}}$ extremes:
$$H_i = \max_{0 \le j < K_{\text{fast}}} \text{Osc}_{i-j}, \qquad L_i = \min_{0 \le j < K_{\text{fast}}} \text{Osc}_{i-j}, \qquad R_i = H_i - L_i$$

$$\text{Fast\%K}_i = \begin{cases} \max\left(0.0,\; \min\left(100.0,\; \dfrac{\text{Osc}_i - L_i}{R_i} \cdot 100.0\right)\right), & \text{if } R_i > 1.0 \times 10^{-12} \\ 50.0, & \text{otherwise} \end{cases}$$

### 2.3. Modular Slow `%K`, `%D` & Exact `GetDrawBegin` Alignment

Both `%K` (`m_slow_k_engine`) and `%D` (`m_smooth_d_engine`) delegate to `CMovingAverageCalculator::CalculateOnArray()`. To guarantee that extended-warmup algorithms (`DEMA`, `TEMA`, `TMA`, `HMA`) never pass `EMPTY_VALUE` samples downstream into `%D`, `DMIStochastic_Calculator.mqh (v3.40)` queries exact engine warmup offsets:
$$\text{DrawBegin}_{\%K} = (P + K_{\text{fast}} - 1) + \text{m\_slow\_k\_engine.GetDrawBegin}()$$
$$\text{DrawBegin}_{\%D} = \text{DrawBegin}_{\%K} + \text{m\_smooth\_d\_engine.GetDrawBegin}()$$

Pre-warmup bars receive `EMPTY_VALUE` cleanly on cold start (`prev_calculated == 0`), and all internal arrays (`m_pDI`, `m_nDI`, `m_dmiOsc`, `m_fastK`, `m_vol_double`) grow safely with a `2048`-element capacity reserve without wiping historical state.

---

## 3. Mode Matrices & Non-Repainting Divergence Mechanics

### 3.1. Candle Source, Oscillator Polarity, Smoothing & Divergence Matrices

| Setting | Enum Option | Mathematical & Runtime Behavior |
| :--- | :--- | :--- |
| `InpCandleSource` | `CANDLE_STANDARD` (default) | Computes `+DM/-DM/TR` on raw chart OHLC prices |
| `InpCandleSource` | `CANDLE_HEIKIN_ASHI` | Computes `+DM/-DM/TR` on single-pass smoothed Heikin Ashi OHLC |
| `InpOscType` | `OSC_PDI_MINUS_NDI` (default) | Bullish polarity (`+DI - -DI`); compatible with `CDivergenceEngine` |
| `InpOscType` | `OSC_NDI_MINUS_PDI` | Inverted bearish polarity (`-DI - +DI`); auto-disables divergence scanner (`g_div_active = false`) |
| `InpDivMode` | `DIV_FILTER_REGULAR_ONLY` | Regular Bullish/Bearish reversal divergences on `%K` |
| `InpDivMode` | `DIV_FILTER_HIDDEN_ONLY` | Hidden Bullish/Bearish trend-continuation divergences on `%K` |
| `InpDivMode` | `DIV_FILTER_BOTH` (default) | Scans and draws all 4 divergence regimes concurrently on `%K` |

#### Supported `%K` & `%D` Smoothing Algorithms (`ENUM_MA_TYPE`)

| Enum Identifier | Algorithm | Volume Dependency |
| :--- | :--- | :--- |
| `SMA` | Simple Moving Average | None (default for both `%K` and `%D`) |
| `EMA` | Exponential Moving Average | None |
| `SMMA` | Smoothed Moving Average | None |
| `LWMA` | Linear Weighted Moving Average | None |
| `TMA` | Triangular Moving Average | None |
| `DEMA` | Double Exponential Moving Average | None |
| `TEMA` | Triple Exponential Moving Average | None |
| `VWMA` | Volume-Weighted Moving Average | Lazy volume routing (`real_volume` if `SYMBOL_VOLUME_LIMIT > 0`, else `tick_volume`) |
| `HMA` | Hull Moving Average | None |

#### Mathematical Divergence Classification (Evaluated on `%K`)

| Regime | Market Context | Price Structural Action | `%K` Action | Trading Bias |
| :--- | :---: | :---: | :---: | :--- |
| **Regular Bullish** | Reversal | Lower Low: $P_2 < P_1$ | Higher Low: $K_2 > K_1$ | Long (Exhaustion) |
| **Regular Bearish** | Reversal | Higher High: $P_2 > P_1$ | Lower High: $K_2 < K_1$ | Short (Exhaustion) |
| **Hidden Bullish** | Continuation | Higher Low: $P_2 > P_1$ | Lower Low: $K_2 < K_1$ | Long (Trend Pullback) |
| **Hidden Bearish** | Continuation | Lower High: $P_2 < P_1$ | Higher High: $K_2 > K_1$ | Short (Trend Pullback) |

### 3.2. Derived Oscillator Divergence Characteristics & Polarity Shield

1. **Closed-Bar Immutability (`Divergence_Engine.mqh v2.01`):** Pivots on `BufferK` are confirmed strictly on closed bars (`closed_limit = rates_total - 2`) after `InpPivotRightBars` have closed, with `EMPTY_VALUE` neighbor protection and plateau-safe inequality checks.
2. **Derived-Series Behavior & Noise Tuning:** Because `DMIStochastic %K` applies two-stage `[0, 100]` range normalization (`FastK = 10` then `SlowK = 3`) to `(+DI - -DI)`, it reaches the `10`/`90` boundary zones faster than `RSI_Pro`. Consequently, raw divergences occur more frequently and reflect short-term directional momentum shifts rather than broad price swings. For cleaner structural pivots, increase `InpPivotLeftBars` / `InpPivotRightBars` (e.g., `8/5`), `InpMinDistance` (`8–12`), or `InpSlowKPeriod` (`5`).
3. **Inverted Polarity Shield (`OSC_NDI_MINUS_PDI`):** Because `CDivergenceEngine` assumes positive price-to-oscillator polarity, `OnInit()` automatically disables divergence scanning (`g_div_active = false`) and logs a warning whenever `InpOscType == OSC_NDI_MINUS_PDI`.

---

## 4. Multi-Timeframe (MTF) Fast-Path & Multi-Instance Isolation Protocol

### 4.1. Two-Pointer MTF Fast-Path Engine

When `InpTimeframe > Period()`, `DMIStochastic_Pro.mq5 (v4.10)` switches automatically to the synchronized MTF Fast-Path engine (timeframes lower than the current chart period are rejected in `OnInit()` with `INIT_PARAMETERS_INCORRECT`):

1. **Asynchronous Sync Daemon:** `OnTimer()` fires every 1 second and delegates strictly to `CDataSync::OnTimerUpdate()`. Transient gaps return `(prev_calculated > 0) ? prev_calculated : 0`.
2. **Atomic Bulk HTF Sync (`Mode 2A`):** On startup or HTF bar closure, one `CopyRates()` query loads up to `MathMin(htf_bars, 3000)` HTF bars into `2048`-reserved caches (copying volume only when `VWMA` is selected). `%K`, `%D`, and HTF divergences on `h_res_k` are computed in the HTF domain (`g_first_htf_time` tracks history prepends for incremental vs. full scan), then mapped onto LTF bars via an $O(N)$ **Two-Pointer Chronological Sweep** with zero `iBarShift()` calls.
3. **Live-Tick RAM Mocking (`Mode 2B`):** Intra-bar ticks refresh only the forming HTF candle (`CopyRates(..., 0, 1, htf_rate)`) at `live_idx = g_htf_count - 1` and snap directly to the active LTF block via $O(\log N)$ `ArrayBsearch()`.

### 4.2. Multi-Instance Isolation & Subwindow Auto-Location

1. **Deterministic Instance Namespace (`InpInstanceID`):**
   - `g_prefix`: `DMISTOCH_<ChartID>_<CalcTimeframe>_<DMI>_<FastK>_<SlowK>_<Smooth>_<InpInstanceID>_`
   - `g_indicator_shortname`: `DMI Stoch[ HA][ [<TF>]](<DMI>,<FastK>,<SlowK>,<Smooth>)[ #<InpInstanceID>]`
2. **Exact Subwindow Resolution (`GetSubwindow()`):** Calls zero-parameter `ChartWindowFind()` first, falling back to `ChartWindowFind(0, g_indicator_shortname)`. If subwindow binding is pending during a timeframe switch, `g_divergences_ready` stays `false` and automatically retries on the next tick.

---

## 5. Parameters Reference

### === Timeframe Settings ===

- **`InpTimeframe`** (*default: `PERIOD_CURRENT`*): Calculation timeframe (`PERIOD_CURRENT` or any higher timeframe `>= Period()`).
- **`InpInstanceID`** (*default: `1`*, *min: `1`*): Unique instance identifier for isolating multiple indicators on one chart.

### === DMI & Stochastic Settings ===

- **`InpCandleSource`** (*default: `CANDLE_STANDARD`*): OHLC source (`CANDLE_STANDARD` or `CANDLE_HEIKIN_ASHI`).
- **`InpOscType`** (*default: `OSC_PDI_MINUS_NDI`*): Raw DMI difference direction (`OSC_PDI_MINUS_NDI` or `OSC_NDI_MINUS_PDI`).
- **`InpDMIPeriod`** (*default: `10`*, *min: `1`*): Wilder DMI smoothing period ($P$).
- **`InpFastKPeriod`** (*default: `10`*, *min: `1`*): Lookback window ($K_{\text{fast}}$) for Stochastic normalization of the DMI oscillator.
- **`InpSlowKPeriod`** (*default: `3`*, *min: `1`*): Smoothing period for Slow `%K` (Buffer `0`).
- **`InpStochMethod`** (*default: `SMA`*): Moving average algorithm for `%K` (`SMA`..`HMA`).
- **`InpSmoothPeriod`** (*default: `3`*, *min: `1`*): Smoothing period for the `%D` Signal Line (Buffer `1`).
- **`InpSignalMethod`** (*default: `SMA`*): Moving average algorithm for `%D` (`SMA`..`HMA`).

### === Indicator Levels (0-100 Range) ===

- **`InpLevelExtrHigh`**, **`InpLevelHigh`**, **`InpLevelMid`**, **`InpLevelLow`**, **`InpLevelExtrLow`** (*defaults: `90.0`, `80.0`, `50.0`, `20.0`, `10.0`*): Horizontal reference thresholds.
- **`InpLevelColor`** / **`InpLevelStyle`** (*defaults: `clrSilver`, `STYLE_DOT`*): Uniform color and style applied to all 5 levels.

### === Divergence Engine Settings ===

- **`InpEnableDivergence`** (*default: `true`*): Master toggle for the closed-bar divergence scanner on `%K` (automatically disabled if `InpOscType = OSC_NDI_MINUS_PDI`).
- **`InpDivMode`** (*default: `DIV_FILTER_BOTH`*): Regime filter (`DIV_FILTER_REGULAR_ONLY`, `DIV_FILTER_HIDDEN_ONLY`, `DIV_FILTER_BOTH`).
- **`InpPivotLeftBars`** (*default: `5`*, *min: `1`*): Left confirmation bars ($L$) required for a `%K` pivot.
- **`InpPivotRightBars`** (*default: `3`*, *min: `1`*): Right confirmation bars ($R$) required before non-repainting registration.
- **`InpMinDistance`** (*default: `5`*, *min: `2`*): Minimum bar separation between paired pivots.
- **`InpMaxDistance`** (*default: `80`*, *must be `> InpMinDistance`*): Maximum bar separation between paired pivots.
- **`InpDrawSubwindowLines`** (*default: `true`*): Draws divergence trendlines across `%K` pivots in the indicator subwindow.
- **`InpDrawMainChartLines`** (*default: `true`*): Draws corresponding divergence trendlines across price `High`/`Low` pivots on the main chart.

### === Divergence Visual Settings ===

- **`InpColorRegBull`** (*default: `clrMediumSeaGreen`*): Regular Bullish divergence line color.
- **`InpColorRegBear`** (*default: `clrCrimson`*): Regular Bearish divergence line color.
- **`InpColorHidBull`** (*default: `clrDodgerBlue`*): Hidden Bullish divergence line color.
- **`InpColorHidBear`** (*default: `clrOrangeRed`*): Hidden Bearish divergence line color.
- **`InpDivLineWidth`** (*default: `1`*): Divergence trendline thickness.
- **`InpDivLineStyle`** (*default: `STYLE_DOT`*): Divergence trendline style.

### === Visual Settings ===

- **`InpColorK`**, **`InpStyleK`**, **`InpWidthK`** (*defaults: `clrDodgerBlue`, `STYLE_SOLID`, `2`*): `%K` line visuals.
- **`InpColorD`**, **`InpStyleD`**, **`InpWidthD`** (*defaults: `clrCoral`, `STYLE_SOLID`, `1`*): `%D` signal line visuals.

---

## 6. Quantitative Trading Playbooks

```text
┌────────────────────────────────────────────────────────────────────────┐
│                 DMI STOCHASTIC PRO (v4.10) PLAYBOOKS                   │
├────────────────────────────────────────────────────────────────────────┤
│ 1. Extreme 10/90 Reversal:    Fade exhaustion when %K crosses %D out of│
│                               extreme < 10 or > 90 zones.              │
│ 2. Hidden Pullback Timing:    Use DIV_FILTER_HIDDEN_ONLY during trends │
│                               to catch %K resets below 20 / above 80.  │
│ 3. Asymmetric Short Mode:     Use OSC_NDI_MINUS_PDI to inspect bearish │
│                               thrust strength in upward oscillator form│
│ 4. MTF Momentum Alignment:    Filter M5/M15 entries with H1/H4 %K > %D │
│                               direction.                               │
└────────────────────────────────────────────────────────────────────────┘
```

### 6.1. Playbook 1: Barbara Star's Classic `10/20` Oversold Pullback Entry

- **Setup:** Standard settings (`10, 10, 3, 3`), `CANDLE_STANDARD` or `CANDLE_HEIKIN_ASHI`.
- **Logic:** During a higher-timeframe uptrend, wait for `%K` (`BufferK`) to pull back below `20.0` (or `10.0` during deep corrections) and cross back above `%D` (`BufferD`) on a closed bar.

### 6.2. Playbook 2: Trend-Continuation Hidden Divergences (`DIV_FILTER_HIDDEN_ONLY`)

- **Setup:** `InpDivMode = DIV_FILTER_HIDDEN_ONLY`, `InpPivotLeftBars = 8`, `InpPivotRightBars = 5`, `InpMinDistance = 8`.
- **Logic:** Because `DMIStochastic %K` resets deeply toward `10–20` on shallow price pullbacks, Hidden Bullish divergences (Higher Low in price paired with Lower Low in `%K`) highlight clean trend-resumption entries when confirmed by a `%K > %D` crossover.

### 6.3. Playbook 3: Multi-Timeframe Directional Filter

- Attach an **H1 `DMIStochastic_Pro`** (`InpTimeframe = PERIOD_H1`, `InpInstanceID = 2`) onto an **M15** execution chart.
- Permit long pullback entries on M15 only while $\text{BufferK}_{\text{H1}} > \text{BufferD}_{\text{H1}}$ and $\text{BufferK}_{\text{H1}} < 85.0$ (not yet exhausted on the higher timeframe).

### 6.4. Playbook 4: Inverted Polarity Inspection (`OSC_NDI_MINUS_PDI`)

- Switch `InpOscType = OSC_NDI_MINUS_PDI` when scanning strictly for bearish breakdowns so surging negative directional dominance maps upward into the `80–90` breakout zone (note: divergence scanning is automatically disabled in this inverted mode).

### Risk & Validation Disclaimer

This indicator and its playbooks implement deterministic signal-processing rules only. They do **not** guarantee profitability or risk-free trading. Any strategy incorporating `DMIStochastic_Pro` requires rigorous historical backtesting, walk-forward / out-of-sample validation across target symbols and sessions, and strict stop-loss and position-sizing risk controls prior to live deployment. Backtest results do not guarantee future performance.

---

## 7. Indicator Buffer Map, Chart Object Namespace & Developer API

### Output Buffer Indexing

Both buffers are bound as `INDICATOR_DATA` in strict chronological ordering (`ArraySetAsSeries = false`), locked to `0.0..100.0` (`INDICATOR_DIGITS = 2`).

| Buffer Index | Identifier | Buffer Type | Warmup Cutoff (Native) | Description |
| :---: | :--- | :--- | :---: | :--- |
| **0** | `BufferK` | `INDICATOR_DATA` | `0 .. DrawBegin_K - 1` = `EMPTY_VALUE` | Slowed DMI Stochastic `%K` (`0.0` to `100.0`) |
| **1** | `BufferD` | `INDICATOR_DATA` | `0 .. DrawBegin_D - 1` = `EMPTY_VALUE` | Smoothed `%D` Signal Line (`0.0` to `100.0`) |

### Chart Object Namespace (`g_prefix`)

- **Prefix Format:** `DMISTOCH_<ChartID>_<CalcTimeframe>_<DMI>_<FastK>_<SlowK>_<Smooth>_<InpInstanceID>_`
- **Subwindow Lines:** `<g_prefix>Osc_<RegBull|RegBear|HidBull|HidBear>_<PivotUnixTime>`
- **Main Chart Lines:** `<g_prefix>Price_<RegBull|RegBear|HidBull|HidBear>_<PivotUnixTime>`

### Expert Advisor / Scanner Integration (`iCustom`)

Notice that **`InpInstanceID` is the 2nd input parameter** immediately after `InpTimeframe`:

```mql5
//--- Create handle for Native or MTF DMIStochastic_Pro (v4.10)
int handle = iCustom(_Symbol, _Period, "DMIStochastic_Pro",
                     PERIOD_CURRENT,     // 1.  InpTimeframe
                     1,                  // 2.  InpInstanceID
                     CANDLE_STANDARD,    // 3.  InpCandleSource
                     OSC_PDI_MINUS_NDI,  // 4.  InpOscType
                     10,                 // 5.  InpDMIPeriod
                     10,                 // 6.  InpFastKPeriod
                     3,                  // 7.  InpSlowKPeriod
                     SMA,                // 8.  InpStochMethod (ENUM_MA_TYPE)
                     3,                  // 9.  InpSmoothPeriod
                     SMA                 // 10. InpSignalMethod (ENUM_MA_TYPE)
                     // Level, divergence & visual inputs use defaults
                    );

if(handle == INVALID_HANDLE)
  {
   Print("Critical Error: Failed to create DMIStochastic_Pro handle.");
   return;
  }

//--- Verify sufficient calculated bars before querying buffers
if(BarsCalculated(handle) < 40)
   return;

double k_val[], d_val[];
ArraySetAsSeries(k_val, true);
ArraySetAsSeries(d_val, true);

//--- Read latest two finalized closed bars (shift 1 and 2)
if(CopyBuffer(handle, 0, 1, 2, k_val) == 2 &&
   CopyBuffer(handle, 1, 1, 2, d_val) == 2)
  {
   double k_curr = k_val[0], k_prev = k_val[1];
   double d_curr = d_val[0], d_prev = d_val[1];

   if(k_curr != EMPTY_VALUE && k_prev != EMPTY_VALUE &&
      d_curr != EMPTY_VALUE && d_prev != EMPTY_VALUE)
     {
      // Example Signal: Closed-bar bullish %K / %D crossover from oversold (< 20.0)
      if(k_prev <= d_prev && k_curr > d_curr && k_prev < 20.0)
        {
         // Forward validated entry signal to EA execution layer (with Stop Loss & risk checks)
        }
     }
  }
```
