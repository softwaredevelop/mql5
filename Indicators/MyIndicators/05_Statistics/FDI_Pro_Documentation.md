# FDI Pro (v3.00)

## Institutional Fractal Dimension Index (Sevcik & Ehlers Box-Counting), Auto-Calibrated Regime Thresholds & MTF Suite

**Enterprise Apex Edition — Unified Central Fractal Engine (`v2.10`), Zero-Heap & Thread-Safe Market Regime Detector for MetaTrader 5**

---

## 1. Executive Summary & Architecture Overview

**FDI Pro (v3.00)** is a quantitative market-regime indicator for MetaTrader 5 that classifies price action in real time into **Persistent Trend (Order)**, **Random Walk Equilibrium**, and **Anti-Persistent Mean-Reversion (Chop/Chaos)**.

Rather than measuring price direction or momentum directly, **FDI Pro** measures the geometric roughness of the price trajectory via Fractal Dimension $D \in [1.0, 2.0]$. Powered by our unified **`Fractal_Engine.mqh (v2.10)`**, it supports both **Carlos Sevcik (1998)** waveform path-length formulations and **John Ehlers Dual-Segment Box-Counting**, paired with automatic theoretical random-walk threshold calibration, a modular 9-algorithm Signal Line, full Heikin Ashi support, and a Two-Pointer MTF Fast-Path engine.

```text
┌───────────────────────────────────────────────────────────────────────────────┐
│                       FDI PRO 3-TIER COMPONENT ARCHITECTURE                   │
├───────────────────────────────────────────────────────────────────────────────┤
│ 1. Fractal_Engine.mqh (v2.10)     • FDI_SEVCIK_BROWNIAN (D=1.50 Baseline)     │
│                                   • FDI_SEVCIK_CANONICAL (Sevcik 1998)        │
│                                   • FDI_EHLERS_CLASSIC (High/Low Box-Count)   │
│                                   • Theoretical Random Walk D Estimator       │
├───────────────────────────────────────────────────────────────────────────────┤
│ 2. FDI_Calculator.mqh (v4.00)     • Unified Standard & Single-Pass HA Pipeline│
│                                   • Zero-Copy High/Low Routing for Ehlers     │
│                                   • Ehlers Flat-Bar prev_d State Preservation │
├───────────────────────────────────────────────────────────────────────────────┤
│ 3. FDI_Pro.mq5 (v3.00 Wrapper)    • Invariant 3-Buffer Color Line / Histogram │
│                                   • Stack-Embedded Zero-Heap Engines          │
│                                   • Auto-Calibrated Thresholds & MTF Fast-Path│
└───────────────────────────────────────────────────────────────────────────────┘
```

### Supporting Core Infrastructure

- **`MovingAverage_Engine.mqh` (`v3.60`):** Modular micro-kernel facade powering the Signal Line with 9 validated MA algorithms (`SMA`, `EMA`, `SMMA`, `LWMA`, `TMA`, `DEMA`, `TEMA`, `VWMA`, `HMA`).
- **`HeikinAshi_Tools.mqh` (`v3.10`):** Chronological Heikin Ashi candle synthesizer supporting all 7 Standard and 7 Heikin Ashi price sources (`ENUM_APPLIED_PRICE_HA_ALL`), also supplying filtered `High`/`Low` ranges in Ehlers mode.
- **`DataSync_Tools.mqh` (`v1.20`):** Asynchronous higher-timeframe readiness verification (`EnsureHTFDataReady`) and 1-second timer-driven synchronization (`OnTimerUpdate`).

---

## 2. Mathematical Foundations & Regime Threshold Theory

```text
           PRICE SOURCE: Standard (7 Modes) or Single-Pass Heikin Ashi (7 Modes)
                                         │
                  ┌──────────────────────┴──────────────────────┐
                  ▼                                             ▼
    Sevcik Path Length (1-D Price)                Ehlers Box-Counting (High/Low, Even N)
    Unit-Square Curve Length L                    Dual-Segment N1, N2 & Full N3
                  │                                             │
                  ▼                                             ▼
      D = 1 + ln(L) / ln(denom)                   D = clamp(ln((N1 + N2)/N3)/ln(2), 1, 2)
                  └──────────────────────┬──────────────────────┘
                                         ▼
                      Compare Against Calibrated Random Walk D
                ┌────────────────────────┼────────────────────────┐
                ▼                        ▼                        ▼
       D < LevelTrend         LevelTrend <= D <= LevelChop    D > LevelChop
   Persistent Trend (Order)     Random Walk Equilibrium    Mean-Reverting Chop
        (Color 0)                     (Color 1)                (Color 2)
```

