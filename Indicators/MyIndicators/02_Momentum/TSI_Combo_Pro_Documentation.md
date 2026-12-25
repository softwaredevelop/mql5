# TSI Combo Pro (v4.00)

## Institutional William Blau True Strength Index, Tri-Plot Momentum Suite, Modular 9-MA Smoothing & Non-Repainting Divergences

**Enterprise Apex Edition — State-Safe Double Smoothing, Lazy VWMA Routing, Two-Pointer MTF & Central Divergence Engine*

---

## 1. Executive Summary & Architecture Overview

**TSI Combo Pro (v4.00)** is an institutional implementation of William Blau's **True Strength Index (TSI)** for MetaTrader 5. By applying double smoothing to both signed bar-to-bar price changes and their absolute magnitudes, TSI extracts clean, noise-filtered directional momentum bounded inside `[-100.0, +100.0]` without saturation plateaus.

Engineered around **`TSI_Calculator.mqh (v6.30)`** and **`Divergence_Engine.mqh (v2.01)`**, the suite outputs three synchronized plots—the **TSI–Signal Oscillator Histogram**, the **Main TSI Line**, and the **Signal Line**—with full Standard and Heikin Ashi support, lazy `VWMA` volume routing, and closed-bar divergences evaluated directly on the smooth `TSI` curve.

```text
┌──────────────────────────────────────────────────────────────────────────────┐
│                  TSI COMBO PRO (v4.00) 4-TIER ARCHITECTURE                   │
├───────────────────────────────────────────────────────────────────────────────┤
│ 1. MovingAverage_Engine.mqh (v3.60)  • 9 Modular Algorithms (Slow/Fast/Sig)  │
│                                      • Exact GetDrawBegin() Offsets (HMA/TEMA)│
├───────────────────────────────────────────────────────────────────────────────┤
│ 2. TSI_Calculator.mqh (v6.30)        • Double-Smoothed Momentum & |Momentum| │
│                                      • Single-Pass Heikin Ashi & 1e-12 Guard │
│                                      • 100% Backward Compatible Core API     │
├───────────────────────────────────────────────────────────────────────────────┤
│ 3. Divergence_Engine.mqh (v2.01)     • Non-Repainting Pivot Scanner on TSI   │
│                                      • Regular & Hidden + Duplicate Guards   │
├───────────────────────────────────────────────────────────────────────────────┤
│ 4. TSI_Combo_Pro.mq5 (v4.00 Wrapper) • Two-Pointer O(N) MTF & Atomic Rates   │
│                                      • Lazy Volume Routing & InpInstanceID   │
│                                      • 6 Explicit Levels (-50 .. +50)        │
└───────────────────────────────────────────────────────────────────────────────┘
```

### Supporting Core Infrastructure

- **`HeikinAshi_Tools.mqh` (`v3.10`):** Computes smoothed Heikin Ashi OHLC candles in a single chronological pass inside `CTSICalculator` when `InpSourcePrice <= PRICE_HA_CLOSE`.
- **`DataSync_Tools.mqh` (`v1.20`):** Manages asynchronous higher-timeframe history readiness (`EnsureHTFDataReady`) and 1-second timer-driven synchronization (`OnTimerUpdate`).

---

## 2. Mathematical Foundations & Double-Smoothing Pipeline

```text
           RAW PRICE SERIES: Standard (7 Modes) or Single-Pass Heikin Ashi (7 Modes)
                                         │
                                         ▼
              Momentum: ΔP = P[i] - P[i-1],   |ΔP| = |P[i] - P[i-1]|
                                         │
                                         ▼
              First Smoothing (InpSlowPeriod, InpSlowMAType) -> EMA1_mtm, EMA1_abs
                                         │
                                         ▼
              Second Smoothing (InpFastPeriod, InpFastMAType) -> EMA2_mtm, EMA2_abs
                                         │
                                         ▼
              TSI[i] = (100 · EMA2_mtm[i]) / EMA2_abs[i]   (BufferTSI, Plot 1)
                                         │
         ┌───────────────────────────────┼───────────────────────────────┐
         ▼                               ▼                               ▼
  Signal Line (Plot 2)          Oscillator Histogram (Plot 0)   CDivergenceEngine
  MA(TSI, InpSignalPeriod)      Osc[i] = TSI[i] - Signal[i]     Closed-Bar Scan on TSI
```

