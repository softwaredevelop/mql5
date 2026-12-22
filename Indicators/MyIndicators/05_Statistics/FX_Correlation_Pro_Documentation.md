# FX Correlation Pro (v2.00)

## Institutional FX-Specific Rolling Pearson Correlation Oscillator Against Custom/Synthetic USD Benchmarks or EW7 Index

**Enterprise Apex Edition — Dual Benchmark Source, Auto USD Orientation & Zero-Drift Chan O(1) Engine for MetaTrader 5*

---

## 1. Executive Summary & Architecture Overview

**FX Correlation Pro (v2.00)** is the specialized Forex rolling Pearson correlation ($r$) oscillator of the Professional MQL5 Suite. Built on **`FX_Correlation_Calculator.mqh (v2.00)`**, it measures real-time linear co-movement between the chart symbol and either **any user-specified Custom/Synthetic benchmark symbol** (such as `USD_EW5`, `USD_EW7`, `USD_BBDXY`, `DXY`, or `USDOLLAR`) or the built-in 24/5 **Equal-Weighted 7-Pair G8 USD Index** (`CUSDIndexCalculator`).

While **FX Beta Pro** measures the *magnitude* (slope) of sensitivity and **FX Alpha Pro** measures *excess return*, **FX Correlation Pro** measures the **statistical tightness and stability** ($r \in [-1.0, +1.0]$) of the relationship—telling you instantly whether a currency pair is faithfully tracking broad USD flows or decoupling due to idiosyncratic local catalysts.

```text
┌────────────────────────────────────────────────────────────────────────┐
│             FX CORRELATION PRO (v2.00) ARCHITECTURAL OVERVIEW          │
├────────────────────────────────────────────────────────────────────────┤
│ 1. Dual Benchmark Source      • FX_BENCH_CUSTOM_SYMBOL (e.g. USD_EW5)  │
│    (ENUM_FX_BENCH_SOURCE)     • FX_BENCH_EW7_INTERNAL (7-Pair G8 Basket)│
├────────────────────────────────────────────────────────────────────────┤
│ 2. Auto USD Orientation       • Inspects Base/Profit currency metadata │
│    (FX_ORIENT_ALIGNED)        • Preserves true negative correlation flips│
├────────────────────────────────────────────────────────────────────────┤
│ 3. Dual Series Modes          • FX_CORR_LOG_RETURNS (Noise-Stationary) │
│    (ENUM_FX_CORR_DATA_MODE)   • FX_CORR_RAW_PRICE (Level Alignment)    │
├────────────────────────────────────────────────────────────────────────┤
│ 4. Zero-Drift Chan O(1) Math  • Exact 2-pass centered closed-bar math  │
│                               • Chan (N-1)+1 identity + [-1,+1] clamp  │
├────────────────────────────────────────────────────────────────────────┤
│ 5. 2026 MTF Fast-Path Protocol• Unified EnsureDataReady() + 2-pointer  │
│                                 sweep + ArrayBsearch live snapping     │
└────────────────────────────────────────────────────────────────────────┘
```

---

## 2. Mathematical Foundations: Rolling Pearson $r$ & Chan O(1)

```text
   BENCHMARK SERIES (Custom Symbol or EW7 USD)     TARGET FX SYMBOL (_Symbol)
                        │                                      │
                        ▼                                      ▼
          X[t] = ln(B[t]/B[t-1]) or B[t]         Y[t] = sign * (ln(P[t]/P[t-1]) or P[t])
                        │                                      │
                        └──────────────────┬───────────────────┘
                                           ▼
              Closed Bars: Exact 2-Pass Centered Sxy / sqrt(Sxx * Syy)
              Live Ticks:  Chan O(1) Parallel Update using anchored (N-1) state
                                           │
                                           ▼
               Clamped r[t] in [-1.0, +1.0] (EMPTY_VALUE if Sxx/Syy <= 1e-16)
```

### 2.1. Observation Series & Pair Orientation Sign

Depending on `InpDataMode`:

- **`FX_CORR_LOG_RETURNS` (default, statistically stationary):**
  $$X_t = \ln\left(\frac{B_t}{B_{t-1}}\right), \qquad Y_t = \text{sign} \cdot \ln\left(\frac{P_t}{P_{t-1}}\right)$$
- **`FX_CORR_RAW_PRICE` (level-based co-movement detrended by window mean):**
  $$X_t = B_t, \qquad Y_t = \text{sign} \cdot P_t$$