### 2.1. Fractal Dimension $D$ and Hurst Exponent $H$

For a financial time series over an analysis window of length $N$, the Fractal Dimension $D \in [1.0, 2.0]$ relates directly to the Hurst Exponent $H = 2.0 - D$:

- **$D < 1.50$ ($H > 0.50$):** Persistent (trending) time series where directional moves tend to continue.
- **$D \approx 1.50$ ($H \approx 0.50$):** Uncorrelated Brownian Random Walk.
- **$D > 1.50$ ($H < 0.50$):** Anti-persistent (mean-reverting / choppy) time series where reversals dominate.

### 2.2. Sevcik Waveform Path Length Formulations (`m_price[]`)

Over the $N$-bar window (`InpPeriod >= 5`), `CFractalEngine` normalizes prices onto the unit square $[0, 1] \times [0, 1]$ and evaluates Euclidean path length $L$:
$$L = \sum_{k=1}^{N-1} \sqrt{\left(\frac{1}{N - 1}\right)^2 + \left(\frac{P_k - P_{k-1}}{P_{\max} - P_{\min}}\right)^2}$$
(If $P_{\max} - P_{\min} \le 1.0 \times 10^{-9}$, the segment is flat and $L = 1.0 \implies D = 1.0$.)

1. **`FDI_SEVCIK_BROWNIAN` (default):**
   $$D = 1.0 + \frac{\ln(L)}{\ln(N - 1)}$$
   Scale-invariant normalization where pure Brownian Random Walk converges to **$D = 1.50$ for any window size $N$**.
2. **`FDI_SEVCIK_CANONICAL`:**
   $$D = 1.0 + \frac{\ln(L)}{\ln(2 \cdot (N - 1))}$$
   Exact Sevcik (1998) denominator matching `ChaosWeightedRSI_Pro` and `ChaosWeightedStochastic_Pro`.
3. **`FDI_SEVCIK_RETAIL`:**
   $$D = 1.0 + \frac{\ln(L) + \ln(2)}{\ln(2 \cdot (N - 1))}$$
   Legacy retail approximation preserving historical compatibility.

### 2.3. Ehlers Dual-Segment Box-Counting (`FDI_EHLERS_CLASSIC`)

When `InpMethod = FDI_EHLERS_CLASSIC` (`InpPeriod >= 2`), `CFractalEngine` automatically enforces an even effective window $N_{\text{eff}}$ (`(N & 1) != 0 ? N + 1 : N`) and splits it into two equal half-windows of length $N_{\text{eff}} / 2$:
$$N_1 = \frac{\max(H_{\text{recent}}) - \min(L_{\text{recent}})}{N_{\text{eff}} / 2}, \quad N_2 = \frac{\max(H_{\text{prior}}) - \min(L_{\text{prior}})}{N_{\text{eff}} / 2}, \quad N_3 = \frac{\max(H_{\text{full}}) - \min(L_{\text{full}})}{N_{\text{eff}}}$$
$$D = \max\left(1.0,\; \min\left(2.0,\; \frac{\ln((N_1 + N_2) / N_3)}{\ln(2)}\right)\right)$$

- **Zero-Copy High/Low Routing (`FDI_Calculator.mqh v4.00`):** For Standard price sources, `CFDICalculator` passes the raw chart `high[]` and `low[]` arrays directly into `CalculateFDIPointHL()` without duplicating arrays. For Heikin Ashi sources, it uses the single-pass `m_ha_high[]` and `m_ha_low[]` buffers. Flat bars ($N_1, N_2, N_3 \le 10^{-12}$) inherit `m_dimen[i - 1]` (`prev_d`).

### 2.4. Auto-Calibrated Theoretical Random Walk Thresholds (`InpAutoThresholds`)