### 2.1. Double-Smoothed Directional Momentum & `GetDrawBegin` Chaining

For each chronological bar $i \ge 1$ using the selected `ENUM_APPLIED_PRICE_HA_ALL` series $P_i$:
$$\Delta P_i = P_i - P_{i-1}, \qquad |\Delta P_i| = |P_i - P_{i-1}|$$

Both $\Delta P$ and $|\Delta P|$ pass through two sequential `CMovingAverageCalculator` stages (`Slow MA` followed by `Fast MA`). To prevent extended-warmup algorithms (`DEMA`, `TEMA`, `TMA`, `HMA`) from feeding `EMPTY_VALUE` samples into downstream stages, **`TSI_Calculator.mqh (v6.30)`** chains exact `GetDrawBegin()` offsets:
$$\text{offset}_2 = 1 + \text{m\_slow\_mtm\_engine.GetDrawBegin}()$$
$$\text{TSI\_Start} = \text{offset}_2 + \text{m\_fast\_mtm\_engine.GetDrawBegin}()$$
$$\text{Osc\_Start} = \text{TSI\_Start} + \text{m\_signal\_ma\_engine.GetDrawBegin}()$$

### 2.2. True Strength Index (`TSI`), `Signal`, and `Oscillator`

Starting at $i \ge \text{TSI\_Start}$:
$$\text{TSI}_i = \begin{cases} \dfrac{100.0 \cdot \text{EMA2}_{\text{mtm}, i}}{\text{EMA2}_{\text{abs}, i}}, & \text{if } \text{EMA2}_{\text{abs}, i} > 1.0 \times 10^{-12} \\ 0.0, & \text{otherwise} \end{cases}$$

The Signal Line smooths `TSI` from $\text{TSI\_Start}$ using `(InpSignalPeriod, InpSignalMAType)`, and from $i \ge \text{Osc\_Start}$:
$$\text{Oscillator}_i = \text{TSI}_i - \text{Signal}_i$$

All pre-warmup samples (`i < TSI_Start` for TSI; `i < Osc_Start` for Signal and Oscillator) are explicitly assigned `EMPTY_VALUE` on cold start (`prev_calculated == 0`), and all internal registers grow with a `2048`-element capacity reserve without wiping historical recursive state.

---

## 3. Mode Matrices & Non-Repainting Divergence Mechanics

### 3.1. Smoothing Algorithms, Price Sources, Levels & Divergence Filter Matrices

#### Supported Smoothing Algorithms (`ENUM_MA_TYPE` across Slow, Fast & Signal)

| Enum Identifier | Algorithm | Volume Dependency |
| :--- | :--- | :--- |
| `SMA` | Simple Moving Average | None |
| `EMA` | Exponential Moving Average | None (default for Slow, Fast, and Signal) |
| `SMMA` | Smoothed Moving Average | None |
| `LWMA` | Linear Weighted Moving Average | None |
| `TMA` | Triangular Moving Average | None |
| `DEMA` | Double Exponential Moving Average | None |
| `TEMA` | Triple Exponential Moving Average | None |
| `VWMA` | Volume-Weighted Moving Average | Lazy volume routing (`real_volume` if `SYMBOL_VOLUME_LIMIT > 0`, else `tick_volume`) |
| `HMA` | Hull Moving Average | None |

#### 6-Level Momentum Reference Zones (`TSI` Range `-100` to `+100`)

| Level Input | Default Value | Regime Interpretation |
| :--- | :---: | :--- |
| `InpLevelWallHigh` | `+50.0` | Extreme Bullish Climax / Exhaustion Wall |
| `InpLevelExtrHigh` | `+37.5` | Strong Bullish Trend Momentum |
| `InpLevelOverbought` | `+25.0` | Overbought Warning Threshold |
| `InpLevelOversold` | `-25.0` | Oversold Warning Threshold |
| `InpLevelExtrLow` | `-37.5` | Strong Bearish Trend Momentum |
| `InpLevelWallLow` | `-50.0` | Extreme Bearish Climax / Exhaustion Wall |

