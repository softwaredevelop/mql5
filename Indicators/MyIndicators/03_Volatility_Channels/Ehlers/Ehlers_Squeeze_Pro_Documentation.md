# Ehlers Squeeze Pro (v1.10)

## Institutional Ehlers DSP Volatility Compression & Zero-Lag Momentum Suite

**Enterprise Ultra Edition — Pure Ehlers Composition Engine for MetaTrader 5*

---

## 1. Executive Summary & Clean-Slate Architecture

**Ehlers Squeeze Pro (v1.10)** re-engineers the classic volatility squeeze concept strictly from John Ehlers’ cybernetic DSP components. Instead of pairing slow arithmetic SMA Bollinger Bands with EMA Keltner Channels, it detects volatility compression when **Ehlers Bands** (`CEhlersBandsCalculator`) contract strictly inside **Ehlers ATR Channels** (`CEhlersChannelCalculator`) around a shared zero-lag **SuperSmoother** or **UltimateSmoother** centerline.

Momentum expansion is captured through a 4-color impulse histogram driven by either a 2-pole Ehlers low-pass smoother (**SuperSmoother** / **UltimateSmoother**) or a division-free **Closed-Form Linear Regression Endpoint** applied to the Ehlers Donchian-Centerline Delta series.

Engineered around a **Zero-Pointer Stack Composition Engine (`Ehlers_Squeeze_Calculator.mqh` v1.11)**, it exposes single-pass Standard and Synthetic Heikin Ashi candles via `CEhlersBandsSqueezeAccessor`, eliminating duplicate HA passes and isolating recursive filter memory (`m_mom_state[]`) from pre-warmup buffer clearing:

```text
┌────────────────────────────────────────────────────────────────────────┐
│                 EHLERS SQUEEZE ARCHITECTURAL OVERVIEW                  │
├────────────────────────────────────────────────────────────────────────┤
│ 1. Stack Composition Engine   • Embeds Ehlers Bands, Ehlers Channel &  │
│                                 Ehlers Momentum Smoother on the stack  │
│                               • Single-pass HA sharing (zero 2nd pass) │
├────────────────────────────────────────────────────────────────────────┤
│ 2. Decoupled Period Control   • Independent InpPeriod (Centerline),    │
│                                 InpBandPeriod (StDev/RMS) & InpAtrPeriod│
├────────────────────────────────────────────────────────────────────────┤
│ 3. Dual Dispersion Regimes    • BANDS_CLASSIC_STDEV (Consolidation)    │
│                               • BANDS_RMS_RESIDUAL (Tight Micro-Squeeze)│
├────────────────────────────────────────────────────────────────────────┤
│ 4. Selectable Momentum DSP    • SQZ_MOM_SUPERSMOOTHER (Zero-Aliasing)  │
│                               • SQZ_MOM_ULTIMATESMOOTHER (Zero-Lag)    │
│                               • SQZ_MOM_LINREG (Classical TTM Endpoint)│
├────────────────────────────────────────────────────────────────────────┤
│ 5. 2026 MTF Fast-Path Protocol• Atomic single-query CopyRates() sync   │
│                               • Two-Pointer Chronological Sweep (O(N)) │
│                               • Binary search snapping (ArrayBsearch)  │
└────────────────────────────────────────────────────────────────────────┘
```

---

## 2. Mathematical Foundations: Compression & Ehlers Momentum

```text
                  RAW MARKET OHLC INPUT (Standard or Heikin Ashi)
                                           │
               ┌───────────────────────────┼───────────────────────────┐
               ▼                           ▼                           ▼
     Ehlers Bands Engine         Ehlers Channel Engine        Donchian Midline
   (Mid +/- EB_Mult * σ)        (Mid +/- EC_Mult * ATR)      0.5 * (HH + LL)
               │                           │                           │
               └─────────────┬─────────────┘                           │
                             ▼                                         ▼
               Squeeze Active (Red Dot = 1.0)                 Δ[t] = Price[t] -
             EB_Upper < EC_Upper AND EB_Lower > EC_Lower     0.5*(Donchian + Mid)
                                                                       │
                                                                       ▼
                                                        SuperSmoother / Ultimate /
                                                        LinReg(InpMomPeriod)
                                                                       │
                                                                       ▼
                                                        4-Color Momentum Histogram
```