Because `FDI_SEVCIK_CANONICAL` and `FDI_SEVCIK_RETAIL` exhibit finite-$N$ baseline shifts away from `1.50` (for example, $D_{\text{RW}} \approx 1.417$ at $N = 30$ in Canonical mode), `FDI_Pro` computes the exact theoretical Random Walk center via `GetTheoreticalRandomWalkD()`:

- **`FDI_SEVCIK_BROWNIAN` / `FDI_EHLERS_CLASSIC`:** $D_{\text{RW}} = 1.500$
- **`FDI_SEVCIK_CANONICAL`:** $D_{\text{RW}} = 1.0 + \dfrac{0.5 \cdot \ln(N_{\text{eff}} - 1)}{\ln(2 \cdot (N_{\text{eff}} - 1))}$
- **`FDI_SEVCIK_RETAIL`:** $D_{\text{RW}} = 1.0 + \dfrac{0.5 \cdot \ln(N_{\text{eff}} - 1) + \ln(2)}{\ln(2 \cdot (N_{\text{eff}} - 1))}$

When `InpAutoThresholds = true`, subwindow horizontal levels and color thresholds are calibrated automatically to:
$$\text{Level}_{\text{Random}} = D_{\text{RW}}, \quad\quad \text{Level}_{\text{Trend}} = D_{\text{RW}} - 0.05, \quad\quad \text{Level}_{\text{Chop}} = D_{\text{RW}} + 0.05$$

---

## 3. Mode Matrices & Visual Regime Classification

### 3.1. Fractal Method Comparison (`ENUM_FDI_METHOD`)

| Method Enum | Input Series | Period Rule | Theoretical Random Walk $D$ ($N=30$) | Recommended Usage |
| :--- | :--- | :--- | :---: | :--- |
| `FDI_SEVCIK_BROWNIAN` (`= 0`, default) | 1-D `Price[]` | Any `>= 5` | `1.500` | Universal scale-invariant regime detection across any $N$ |
| `FDI_SEVCIK_CANONICAL` (`= 1`) | 1-D `Price[]` | Any `>= 5` | `1.417` | Direct comparison with `ChaosWeightedRSI/Stoch` Canonical mode |
| `FDI_SEVCIK_RETAIL` (`= 2`) | 1-D `Price[]` | Any `>= 5` | `1.583` | Legacy comparison with classic retail FDI indicators |
| `FDI_EHLERS_CLASSIC` (`= 3`) | `High[]` & `Low[]` | `>= 2` (auto-even) | `1.500` | Captures full intrabar wick range; matches `FRAMA_Pro` Ehlers |

### 3.2. Visual Modes & 3-Regime Color Matrix

| Visual Enum (`ENUM_FDI_VISUAL`) | Plot 0 Draw Type | Color Index `0.0` | Color Index `1.0` | Color Index `2.0` |
| :--- | :--- | :--- | :--- | :--- |
| `VISUAL_FDI_LINE` (default) | `DRAW_COLOR_LINE` | `fdi < g_level_trend` (`InpColorTrend`) | `g_level_trend <= fdi <= g_level_chop` (`InpColorRandom`) | `fdi > g_level_chop` (`InpColorChop`) |
| `VISUAL_FDI_HISTOGRAM` | `DRAW_COLOR_HISTOGRAM` | `fdi < g_level_trend` (`InpColorTrend`) | `g_level_trend <= fdi <= g_level_chop` (`InpColorRandom`) | `fdi > g_level_chop` (`InpColorChop`) |

*Architectural Note:* Both visual modes use 2-buffer colored plots (`Buffers 0 & 1`), keeping `Plot 1` (`Signal Line`) locked to `Buffer 2`.

### 3.3. Supported Signal MA Algorithms (`ENUM_MA_TYPE`)

| Enum Identifier | Algorithm | Volume Dependency |
| :--- | :--- | :--- |
| `SMA` | Simple Moving Average | None (5-arg array path) |
| `EMA` | Exponential Moving Average | None (default Signal MA) |
| `SMMA` | Smoothed Moving Average | None |
| `LWMA` | Linear Weighted Moving Average | None |
| `TMA` | Triangular Moving Average | None |
| `DEMA` | Double Exponential Moving Average | None |
| `TEMA` | Triple Exponential Moving Average | None |
| `VWMA` | Volume-Weighted Moving Average | Lazy real/tick volume conversion (6-arg path) |
| `HMA` | Hull Moving Average | None |