When `InpOrientMode = FX_ORIENT_ALIGNED` (designed for USD-strength benchmarks such as `USD_EW5`, `USD_EW7`, `USD_BBDXY`, `DXY`, `USDOLLAR`):

$$\text{sign} = \begin{cases} -1.0, & \text{if } \text{QuoteCurrency} = \text{USD} \text{ (e.g., EURUSD, GBPUSD, AUDUSD, NZDUSD, XAUUSD)} \\ +1.0, & \text{if } \text{BaseCurrency} = \text{USD} \text{ or non-USD cross (e.g., USDJPY, USDCHF, EURJPY)} \end{cases}$$

When `InpOrientMode = FX_ORIENT_RAW` (recommended for raw chart polarity or non-USD synthetic benchmarks), $\text{sign} = +1.0$ unconditionally.

### 2.2. Two-Pass Centered Pearson Correlation & Numerical Guards

Over a rolling lookback window of $N = \text{InpCorrPeriod}$ observations ($N \ge 3$):

$$S_{xx} = \sum_{j=0}^{N-1} (X_{t-j} - \bar{X}_t)^2, \qquad S_{yy} = \sum_{j=0}^{N-1} (Y_{t-j} - \bar{Y}_t)^2, \qquad S_{xy} = \sum_{j=0}^{N-1} (X_{t-j} - \bar{X}_t)(Y_{t-j} - \bar{Y}_t)$$

$$r_t = \text{clamp}\left(\frac{S_{xy}}{\sqrt{S_{xx} \cdot S_{yy}}},\; -1.0,\; +1.0\right)$$

**Degenerate Variance Guard:** Whenever $S_{xx} \le 1.0 \times 10^{-16}$, $S_{yy} \le 1.0 \times 10^{-16}$, or $\sqrt{S_{xx} S_{yy}} \le 1.0 \times 10^{-16}$ (flat benchmark or flat target series), division is skipped and `EMPTY_VALUE` is returned cleanly.

### 2.3. Zero-Drift Chan $O(1)$ Live-Tick Identity

At every new bar opening, the engine caches the exact centered sums over the $N - 1$ finalized closed bars: $\bar{x}_{N-1}, \bar{y}_{N-1}, S_{xx}, S_{xy}, S_{yy}$. On intra-bar ticks, the forming observation $(X_{\text{live}}, Y_{\text{live}})$ is folded in using Chan’s identity in $O(1)$ time:

$$\delta_x = X_{\text{live}} - \bar{x}_{N-1}, \qquad \delta_y = Y_{\text{live}} - \bar{y}_{N-1}$$

$$S_{xx,\text{live}} = S_{xx} + \frac{N-1}{N}\,\delta_x^2, \qquad S_{xy,\text{live}} = S_{xy} + \frac{N-1}{N}\,\delta_x\,\delta_y, \qquad S_{yy,\text{live}} = S_{yy} + \frac{N-1}{N}\,\delta_y^2$$

$$r_{\text{live}} = \text{clamp}\left(\frac{S_{xy,\text{live}}}{\sqrt{S_{xx,\text{live}} \cdot S_{yy,\text{live}}}},\; -1.0,\; +1.0\right)$$

---

## 3. Regime Classification & Configuration Matrices

### 3.1. 5-Zone Correlation Strength Matrix (`FX_CORR_COLOR_REGIME`)

Let $L_{\text{strong}} = \text{InpStrongLevel}$ (default `0.70`) and $L_{\text{weak}} = \text{InpWeakLevel}$ (default `0.30`):

| Color Index | Condition | Default Color | Quantitative Regime Interpretation |
| :---: | :--- | :---: | :--- |
| **0** | $-L_{\text{weak}} < r_t < +L_{\text{weak}}$ | `clrDarkGray` | Uncorrelated / Idiosyncratic dead zone |
| **1** | $+L_{\text{weak}} \le r_t < +L_{\text{strong}}$ | `clrMediumSeaGreen` | Moderate positive benchmark tracking |
| **2** | $r_t \ge +L_{\text{strong}}$ | `clrDodgerBlue` | Strong positive lock-step synchronization |
| **3** | $-L_{\text{strong}} < r_t \le -L_{\text{weak}}$ | `clrCoral` | Moderate inverse correlation |
| **4** | $r_t \le -L_{\text{strong}}$ | `clrCrimson` | Strong inverse decoupling against expected direction |

### 3.2. Benchmark Source, Data, Orientation & Color Modes