#### Divergence Filter Modes (`ENUM_DIV_FILTER_MODE`) & Classification (on `BufferTSI`)

| Filter Enum | Active Regimes | Use Case |
| :--- | :--- | :--- |
| `DIV_FILTER_REGULAR_ONLY` | Regular Bullish & Regular Bearish | Reversal exhaustion divergences at `±25` to `±50` extremes |
| `DIV_FILTER_HIDDEN_ONLY` | Hidden Bullish & Hidden Bearish | Trend-continuation pullback entries along macro flow |
| `DIV_FILTER_BOTH` (default) | All 4 Regimes | Comprehensive structural momentum divergence tracking on `TSI` |

| Regime | Market Context | Price Structural Action | `TSI` Action | Trading Bias |
| :--- | :---: | :---: | :---: | :--- |
| **Regular Bullish** | Reversal | Lower Low: $P_2 < P_1$ | Higher Low: $\text{TSI}_2 > \text{TSI}_1$ | Long (Exhaustion) |
| **Regular Bearish** | Reversal | Higher High: $P_2 > P_1$ | Lower High: $\text{TSI}_2 < \text{TSI}_1$ | Short (Exhaustion) |
| **Hidden Bullish** | Continuation | Higher Low: $P_2 > P_1$ | Lower Low: $\text{TSI}_2 < \text{TSI}_1$ | Long (Trend Pullback) |
| **Hidden Bearish** | Continuation | Lower High: $P_2 < P_1$ | Higher High: $\text{TSI}_2 > \text{TSI}_1$ | Short (Trend Pullback) |

### 3.2. Non-Repainting Pivot Confirmation (`Divergence_Engine.mqh v2.01`)

Because `BufferTSI` applies double smoothing to directional momentum without `[0, 100]` boundary clipping, pivots on `TSI` are smooth and produce clean structural divergences:

- **Closed-Bar Immutability:** `ProcessBar()` enforces `closed_limit = rates_total - 2` and `m_last_processed_bar` duplicate protection.
- **In-Place Dual Rendering:** `DrawDivergenceLine()` updates existing `OBJ_TREND` objects (`Osc_` on subwindow, `Price_` on main chart) via `ObjectMove()`, triggering `ChartRedraw(0)` strictly when `drew_any == true`.

---

## 4. Multi-Timeframe (MTF) Fast-Path & Multi-Instance Isolation Protocol

### 4.1. Two-Pointer MTF Fast-Path Engine

When `InpTimeframe > Period()`, `TSI_Combo_Pro.mq5 (v4.00)` switches automatically to the synchronized MTF Fast-Path engine (timeframes lower than the current chart period are rejected in `OnInit()` with `INIT_PARAMETERS_INCORRECT`):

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

1. **Asynchronous Sync Daemon:** `OnTimer()` fires every 1 second and delegates strictly to `CDataSync::OnTimerUpdate()`. Transient gaps return `(prev_calculated > 0) ? prev_calculated : 0`.
2. **Atomic Bulk HTF Sync (`Mode 2A`):** On startup or HTF bar closure, one `CopyRates()` query loads up to `MathMin(htf_bars, 3000)` HTF bars into `2048`-reserved caches (populating `h_vol[]` only when `VWMA` is active). `TSI`, `Signal`, `Oscillator`, and HTF divergences on `h_res_tsi` are computed in the HTF domain (`g_first_htf_time` tracks history prepends), then mapped onto LTF bars via a single $O(N)$ **Two-Pointer Chronological Sweep** with zero `iBarShift()` calls.
3. **Live-Tick RAM Mocking (`Mode 2B`):** Intra-bar ticks refresh only the forming HTF candle (`CopyRates(..., 0, 1, htf_rate)`) at `live_idx = g_htf_count - 1` and snap directly to the active LTF block via $O(\log N)$ `ArrayBsearch()`.

### 4.2. Multi-Instance Isolation & Subwindow Auto-Location