---

## 4. Multi-Timeframe (MTF) Two-Pointer Fast-Path Protocol

When `InpTimeframe > Period()`, `FDI_Pro.mq5` activates the synchronized 2026 MTF Fast-Path engine (timeframes lower than the current chart period are rejected in `OnInit()` with `INIT_PARAMETERS_INCORRECT`):

```text
  HTF Domain (e.g. H4)
  [ HTF Bar 0 ]────────────────────────>[ HTF Bar 1 ]────────────────────────>[ HTF Forming ]
        │                                     │                                     │
        ▼ (Chronological 2-Pointer Projection)▼                                     ▼
  LTF Domain (e.g. M15)
  [m15][m15][m15][m15][m15][m15][m15][m15][m15][m15][m15][m15][m15][m15][m15][m15][m15][m15]
  └───────────────────┘ └───────────────────┘ └───────────────────┘ └─────────────────────┘
     Flat Step 0           Flat Step 1           Flat Step 2          Forming Block (Live)
```

1. **Background Sync Daemon:** `OnTimer()` fires every 1 second and delegates strictly to `CDataSync::OnTimerUpdate()`. Transient gaps return `(prev_calculated > 0) ? prev_calculated : 0` to preserve existing state.
2. **Atomic Bulk HTF Sync (`Mode 2A`):** On cold start or HTF bar closure, one `CopyRates()` call loads up to `MathMin(htf_bars, 3000)` HTF bars into pre-reserved chronological arrays (`2048` capacity reserve). FDI and optional Signal MA are computed in the HTF domain and projected onto LTF bars in a single $O(N)$ forward sweep without `iBarShift()`. Bars older than `h_time[0]` receive `EMPTY_VALUE`.
3. **Live-Tick RAM Mocking (`Mode 2B`):** Intra-bar ticks refresh only the forming HTF candle (`CopyRates(..., 0, 1, htf_rate)`) at `live_idx = g_htf_count - 1`, using $O(\log N)$ `ArrayBsearch()` to update the active LTF block.

---

## 5. Parameters Reference

### === Timeframe Settings ===

- **`InpTimeframe`** (*default: `PERIOD_CURRENT`*): Calculation timeframe (`PERIOD_CURRENT` or any timeframe `>= Period()`).
- **`InpInstanceID`** (*default: `1`*, *min: `1`*): Unique instance identifier for multi-instance shortname and object namespace isolation.

### === FDI Core Settings ===

- **`InpPeriod`** (*default: `30`*, *min: `2` for Ehlers, `5` for Sevcik*): Analysis lookback window $N$. Automatically rounded to the next even integer when `FDI_EHLERS_CLASSIC` is selected with an odd number.
- **`InpMethod`** (*default: `FDI_SEVCIK_BROWNIAN`*): Fractal Dimension calculation model (`FDI_SEVCIK_BROWNIAN`, `FDI_SEVCIK_CANONICAL`, `FDI_SEVCIK_RETAIL`, or `FDI_EHLERS_CLASSIC`).
- **`InpPriceSource`** (*default: `PRICE_CLOSE_STD`*): Applied price source (`ENUM_APPLIED_PRICE_HA_ALL`), supporting all 7 Standard and 7 Heikin Ashi applied prices.
- **`InpHistoryBars`** (*default: `1000`*, *min: `0`*): Maximum historical bars calculated on initial load (`0` = full available chart history). Earlier bars receive `EMPTY_VALUE`.

### === Regime Thresholds ===

- **`InpAutoThresholds`** (*default: `true`*): Automatically sets horizontal thresholds to `GetTheoreticalRandomWalkD() ± 0.05`.
- **`InpLevelTrend`** (*default: `1.45`*): Manual persistent-trend upper threshold when `InpAutoThresholds = false` (must be `< InpLevelChop`).
- **`InpLevelChop`** (*default: `1.55`*): Manual anti-persistent chop lower threshold when `InpAutoThresholds = false`.

### === Signal Line Settings & Visuals ===