### 2.1. Stage 1: Ehlers Volatility Squeeze Condition

At each finalized or live bar $t \ge \text{Warmup}$, the engine compares the outer boundaries of **Ehlers Bands** ($\text{EB}$) against **Ehlers ATR Channel** ($\text{EC}$) around the shared low-pass centerline (`SUPERSMOOTHER` or `ULTIMATESMOOTHER`):

$$\text{SqueezeActive}_t = \left(\text{EB\_Upper}_t < \text{EC\_Upper}_t\right) \;\land\; \left(\text{EB\_Lower}_t > \text{EC\_Lower}_t\right)$$

- **Color Index `1.0` (`clrRed`):** Compression active — volatility dispersion (`InpBandPeriod`, `InpEBMult`) has contracted inside the ATR structural channel (`InpAtrPeriod`, `InpECMult`).
- **Color Index `0.0` (`clrLime`):** Squeeze fired / inactive — volatility has expanded outside the ATR channel.

Because `InpBandPeriod` and `InpAtrPeriod` are independent, the required warmup horizon is strictly guarded:

$$\text{Warmup} = \max\left(\max\left(\max(\text{InpPeriod},\, \text{InpBandPeriod}),\, \text{InpAtrPeriod}\right),\, \text{InpPeriod} + \text{InpMomPeriod}\right)$$

### 2.2. Stage 2: Ehlers Donchian-Centerline Delta Series

Using the single-pass prepared price and candle extremes (Standard OHLC or Synthetic Heikin Ashi via `CEhlersBandsSqueezeAccessor`), the raw momentum oscillator delta $\Delta_t$ measures price displacement relative to the midpoint between the $P$-bar Donchian equilibrium and the Ehlers Centerline:

$$\text{DonchianMid}_t = \frac{\max_{j=0..P-1}(H_{t-j}) + \min_{j=0..P-1}(L_{t-j})}{2}$$
$$\Delta_t = P_{\text{close}, t} - \frac{\text{DonchianMid}_t + \text{EhlersMidline}_t}{2}$$

### 2.3. Stage 3: Selectable Momentum Smoothing & State Isolation

The $\Delta_t$ series is routed into one of three selectable smoothing pipelines (`InpMomType`, length $M = \text{InpMomPeriod}$):

1. **`SQZ_MOM_SUPERSMOOTHER`:** 2-pole Butterworth IIR filter eliminating high-frequency aliasing noise into isolated state register `m_mom_state[]`.
2. **`SQZ_MOM_ULTIMATESMOOTHER`:** Feedforward lead-injected 2-pole filter eliminating recursive phase delay for instantaneous zero-line reversals.
3. **`SQZ_MOM_LINREG`:** Division-free closed-form Ordinary Least Squares endpoint over $[t-M+1, t]$:
   $$\text{Mom}_t = \bar{y} + \left(\frac{\sum_{k=0}^{M-1} (k - \bar{x})\, \Delta_{t-M+1+k}}{\sum_{k=0}^{M-1} (k - \bar{x})^2}\right) \bar{x}, \qquad \bar{x} = \frac{M - 1}{2}$$

---

## 3. Dispersion, Momentum & Visual Classification Matrices

### 3.1. Dispersion & Momentum Engine Modes

| Setting | Mode | Quantitative Behavior & Recommended Role |
| :--- | :--- | :--- |
| `InpBandsMode` | `BANDS_CLASSIC_STDEV` | Standard deviation around current Ehlers filter; isolates true sideways consolidations cleanly. |
| `InpBandsMode` | `BANDS_RMS_RESIDUAL` | RMS tracking error; stays tight in steady trends, highlighting low-noise micro-compressions. |
| `InpMomType` | `SQZ_MOM_SUPERSMOOTHER` | Smoothest noise-free momentum curve with minimal phase lag; prevents jittery color flips. |
| `InpMomType` | `SQZ_MOM_ULTIMATESMOOTHER` | Fastest momentum turn detection and early zero-line crossings. |
| `InpMomType` | `SQZ_MOM_LINREG` | Classic TTM-style linear regression endpoint around the Ehlers delta series. |

### 3.2. 4-Color Momentum & 2-Color Squeeze State Matrices