| Setting | Mode | Analytical Behavior |
| :--- | :--- | :--- |
| `InpBenchSource` | `FX_BENCH_CUSTOM_SYMBOL` (default) | Uses any typed symbol in `InpBenchmarkSymbol` (e.g., `USD_EW5`, `USD_BBDXY`, `DXY`, `USDOLLAR`). |
| `InpBenchSource` | `FX_BENCH_EW7_INTERNAL` | Uses the built-in 7-pair G8 Equal-Weighted USD Index (`CUSDIndexCalculator`). |
| `InpDataMode` | `FX_CORR_LOG_RETURNS` (default) | Computes correlation on stationary bar-to-bar logarithmic returns. |
| `InpDataMode` | `FX_CORR_RAW_PRICE` | Computes correlation on raw closing prices detrended by the rolling window mean. |
| `InpOrientMode` | `FX_ORIENT_ALIGNED` | Auto-flips USD-Quote pairs (`-1.0`) so normal USD linkage reads positive (`+0.75` to `+0.95`). |
| `InpOrientMode` | `FX_ORIENT_RAW` | Raw chart direction (`EURUSD` ~ `-0.90`, `USDJPY` ~ `+0.80` vs USD strength). |
| `InpColorMode` | `FX_CORR_COLOR_REGIME` | Full 5-zone strength coloring using `InpWeakLevel` and `InpStrongLevel`. |
| `InpColorMode` | `FX_CORR_COLOR_SIGN` | Binary split: Positive (`Color Index 1`) vs Negative (`Color Index 3`). |
| `InpColorMode` | `FX_CORR_COLOR_SINGLE` | Uniform single-color curve (`InpColorSingle`). |

---

## 4. Enterprise MTF Fast-Path & Two-Pointer Sync Protocol

When projecting higher-timeframe FX Correlation onto a lower-timeframe execution chart (`InpTimeframe > Period()`), or aligning a custom benchmark symbol:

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

1. **Unified Source Readiness Guard (`CFXCorrelationCalculator::EnsureDataReady`):** Validates `_Symbol` (when MTF) plus either the single `InpBenchmarkSymbol` (in `FX_BENCH_CUSTOM_SYMBOL` mode) or all 7 USD basket pairs (in `FX_BENCH_EW7_INTERNAL` mode) via `CDataSync::EnsureHTFDataReady(...)`. `OnTimer()` polls once per second during cold startup and triggers `ChartRedraw(0)` on readiness.
2. **Custom Symbol Two-Pointer Alignment (`AcquireCustomBenchFull`):** Synchronizes benchmark `Close` values onto the target `ref_time[]` grid starting at `oldest_common = max(ref_time[history_start], bench_time[0])` via carry-forward pointers (`bench_time[ptr + 1] <= t`).
3. **Timestamp-Safe Live Updates:** `AcquireCustomBenchNewBar()` and `AcquireCustomBenchLiveTick()` enforce `r[k].time <= t_closed` and `r[k].time <= t_live`, ensuring intra-bar ticks emitted by `Benchmarks_LiveService` remain cleanly synchronized with bar boundaries.
4. **Live-Tick MTF RAM Snapping:** Intra-bar ticks update only `live_idx = g_htf_count - 1` via Chan’s $O(1)$ formula and vector-assign the active forming LTF block located via $O(\log N)$ `ArrayBsearch()`.

---

## 5. Parameters Reference

### === Timeframe & History Settings ===

- **`InpTimeframe`** (*default: `PERIOD_CURRENT`*): Calculation timeframe (`PERIOD_CURRENT` or higher HTF `PERIOD_M15` to `PERIOD_MN1`).
- **`InpMaxBars`** (*default: `3000`*): Maximum lookback horizon (minimum enforced: `200`).

### === FX Correlation & Benchmark Settings ===

- **`InpCorrPeriod`** (*default: `20`*): Rolling correlation window length (minimum enforced: `3`).
- **`InpDataMode`** (*default: `FX_CORR_LOG_RETURNS`*): Selects `FX_CORR_LOG_RETURNS` or `FX_CORR_RAW_PRICE`.
- **`InpOrientMode`** (*default: `FX_ORIENT_ALIGNED`*): Selects `FX_ORIENT_ALIGNED` (Auto USD Base/Quote normalization) or `FX_ORIENT_RAW`.
- **`InpBenchSource`** (*default: `FX_BENCH_CUSTOM_SYMBOL`*): Selects `FX_BENCH_CUSTOM_SYMBOL` (typed symbol) or `FX_BENCH_EW7_INTERNAL` (built-in 7-pair basket).
- **`InpBenchmarkSymbol`** (*default: `"USD_EW5"`*): Name of the Custom/Synthetic or broker benchmark symbol (used when `InpBenchSource = FX_BENCH_CUSTOM_SYMBOL`, e.g., `"USD_EW5"`, `"USD_BBDXY"`, `"DXY"`, `"USDOLLAR"`).