- **`InpShowSignal`** (*default: `true`*): Displays or hides the Signal Line (Plot `1` / Buffer `2`).
- **`InpSignalPeriod`** (*default: `9`*, *min: `1`*): Smoothing period for the Signal MA.
- **`InpSignalType`** (*default: `EMA`*): Signal MA algorithm (`SMA`, `EMA`, `SMMA`, `LWMA`, `TMA`, `DEMA`, `TEMA`, `VWMA`, `HMA`).
- **`InpColorSignal`** (*default: `clrMagenta`*): Signal line color.
- **`InpStyleSignal`** (*default: `STYLE_SOLID`*): Signal line style.
- **`InpWidthSignal`** (*default: `2`*): Signal line thickness.

### === Visual Appearance ===

- **`InpVisualType`** (*default: `VISUAL_FDI_LINE`*): Selects `VISUAL_FDI_LINE` or `VISUAL_FDI_HISTOGRAM`.
- **`InpColorTrend`** (*default: `clrDeepSkyBlue`*): Color for persistent trend regime (`fdi < g_level_trend`).
- **`InpColorRandom`** (*default: `clrGold`*): Color for random-walk equilibrium (`g_level_trend <= fdi <= g_level_chop`).
- **`InpColorChop`** (*default: `clrCrimson`*): Color for anti-persistent chop (`fdi > g_level_chop`).
- **`InpWidthPlot`** (*default: `2`*): Plot thickness for the main FDI series.

---

## 6. Quantitative Trading Playbooks

```text
┌────────────────────────────────────────────────────────────────────────┐
│                          FDI PRO TRADING PLAYBOOKS                     │
├────────────────────────────────────────────────────────────────────────┤
│ 1. Strategy Regime Gate:     Enable trend-following EAs only when      │
│                              FDI < LevelTrend; enable mean-reversion   │
│                              only when FDI > LevelChop.                │
│ 2. Regime Breakout Ignition: Detect transitions where FDI drops sharply│
│                              below its Signal MA and LevelTrend.       │
│ 3. Cross-Suite Calibration:  Pair FDI_Pro with FRAMA_Pro and           │
│                              ChaosWeighted* under identical FDI methods│
│ 4. MTF Structural Context:   Use H4/D1 FDI to avoid LTF breakout traps │
│                              during higher-timeframe congestion regimes.│
└────────────────────────────────────────────────────────────────────────┘
```

### 6.1. Playbook 1: Quantitative Strategy Switch (Trend vs. Mean-Reversion Gate)

- **Trend-Following Mode:** Permit breakout and momentum entries strictly while `BufColor == 0.0` (`BufFDI < g_level_trend`, `H > 0.55`).
- **Mean-Reversion Mode:** Suspend trend-following EAs when `BufColor == 2.0` (`BufFDI > g_level_chop`, `H < 0.45`) and allocate strictly to range-fade / oscillator reversal models.
- **Stand-Aside Zone:** Reduce risk or stay flat when `BufColor == 1.0` (pure Random Walk equilibrium).

### 6.2. Playbook 2: Regime-Shift Ignition via Signal MA Cross

- **Setup:** Price has compressed in high chaos (`BufFDI > g_level_chop` for an extended period).
- **Trigger:** When `BufFDI` crosses decisively **below** `BufSignal` and breaks below `g_level_trend`, market structure is transitioning from random chop into directional persistence—providing early confirmation for breakout engines.

### 6.3. Playbook 3: Cross-Suite Calibration with `FRAMA_Pro` & `ChaosWeighted*`

- Run `FDI_Pro` (`InpMethod = FDI_EHLERS_CLASSIC` or `FDI_SEVCIK_CANONICAL`) alongside `FRAMA_Pro` or `ChaosWeightedRSI/Stochastic` using identical period/method settings (`InpPeriod == InpDisorderLength`).
- Use `FDI_Pro` to visually inspect the exact Fractal Dimension level driving the adaptive smoothing behavior of the main-chart filter and subwindow oscillators.

### 6.4. Playbook 4: Multi-Timeframe Congestion Shield

- Attach an **H4 `FDI_Pro`** (`InpTimeframe = PERIOD_H4`, `InpInstanceID = 2`) onto an **M15/H1** execution chart.
- Avoid taking lower-timeframe breakout trades into H4 chop (`BufFDI_H4 > g_level_chop`), where institutional range mean-reversion typically fades intraday breakouts.