1. **Deterministic Instance Namespace (`InpInstanceID`):**
   - `g_prefix`: `TSI_<ChartID>_<CalcTimeframe>_<Slow>_<Fast>_<Signal>_<InpInstanceID>_`
   - `g_indicator_shortname`: `TSI Combo[ HA][ [<TF>]](<Slow>,<Fast>,<Signal>)[ #<InpInstanceID>]`
2. **Exact Subwindow Resolution (`GetSubwindow()`):** Calls zero-parameter `ChartWindowFind()` first, falling back to `ChartWindowFind(0, g_indicator_shortname)`.

---

## 5. Parameters Reference

### === Timeframe Settings ===

- **`InpTimeframe`** (*default: `PERIOD_CURRENT`*): Calculation timeframe (`PERIOD_CURRENT` or any higher timeframe `>= Period()`).
- **`InpInstanceID`** (*default: `1`*, *min: `1`*): Unique instance identifier for isolating multiple indicators on one chart.

### === TSI Core Settings ===

- **`InpSlowPeriod`** (*default: `25`*, *min: `1`*): First smoothing period on raw momentum.
- **`InpSlowMAType`** (*default: `EMA`*): First smoothing algorithm (`SMA`..`HMA`, supports `VWMA`).
- **`InpFastPeriod`** (*default: `13`*, *min: `1`*): Second smoothing period.
- **`InpFastMAType`** (*default: `EMA`*): Second smoothing algorithm (`SMA`..`HMA`, supports `VWMA`).
- **`InpSourcePrice`** (*default: `PRICE_CLOSE_STD`*): Applied price source (`ENUM_APPLIED_PRICE_HA_ALL`), supporting 7 Standard and 7 Heikin Ashi prices.

### === Signal Line Settings ===

- **`InpSignalPeriod`** (*default: `13`*, *min: `1`*): Smoothing period for the Signal Line.
- **`InpSignalMAType`** (*default: `EMA`*): Signal Line smoothing algorithm (`SMA`..`HMA`, supports `VWMA`).

### === Indicator Levels ===

- **`InpLevelWallHigh`**, **`InpLevelExtrHigh`**, **`InpLevelOverbought`**, **`InpLevelOversold`**, **`InpLevelExtrLow`**, **`InpLevelWallLow`** (*defaults: `50.0`, `37.5`, `25.0`, `-25.0`, `-37.5`, `-50.0`*): Horizontal momentum threshold levels.
- **`InpLevelColor`** / **`InpLevelStyle`** (*defaults: `clrSilver`, `STYLE_DOT`*): Uniform color and style applied to all 6 levels.

### === Divergence Engine Settings ===

- **`InpEnableDivergence`** (*default: `true`*): Master toggle for the closed-bar divergence scanner on `BufferTSI`.
- **`InpDivMode`** (*default: `DIV_FILTER_BOTH`*): Regime filter (`DIV_FILTER_REGULAR_ONLY`, `DIV_FILTER_HIDDEN_ONLY`, `DIV_FILTER_BOTH`).
- **`InpPivotLeftBars`** (*default: `5`*, *min: `1`*): Left confirmation bars ($L$) required for a `TSI` pivot.
- **`InpPivotRightBars`** (*default: `3`*, *min: `1`*): Right confirmation bars ($R$) required before non-repainting registration.
- **`InpMinDistance`** (*default: `5`*, *min: `2`*): Minimum bar separation between paired pivots.
- **`InpMaxDistance`** (*default: `80`*, *must be `> InpMinDistance`*): Maximum bar separation between paired pivots.
- **`InpDrawSubwindowLines`** (*default: `true`*): Draws divergence trendlines across `TSI` pivots in the indicator subwindow.
- **`InpDrawMainChartLines`** (*default: `true`*): Draws corresponding divergence trendlines across price `High`/`Low` pivots on the main chart.

### === Divergence Visual Settings ===

- **`InpColorRegBull`** (*default: `clrMediumSeaGreen`*): Regular Bullish divergence line color.
- **`InpColorRegBear`** (*default: `clrCrimson`*): Regular Bearish divergence line color.
- **`InpColorHidBull`** (*default: `clrDodgerBlue`*): Hidden Bullish divergence line color.
- **`InpColorHidBear`** (*default: `clrOrangeRed`*): Hidden Bearish divergence line color.
- **`InpDivLineWidth`** (*default: `1`*): Divergence trendline thickness.
- **`InpDivLineStyle`** (*default: `STYLE_DOT`*): Divergence trendline style.