| Plot / Buffer | Index | Condition | Default Color | Interpretation |
| :---: | :---: | :--- | :---: | :--- |
| **Momentum (Plot 0)** | **0** | `Mom[t] >= 0.0 and Mom[t] >= Mom[t-1]` | `clrLightSkyBlue` | Bullish Expanding (Accelerating upward) |
| **Momentum (Plot 0)** | **1** | `Mom[t] >= 0.0 and Mom[t] < Mom[t-1]` | `clrDeepSkyBlue` | Bullish Decelerating (Loss of upward thrust) |
| **Momentum (Plot 0)** | **2** | `Mom[t] < 0.0 and Mom[t] <= Mom[t-1]` | `clrOrangeRed` | Bearish Expanding (Accelerating downward) |
| **Momentum (Plot 0)** | **3** | `Mom[t] < 0.0 and Mom[t] > Mom[t-1]` | `clrCoral` | Bearish Decelerating (Downside pressure fading) |
| **Squeeze (Plot 1)** | **0** | `EB_Upper >= EC_Upper or EB_Lower <= EC_Lower` | `clrLime` | Squeeze Fired / Inactive (Volatility expansion) |
| **Squeeze (Plot 1)** | **1** | `EB_Upper < EC_Upper and EB_Lower > EC_Lower` | `clrRed` | Squeeze Active (Volatility compression) |

---

## 4. Enterprise MTF Fast-Path Protocol

When projecting higher-timeframe Squeeze states onto lower-timeframe execution charts (`InpTimeframe > Period()`):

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

1. **Asynchronous Readiness Daemon:** `OnTimer()` delegates once per second to `CDataSync::OnTimerUpdate(...)`; `OnCalculate()` checks readiness via `CDataSync::EnsureHTFDataReady(...)`.
2. **Atomic Bulk Copy & HTF Calculation:** On startup or HTF bar closure, a single `CopyRates()` pulls up to 3,000 HTF bars, executes `CEhlersSqueezeCalculator::Calculate()` on the HTF domain, and maps Momentum and Squeeze buffers onto LTF bars via a single $O(N)$ **Two-Pointer Chronological Sweep**.
3. **Live-Tick RAM Mocking:** Intra-bar ticks fetch only the forming HTF candle (`CopyRates(..., 0, 1, htf_rate)`), recalculate `live_idx = g_htf_count - 1` in RAM, and update only the active forming LTF block located via $O(\log N)$ `ArrayBsearch()`.

---

## 5. Parameters Reference

### === Timeframe Settings ===

- **`InpTimeframe`** (*default: `PERIOD_CURRENT`*): Calculation timeframe. Select `PERIOD_CURRENT` for native execution or a higher timeframe (`PERIOD_M15` to `PERIOD_MN1`) for MTF staircase projection.

### === Ehlers Squeeze Core Settings ===

- **`InpSmootherType`** (*default: `SUPERSMOOTHER`*): Shared centerline smoother (`SUPERSMOOTHER` or `ULTIMATESMOOTHER`).
- **`InpPeriod`** (*default: `20`*): Centerline smoothing and Donchian lookback basis period.
- **`InpBandsMode`** (*default: `BANDS_CLASSIC_STDEV`*): Selects `BANDS_CLASSIC_STDEV` or `BANDS_RMS_RESIDUAL` for the inner Ehlers Bands envelope.
- **`InpBandPeriod`** (*default: `20`*): Independent dispersion lookback period for Ehlers Bands.
- **`InpEBMult`** (*default: `2.0`*): Multiplier for Ehlers Bands width.
- **`InpAtrPeriod`** (*default: `20`*): Independent Wilder RMA ATR period for Ehlers Channel.
- **`InpECMult`** (*default: `1.5`*): ATR multiplier for Ehlers Channel width.
- **`InpAtrSource`** (*default: `ATR_SOURCE_STANDARD`*): Selects `ATR_SOURCE_STANDARD` or `ATR_SOURCE_HEIKIN_ASHI` (hybrid ATR source).
- **`InpSourcePrice`** (*default: `PRICE_CLOSE_STD`*): Global price source (7 Standard or 7 Synthetic Heikin Ashi prices).

### === Momentum Settings ===