### === Built-In EW7 Basket Symbols (Only if EW7_INTERNAL) ===

- **`InpSymbolPrefix`** (*default: `""`*): Broker symbol prefix (e.g., `"FX:"`).
- **`InpSymbolSuffix`** (*default: `""`*): Broker symbol suffix (e.g., `".m"`, `".raw"`).
- **`InpSymEURUSD` .. `InpSymUSDCAD`**: Base names for the 7 major USD basket constituents (`EURUSD`, `GBPUSD`, `AUDUSD`, `NZDUSD`, `USDJPY`, `USDCHF`, `USDCAD`).

### === Visual Settings - Correlation Curve ===

- **`InpFixScale`** (*default: `true`*): Locks subwindow Y-axis bounds strictly to `[-1.05 .. +1.05]`.
- **`InpColorMode`** (*default: `FX_CORR_COLOR_REGIME`*): Selects `FX_CORR_COLOR_REGIME`, `FX_CORR_COLOR_SIGN`, or `FX_CORR_COLOR_SINGLE`.
- **`InpStrongLevel`** (*default: `0.70`*): Strong correlation threshold (`0.10 <= Strong <= 1.00`).
- **`InpWeakLevel`** (*default: `0.30`*): Uncorrelated dead-zone threshold (`0.00 <= Weak <= Strong`).
- **`InpLineStyle`** (*default: `STYLE_SOLID`*): Line stroke style.
- **`InpLineWidth`** (*default: `2`*): Line thickness.
- **`InpColorSingle`** (*default: `clrDodgerBlue`*): Color applied in `FX_CORR_COLOR_SINGLE` mode.
- **`InpColorNeutral`** (*default: `clrDarkGray`*): Uncorrelated zone color (`Color Index 0`).
- **`InpColorPosNorm`** (*default: `clrMediumSeaGreen`*): Positive moderate correlation color (`Color Index 1`).
- **`InpColorPosStrong`** (*default: `clrDodgerBlue`*): Positive strong correlation color (`Color Index 2`).
- **`InpColorNegNorm`** (*default: `clrCoral`*): Negative moderate correlation color (`Color Index 3`).
- **`InpColorNegStrong`** (*default: `clrCrimson`*): Negative strong correlation color (`Color Index 4`).

### === Reference Level Lines ===

- **`InpShowRefLevels`** (*default: `true`*): Toggles `+InpStrongLevel`, `0.0`, and `-InpStrongLevel` horizontal lines.
- **`InpLevelColor`** (*default: `clrDarkGray`*): Uniform color for reference lines.
- **`InpLevelStyle`** (*default: `STYLE_DOT`*): Uniform line style for reference lines.

---

## 6. Quantitative Trading Playbooks

```text
┌────────────────────────────────────────────────────────────────────────┐
│                   FX CORRELATION PRO (v2.00) PLAYBOOKS                 │
├────────────────────────────────────────────────────────────────────────┤
│ 1. USD Macro Gate (>= +0.70):  Only trade USD-benchmark setups when    │
│                                Aligned Correlation >= +0.70 (Blue).    │
│ 2. Decoupling Stand-Aside:     Gray zone (-0.30 < r < +0.30) warns of  │
│                                local pair noise; skip USD-driven rules.│
│ 3. Inverse Haven Flip (<= -0.7):Red/Coral readings on USDJPY/USDCHF    │
│                                mark acute safe-haven cross-flows.      │
│ 4. Dual-Timescale Confirmation:Align M15 entries with H1/H4 Correlation│
│                                regime stability against USD_EW5.       │
└────────────────────────────────────────────────────────────────────────┘
```

### 6.1. Playbook 1: High-Confidence USD Factor Synchronization (`r >= +0.70`)

- **Setup:** `InpBenchSource = FX_BENCH_CUSTOM_SYMBOL`, `InpBenchmarkSymbol = "USD_EW5"`, `InpDataMode = FX_CORR_LOG_RETURNS`, `InpOrientMode = FX_ORIENT_ALIGNED`.
- **Logic:** Pair `FX_Correlation_Pro` with `FX_Beta_Pro` and `FX_Alpha_Pro`. Execute USD-driven breakout strategies strictly while `BufferCorr >= +0.70` (`clrDodgerBlue`), ensuring that regression Beta and Alpha estimates are statistically tight rather than noisy artifacts.