### === Visual Settings ===

- **`InpColorTSI`**, **`InpStyleTSI`**, **`InpWidthTSI`** (*defaults: `clrDodgerBlue`, `STYLE_SOLID`, `2`*): Main `TSI` line visuals (Plot `1` / Buffer `1`).
- **`InpColorSignal`**, **`InpStyleSignal`**, **`InpWidthSignal`** (*defaults: `clrOrangeRed`, `STYLE_SOLID`, `1`*): `Signal` line visuals (Plot `2` / Buffer `2`).
- **`InpColorOsc`**, **`InpStyleOsc`**, **`InpWidthOsc`** (*defaults: `clrSilver`, `STYLE_SOLID`, `1`*): `Oscillator` histogram visuals (Plot `0` / Buffer `0`).

---

## 6. Quantitative Trading Playbooks

```text
┌────────────────────────────────────────────────────────────────────────┐
│                    TSI COMBO PRO (v4.00) PLAYBOOKS                     │
├────────────────────────────────────────────────────────────────────────┤
│ 1. Zero-Line Regime Bias:    TSI > 0 = bullish macro momentum; TSI < 0 │
│                              = bearish macro momentum.                 │
│ 2. Signal & Osc Crossovers:  Trade Oscillator flipping > 0 (TSI > Sig) │
│                              in alignment with Zero-Line polarity.     │
│ 3. Climax Reversal (+/-37.5):Fade Regular Divergences printed inside   │
│                              the +-25 to +-50 extreme momentum bands.  │
│ 4. Hidden Trend Pullback:    Use Hidden Divergences on TSI (with H1/H4 │
│                              MTF bias) for clean pullback entries.     │
└────────────────────────────────────────────────────────────────────────┘
```

### 6.1. Playbook 1: Zero-Line & Signal Line Momentum Alignment

- **Setup:** Classic Blau settings (`25, 13, 13` with `EMA` or `HMA` for lower lag).
- **Execution:** Take long entries when `BufferTSI > 0.0` and `BufferOsc` flips from negative to positive (`BufferTSI` crosses above `BufferSignal` on a closed bar), confirming both macro bias and accelerating short-term momentum.

### 6.2. Playbook 2: Climax Exhaustion via Regular Divergences (`±25` / `±50`)

- **Setup:** `InpDivMode = DIV_FILTER_REGULAR_ONLY` or `BOTH`.
- **Logic:** When price prints a Higher High while `BufferTSI` forms a confirmed Lower High above `+25.0` (or `+37.5` / `+50.0`), directional momentum is decelerating sharply. Confirm the short reversal trigger when `BufferOsc` drops below `0.0` (`TSI < Signal`).

### 6.3. Playbook 3: Hidden Divergence Trend Continuation

- **Logic:** During a sustained uptrend (`TSI` holding predominantly positive), a corrective pullback pushes `BufferTSI` into a deeper trough than the prior swing low while price maintains a Higher Low—triggering a **Hidden Bullish Divergence**. Enter long when `BufferOsc` turns positive again.

### 6.4. Playbook 4: Multi-Timeframe Momentum Filter

- Attach an **H1** or **H4 `TSI_Combo_Pro`** (`InpTimeframe = PERIOD_H1`, `InpInstanceID = 2`) onto an **M15** execution chart and restrict intraday trades to the direction of higher-timeframe `BufferTSI > BufferSignal`.

### Risk & Validation Disclaimer

This indicator and its playbooks implement deterministic signal-processing and geometric pattern rules only. They do **not** guarantee profitability or risk-free trading. Any strategy built around `TSI_Combo_Pro` requires rigorous historical backtesting, walk-forward / out-of-sample validation across target instruments and sessions, and strict stop-loss and position-sizing risk controls prior to live deployment. Backtest results do not guarantee future performance.

---

## 7. Indicator Buffer Map, Chart Object Namespace & Developer API

### Output Buffer Indexing