### Risk & Validation Disclaimer

This indicator and its playbooks implement deterministic signal-processing calculations only. They do **not** guarantee profitability or risk-free trading. Any strategy using `FDI_Pro` as a filter or signal must undergo rigorous historical backtesting, walk-forward / out-of-sample validation across target instruments and sessions, and strict stop-loss and position-sizing risk management prior to live deployment. Backtest results do not guarantee future performance.

---

## 7. Indicator Buffer Map & Developer API

### Output Buffer Indexing

All 3 buffers use strict chronological ordering (`ArraySetAsSeries = false`), with the currently forming bar at `rates_total - 1` and the latest closed bar at `rates_total - 2`. Warmup/disabled cells contain `EMPTY_VALUE`.

| Buffer Index | Identifier | Buffer Type | Plot Mapping | Description |
| :---: | :--- | :--- | :--- | :--- |
| **0** | `BufFDI` | `INDICATOR_DATA` | Plot `0` (`DRAW_COLOR_LINE` / `HISTOGRAM`) | Fractal Dimension Index (`1.000` to `2.000`, 3-digit precision) |
| **1** | `BufColor` | `INDICATOR_COLOR_INDEX` | Plot `0` Color Index | `0.0` = Trend (`< LevelTrend`), `1.0` = Random Walk, `2.0` = Chop (`> LevelChop`) |
| **2** | `BufSignal` | `INDICATOR_DATA` | Plot `1` (`DRAW_LINE` / `DRAW_NONE`) | Optional Signal MA (`EMPTY_VALUE` when `InpShowSignal == false`) |

### Expert Advisor / Scanner Integration (`iCustom`)

Notice that **`InpInstanceID` is the 2nd input parameter** immediately after `InpTimeframe`, and **`Buffer 1` exposes the discrete 3-state regime classification (`0.0`, `1.0`, `2.0`)** directly to EAs without needing manual threshold recalculation inside the robot:

```mql5
//--- Create handle for FDI_Pro (v3.00)
int handle = iCustom(_Symbol, _Period, "FDI_Pro",
                     PERIOD_CURRENT,        // 1.  InpTimeframe
                     1,                     // 2.  InpInstanceID
                     30,                    // 3.  InpPeriod
                     FDI_SEVCIK_BROWNIAN,   // 4.  InpMethod (ENUM_FDI_METHOD)
                     PRICE_CLOSE_STD,       // 5.  InpPriceSource
                     1000,                  // 6.  InpHistoryBars
                     true,                  // 7.  InpAutoThresholds
                     1.45,                  // 8.  InpLevelTrend
                     1.55,                  // 9.  InpLevelChop
                     true,                  // 10. InpShowSignal
                     9,                     // 11. InpSignalPeriod
                     EMA                    // 12. InpSignalType (ENUM_MA_TYPE)
                     // Remaining visual inputs use defaults
                    );

if(handle == INVALID_HANDLE)
  {
   Print("Critical Error: Failed to create FDI_Pro handle.");
   return;
  }

//--- Ensure sufficient calculated bars before querying buffers
if(BarsCalculated(handle) < 50)
   return;

double fdi_val[], regime_col[], sig_val[];
ArraySetAsSeries(fdi_val,    true);
ArraySetAsSeries(regime_col, true);
ArraySetAsSeries(sig_val,    true);

//--- Read latest finalized closed bar (shift 1)
if(CopyBuffer(handle, 0, 1, 1, fdi_val)    == 1 &&
   CopyBuffer(handle, 1, 1, 1, regime_col) == 1 &&
   CopyBuffer(handle, 2, 1, 1, sig_val)    == 1)
  {
   double fdi    = fdi_val[0];
   int    regime = (int)regime_col[0]; // 0 = Trend, 1 = Random Walk, 2 = Chop
   double signal = sig_val[0];

   if(fdi != EMPTY_VALUE && signal != EMPTY_VALUE)
     {
      // Example Regime Gate: Permit trend-following EA execution only in persistent order
      if(regime == 0 && fdi < signal)
        {
         // Enable trend-following entry logic (with Stop Loss & risk checks)
        }
     }
  }
```