### 6.2. Playbook 2: Idiosyncratic Catalyst / News Filter (`-0.30 < r < +0.30`)

- **Logic:** When correlation drops into the gray dead zone ahead of or following local CPI/central-bank releases, the pair is trading independently of the broad USD basket. Disable USD-correlated EAs or tighten risk until alignment returns.

### 6.3. Playbook 3: Portfolio Diversification & Exposure Guard

- **Logic:** Avoid opening simultaneous same-direction USD trades across 3–4 pairs that all read `r >= +0.85` against `USD_EW5`—they behave mathematically as a single concentrated USD position, multiplying portfolio drawdown risk.

### 6.4. Playbook 4: Multi-Timeframe Correlation Regime Check

- Attach an **H1** or **H4 `FX_Correlation_Pro`** (`InpTimeframe = PERIOD_H1`) onto an **M15** chart to distinguish brief intraday correlation dips from structural macro regime shifts.

> **Risk & Testing Disclaimer:** This indicator implements rolling Pearson correlation mathematics strictly for analytical and research purposes. It does not guarantee profitability or risk-free trading. Correlation regimes can break down abruptly during macroeconomic shocks. All strategies and automated systems built upon this indicator require thorough historical backtesting and out-of-sample validation prior to live deployment.

---

## 7. Indicator Buffer Map & Developer API

**FX Correlation Pro** outputs 2 native buffers bound to 1 plot, formatted to 3 decimal places (`INDICATOR_DIGITS = 3`).

### Output Buffer Indexing

| Buffer Index | Identifier | Buffer Type | Values & Meaning |
| :---: | :--- | :---: | :--- |
| **0** | `BufferCorr` | `INDICATOR_DATA` | Clamped Pearson correlation `[-1.0, +1.0]` (`EMPTY_VALUE` during warmup or flat variance) |
| **1** | `BufferCorrColor` | `INDICATOR_COLOR_INDEX` | `0.0` = Uncorrelated, `1.0` = Pos Moderate, `2.0` = Pos Strong, `3.0` = Neg Moderate, `4.0` = Neg Strong |

*All buffers strictly preserve non-series chronological ordering internally (`ArraySetAsSeries = false`), with the live bar at `rates_total - 1`.*

### Expert Advisor / Quantitative Integration (`iCustom`)

Notice that **`InpBenchSource`** (`6th` input) and **`InpBenchmarkSymbol`** (`7th` input) precede the built-in EW7 basket inputs:

```mql5
//--- Create handle for FX Correlation Pro (v2.00 - Custom/Synthetic Benchmark Mode)
int handle = iCustom(_Symbol, _Period, "FX_Correlation_Pro",
                     PERIOD_CURRENT,             // 1. InpTimeframe
                     3000,                       // 2. InpMaxBars
                     20,                         // 3. InpCorrPeriod
                     FX_CORR_LOG_RETURNS,        // 4. InpDataMode
                     FX_ORIENT_ALIGNED,          // 5. InpOrientMode
                     FX_BENCH_CUSTOM_SYMBOL,     // 6. InpBenchSource
                     "USD_EW5"                   // 7. InpBenchmarkSymbol (e.g. USD_EW5, USD_BBDXY, DXY)
                     // Remaining EW7 & visual parameters use defaults
                    );

if(handle == INVALID_HANDLE)
  {
   Print("Critical Error: Failed to create FX_Correlation_Pro handle.");
   return;
  }

//--- Read latest finalized (closed bar) Correlation value and regime color index
if(BarsCalculated(handle) < 30)
   return;

double corr_val[], corr_col[];
ArraySetAsSeries(corr_val, true);
ArraySetAsSeries(corr_col, true);

if(CopyBuffer(handle, 0, 1, 2, corr_val) == 2 &&
   CopyBuffer(handle, 1, 1, 2, corr_col) == 2)
  {
   double corr_curr = corr_val[0]; // Closed bar (Bar 1)
   double col_curr  = corr_col[0]; // 2.0 = Strong Positive (>= +0.70)

   if(corr_curr != EMPTY_VALUE)
     {
      // Example Strategy Gate: Require strong USD-benchmark synchronization
      if(col_curr == 2.0 && corr_curr >= 0.70)
        {
         // Pair is tightly synchronized with USD benchmark; proceed with USD-factor signal
        }
     }
  }
```