- **`InpMomType`** (*default: `SQZ_MOM_SUPERSMOOTHER`*): Selects `SQZ_MOM_SUPERSMOOTHER`, `SQZ_MOM_ULTIMATESMOOTHER`, or `SQZ_MOM_LINREG`.
- **`InpMomPeriod`** (*default: `20`*): Smoothing or Linear Regression lookback period for the Momentum histogram.

### === Visual Settings - Momentum Histogram ===

- **`InpColorBullExp`** (*default: `clrLightSkyBlue`*): Bullish expanding bar color (`Color Index 0`).
- **`InpColorBullDec`** (*default: `clrDeepSkyBlue`*): Bullish decelerating bar color (`Color Index 1`).
- **`InpColorBearExp`** (*default: `clrOrangeRed`*): Bearish expanding bar color (`Color Index 2`).
- **`InpColorBearDec`** (*default: `clrCoral`*): Bearish decelerating bar color (`Color Index 3`).
- **`InpHistWidth`** (*default: `2`*): Histogram bar thickness.

### === Visual Settings - Squeeze Dots ===

- **`InpColorSqzOff`** (*default: `clrLime`*): Baseline dot color when Squeeze is fired / inactive (`Color Index 0`).
- **`InpColorSqzOn`** (*default: `clrRed`*): Baseline dot color when Squeeze is active (`Color Index 1`).
- **`InpDotSize`** (*default: `2`*): Baseline dot size (`ARROW 159`).

---

## 6. Quantitative Trading Playbooks

```text
┌────────────────────────────────────────────────────────────────────────┐
│                     EHLERS SQUEEZE PRO PLAYBOOKS                       │
├────────────────────────────────────────────────────────────────────────┤
│ 1. Classic Squeeze Fire:    Red dots transition to Lime dot (1.0 -> 0.0)│
│                             + Momentum expanding away from zero.       │
│ 2. Zero-Lag Turn Exit:      Exit or trail aggressively when Ultimate / │
│                             SuperSmoother histogram shifts to decel.   │
│ 3. RMS Micro-Squeeze:       BANDS_RMS_RESIDUAL detects low-noise       │
│                             pullback compressions inside live trends.  │
│ 4. MTF Squeeze Alignment:   Execute M15 Squeeze fires only in direction│
│                             of H1/H4 Ehlers Squeeze Momentum bias.     │
└────────────────────────────────────────────────────────────────────────┘
```

### 6.1. Playbook 1: Volatility Squeeze Fire Breakout

- **Setup:** `InpBandsMode = BANDS_CLASSIC_STDEV`, `InpMomType = SQZ_MOM_SUPERSMOOTHER`, `InpPeriod = 20`, `InpBandPeriod = 20`, `InpAtrPeriod = 20`.
- **Execution:** Wait for a compression cluster of at least 4–6 consecutive Red dots (`Color Index = 1.0`). Enter on the first closed bar printing a **Lime dot** (`Color Index = 0.0`) aligned with expanding positive (`clrLightSkyBlue`) or expanding negative (`clrOrangeRed`) momentum.

### 6.2. Playbook 2: Momentum Deceleration Trailing Exit

- **Setup:** `InpMomType = SQZ_MOM_ULTIMATESMOOTHER`.
- **Execution:** Because UltimateSmoother removes recursive lag, the transition from `clrLightSkyBlue` (`0.0`) to `clrDeepSkyBlue` (`1.0`)—or `clrOrangeRed` (`2.0`) to `clrCoral` (`3.0`)—provides an early warning to tighten stops or scale out before a deep retracement develops.

### 6.3. Playbook 3: RMS Trend-Continuation Compression

- **Setup:** `InpBandsMode = BANDS_RMS_RESIDUAL`, `InpEBMult = 2.0–2.2`, `InpECMult = 1.5`.
- **Execution:** During established directional trends, RMS bands narrow rapidly during brief flag pauses (`Red` dots) while price holds above/below the centerline. Trade the subsequent Lime dot firing in the dominant trend direction.

### 6.4. Playbook 4: Multi-Timeframe Squeeze Confluence

- **Setup:** Run an H1-calculated `Ehlers_Squeeze_Pro` (`InpTimeframe = PERIOD_H1`) alongside a native M15 `Ehlers_Squeeze_Pro`.
- **Rule:** Prioritize M15 Squeeze Fire signals when the H1 Momentum histogram is expanding in the same directional polarity (`Mom_H1 > 0` and rising for longs; `Mom_H1 < 0` and falling for shorts).