All 3 buffers are bound as `INDICATOR_DATA` in strict chronological ordering (`ArraySetAsSeries = false`), formatted to `2` decimal places (`INDICATOR_DIGITS = 2`). Notice carefully that **`Buffer 0` is the Oscillator Histogram**, **`Buffer 1` is the Main TSI Line**, and **`Buffer 2` is the Signal Line**.

| Buffer Index | Identifier | Buffer Type | Warmup Cutoff (Native) | Description |
| :---: | :--- | :--- | :---: | :--- |
| **0** | `BufferOsc` | `INDICATOR_DATA` | `0 .. Osc_Start - 1` = `EMPTY_VALUE` | `TSI - Signal` Oscillator Histogram |
| **1** | `BufferTSI` | `INDICATOR_DATA` | `0 .. TSI_Start - 1` = `EMPTY_VALUE` | Main Double-Smoothed `TSI` Line (`-100.0` to `+100.0`) |
| **2** | `BufferSignal` | `INDICATOR_DATA` | `0 .. Osc_Start - 1` = `EMPTY_VALUE` | `Signal` Moving Average Line |

### Chart Object Namespace (`g_prefix`)

- **Prefix Format:** `TSI_<ChartID>_<CalcTimeframe>_<Slow>_<Fast>_<Signal>_<InpInstanceID>_`
- **Subwindow Lines:** `<g_prefix>Osc_<RegBull|RegBear|HidBull|HidBear>_<PivotUnixTime>`
- **Main Chart Lines:** `<g_prefix>Price_<RegBull|RegBear|HidBull|HidBear>_<PivotUnixTime>`

### Expert Advisor / Scanner Integration (`iCustom`)

Notice that **`InpInstanceID` is the 2nd input parameter** immediately after `InpTimeframe`:

```mql5
//--- Create handle for Native or MTF TSI_Combo_Pro (v4.00)
int handle = iCustom(_Symbol, _Period, "TSI_Combo_Pro",
                     PERIOD_CURRENT,   // 1. InpTimeframe
                     1,                // 2. InpInstanceID
                     25,               // 3. InpSlowPeriod
                     EMA,              // 4. InpSlowMAType (ENUM_MA_TYPE)
                     13,               // 5. InpFastPeriod
                     EMA,              // 6. InpFastMAType (ENUM_MA_TYPE)
                     PRICE_CLOSE_STD,  // 7. InpSourcePrice (ENUM_APPLIED_PRICE_HA_ALL)
                     13,               // 8. InpSignalPeriod
                     EMA               // 9. InpSignalMAType (ENUM_MA_TYPE)
                     // Level, divergence & visual inputs use defaults
                    );

if(handle == INVALID_HANDLE)
  {
   Print("Critical Error: Failed to create TSI_Combo_Pro handle.");
   return;
  }

//--- Verify sufficient calculated bars before querying buffers
if(BarsCalculated(handle) < 60)
   return;

double osc_val[], tsi_val[], sig_val[];
ArraySetAsSeries(osc_val, true);
ArraySetAsSeries(tsi_val, true);
ArraySetAsSeries(sig_val, true);

//--- Read latest two finalized closed bars (shift 1 and 2)
//--- Buffer 0 = Oscillator, Buffer 1 = TSI, Buffer 2 = Signal
if(CopyBuffer(handle, 0, 1, 2, osc_val) == 2 &&
   CopyBuffer(handle, 1, 1, 2, tsi_val) == 2 &&
   CopyBuffer(handle, 2, 1, 2, sig_val) == 2)
  {
   double osc_curr = osc_val[0], osc_prev = osc_val[1];
   double tsi_curr = tsi_val[0];
   double sig_curr = sig_val[0];

   if(osc_curr != EMPTY_VALUE && osc_prev != EMPTY_VALUE &&
      tsi_curr != EMPTY_VALUE && sig_curr != EMPTY_VALUE)
     {
      // Example Signal: Closed-bar bullish Oscillator zero-cross above 0.0 TSI regime
      if(osc_prev <= 0.0 && osc_curr > 0.0 && tsi_curr > 0.0)
        {
         // Forward validated momentum signal to EA execution layer (with Stop Loss & risk checks)
        }
     }
  }
```