> **Risk & Testing Disclaimer:** This indicator implements mathematical volatility compression and digital signal processing logic strictly for analytical and research purposes. It does not guarantee profitability or risk-free trading. All strategies and automated systems built upon this indicator require thorough out-of-sample validation and forward testing; historical backtest results do not guarantee future performance.

---

## 7. Indicator Buffer Map & Developer API

**Ehlers Squeeze Pro** outputs 4 native buffers across 2 plots. Note that Plot 1 (`BufferSqueeze`) holds constant `0.0` baseline coordinates on valid bars, while the actual **Squeeze Active / Fired state resides in Buffer `3` (`BufferSqueezeColors`)**.

### Output Buffer Indexing

| Buffer Index | Identifier | Buffer Type | Plot | Values & Meaning |
| :---: | :--- | :---: | :---: | :--- |
| **0** | `BufferMom` | `INDICATOR_DATA` | Plot 0 | Smoothed Ehlers Momentum Histogram value (`0.0` during warmup) |
| **1** | `BufferMomColor` | `INDICATOR_COLOR_INDEX` | Plot 0 | `0.0` = Bull Exp, `1.0` = Bull Dec, `2.0` = Bear Exp, `3.0` = Bear Dec |
| **2** | `BufferSqueeze` | `INDICATOR_DATA` | Plot 1 | Zero-line anchor (`0.0` on valid bars, `EMPTY_VALUE` during warmup) |
| **3** | `BufferSqueezeColors` | `INDICATOR_COLOR_INDEX` | Plot 1 | `0.0` = Squeeze Fired / Inactive (Lime), `1.0` = Squeeze Active (Red) |

*All buffers strictly maintain non-series chronological ordering internally (`ArraySetAsSeries = false`), with the live bar at `rates_total - 1`.*

### Expert Advisor / Scanner Integration (`iCustom`)

```mql5
//--- Create handle for Native or MTF Ehlers Squeeze Pro
int handle = iCustom(_Symbol, _Period, "Ehlers_Squeeze_Pro",
                     PERIOD_CURRENT,             // InpTimeframe
                     SUPERSMOOTHER,              // InpSmootherType
                     20,                         // InpPeriod
                     BANDS_CLASSIC_STDEV,        // InpBandsMode
                     20,                         // InpBandPeriod
                     2.0,                        // InpEBMult
                     20,                         // InpAtrPeriod
                     1.5,                        // InpECMult
                     ATR_SOURCE_STANDARD,        // InpAtrSource
                     PRICE_CLOSE_STD,            // InpSourcePrice
                     SQZ_MOM_SUPERSMOOTHER,      // InpMomType
                     20                          // InpMomPeriod
                     // ... visual parameters fall back to defaults
                    );

if(handle == INVALID_HANDLE)
  {
   Print("Critical Error: Failed to create Ehlers_Squeeze_Pro handle.");
   return;
  }

//--- Read latest finalized (closed bar) Momentum, Momentum Color, and Squeeze State
double mom_val[], mom_col[], sqz_col[];
ArraySetAsSeries(mom_val, true);
ArraySetAsSeries(mom_col, true);
ArraySetAsSeries(sqz_col, true);

if(CopyBuffer(handle, 0, 1, 2, mom_val) == 2 &&
   CopyBuffer(handle, 1, 1, 2, mom_col) == 2 &&
   CopyBuffer(handle, 3, 1, 2, sqz_col) == 2)
  {
   double mom_curr     = mom_val[0]; // Closed bar (Bar 1)
   double mom_col_curr = mom_col[0]; // 0=BullExp, 1=BullDec, 2=BearExp, 3=BearDec
   double sqz_curr     = sqz_col[0]; // 0.0 = Lime (Fired), 1.0 = Red (Active)
   double sqz_prev     = sqz_col[1]; // Previous closed bar (Bar 2)

   // Example Strategy: Squeeze Fire Long (Red -> Lime transition with Bullish Expanding Momentum)
   if(sqz_prev == 1.0 && sqz_curr == 0.0 && mom_curr > 0.0 && mom_col_curr == 0.0)
     {
      // Execute Long Volatility Breakout Entry
     }
  }
```
