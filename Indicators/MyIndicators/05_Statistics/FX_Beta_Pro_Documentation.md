# FX Beta Pro (v3.00)

## Institutional FX-Specific Rolling Beta Oscillator Against Custom/Synthetic USD Benchmarks or Equal-Weighted G8 Index

**Enterprise Apex Edition — Dual Benchmark Source, Auto USD Orientation & Zero-Drift Chan O(1) Engine for MetaTrader 5*

---

## 1. Executive Summary & Architecture Overview

**FX Beta Pro (v3.00)** is the specialized Forex-class rolling sensitivity ($\beta$) oscillator of the Professional MQL5 Suite. Built on **`FX_Beta_Calculator.mqh (v3.00)`**, it evaluates symbol sensitivity against either **any user-specified Custom/Synthetic benchmark symbol** (such as `USD_EW5`, `USD_EW7`, `USD_BBDXY`, `DXY`, or `USDOLLAR`) or the built-in 24/5 **Equal-Weighted 7-Pair G8 USD Index** (`CUSDIndexCalculator`).

It resolves the primary defects of naive rolling Beta implementations in MetaTrader 5:

1. **Base/Quote Inversion Distortion:** Forex pairs quote USD on opposite sides (`EURUSD` falls when USD rises, while `USDJPY` rises when USD rises). `FX_ORIENT_ALIGNED` inspects broker currency metadata (`SYMBOL_CURRENCY_BASE` / `SYMBOL_CURRENCY_PROFIT`) to align USD exposure into a unified direction while preserving true negative regime-inversion signals.
2. **Custom Benchmark Timestamp Gaps & Async Closes:** Two-Pointer chronological alignment handles missing rollover minutes or minor session close offsets cleanly, while **Chan’s Parallel Variance Identity** delivers $O(1)$ live-tick updates with zero numerical drift:

```text
┌────────────────────────────────────────────────────────────────────────┐
│                 FX BETA PRO (v3.00) ARCHITECTURAL OVERVIEW             │
├────────────────────────────────────────────────────────────────────────┤
│ 1. Dual Benchmark Source      • FX_BENCH_CUSTOM_SYMBOL (e.g. USD_EW5)  │
│    (ENUM_FX_BENCH_SOURCE)     • FX_BENCH_EW7_INTERNAL (7-Pair G8 Basket)│
├────────────────────────────────────────────────────────────────────────┤
│ 2. Auto USD Orientation       • Inspects Base/Profit currency metadata │
│    (FX_ORIENT_ALIGNED)        • Preserves true negative regime flips   │
├────────────────────────────────────────────────────────────────────────┤
│ 3. Zero-Drift Chan O(1) Math  • Exact 2-pass centered closed-bar math  │
│                               • Chan (N-1)+1 identity on live ticks    │
├────────────────────────────────────────────────────────────────────────┤
│ 4. 5-Zone Regime Palette      • Classifies High-Beta (>= 1.0), Normal, │
│                                 Decoupled (< 0.25), and Inverse regimes│
├────────────────────────────────────────────────────────────────────────┤
│ 5. 2026 MTF Fast-Path Protocol• Unified EnsureDataReady() + 2-pointer  │
│                                 sweep + ArrayBsearch live snapping     │
└────────────────────────────────────────────────────────────────────────┘
```

---

## 2. Mathematical Foundations: Rolling Beta & Chan O(1) Variance

```text
   BENCHMARK SERIES (Custom Symbol or EW7 USD)     TARGET FX SYMBOL (_Symbol)
                        │                                      │
                        ▼                                      ▼
            X[t] = ln(B[t] / B[t-1])             Y[t] = sign * ln(P[t] / P[t-1])
                        │                                      │
                        └──────────────────┬───────────────────┘
                                           ▼
              Closed Bars: Exact 2-Pass Centered Cov(X,Y) / Var(X) over N bars
              Live Ticks:  Chan O(1) Parallel Update using anchored (N-1) state
                                           │
                                           ▼
                      FX Beta[t] (EMPTY_VALUE if Var(X) <= 1.0e-16)
```

### 2.1. Log-Returns & Pair Orientation Sign

For each aligned bar $t \ge \text{first\_valid\_ret}$, benchmark and target logarithmic returns are computed as:

$$X_t = \ln\left(\frac{B_t}{B_{t-1}}\right), \qquad Y_t = \text{sign} \cdot \ln\left(\frac{P_t}{P_{t-1}}\right)$$

When `InpOrientMode = FX_ORIENT_ALIGNED` (intended for USD-strength benchmarks such as `USD_EW5`, `USD_EW7`, `USD_BBDXY`, `DXY`, `USDOLLAR`):

$$\text{sign} = \begin{cases} -1.0, & \text{if } \text{QuoteCurrency} = \text{USD} \text{ (e.g., EURUSD, GBPUSD, AUDUSD, NZDUSD, XAUUSD)} \\ +1.0, & \text{if } \text{BaseCurrency} = \text{USD} \text{ or non-USD cross (e.g., USDJPY, USDCHF, EURJPY)} \end{cases}$$

When `InpOrientMode = FX_ORIENT_RAW` (recommended when analyzing raw chart direction or non-USD synthetic benchmarks), $\text{sign} = +1.0$ unconditionally.

### 2.2. Two-Pass Centered Rolling Beta

Over a rolling lookback window of $N = \text{InpBetaPeriod}$ returns $[t - N + 1, t]$:

$$\bar{X}_t = \frac{1}{N} \sum_{j=0}^{N-1} X_{t-j}, \qquad \bar{Y}_t = \frac{1}{N} \sum_{j=0}^{N-1} Y_{t-j}$$

$$\beta_t = \frac{\sum_{j=0}^{N-1} (X_{t-j} - \bar{X}_t)(Y_{t-j} - \bar{Y}_t)}{\sum_{j=0}^{N-1} (X_{t-j} - \bar{X}_t)^2}$$

**Degenerate Variance Guard:** Whenever $\sum (X_{t-j} - \bar{X}_t)^2 \le 1.0 \times 10^{-16}$ (flat or illiquid benchmark window), division is skipped and `EMPTY_VALUE` is emitted cleanly.

### 2.3. Zero-Drift Chan $O(1)$ Live-Tick Identity

On every new bar opening, the engine caches the exact centered sums over the $N - 1$ finalized closed bars: $\bar{x}_{N-1}$, $\bar{y}_{N-1}$, $S_{xx}$, and $S_{xy}$. On subsequent intra-bar ticks, the forming bar return $(X_{\text{live}}, Y_{\text{live}})$ is folded in using Chan’s algebraic identity in $O(1)$ time:

$$\delta_x = X_{\text{live}} - \bar{x}_{N-1}, \qquad \delta_y = Y_{\text{live}} - \bar{y}_{N-1}$$

$$\beta_{\text{live}} = \frac{S_{xy} + \frac{N - 1}{N}\, \delta_x\, \delta_y}{S_{xx} + \frac{N - 1}{N}\, \delta_x^2}$$

This preserves exact 64-bit mathematical equivalence to a full two-pass recomputation with zero loops on live ticks.

---

## 3. Regime Classification & Configuration Matrices

### 3.1. 5-Zone Beta Sensitivity Matrix (`BETA_COLOR_REGIME`)

Let $L_{\text{high}} = \text{InpHighBetaLvl}$ (default `1.00`) and $L_{\text{low}} = \text{InpLowBetaLvl}$ (default `0.25`):

| Color Index | Condition | Default Color | Quantitative Regime Interpretation |
| :---: | :--- | :---: | :--- |
| **0** | $-L_{\text{low}} < \beta_t < +L_{\text{low}}$ | `clrDarkGray` | Neutral / Decoupled from benchmark |
| **1** | $+L_{\text{low}} \le \beta_t < +L_{\text{high}}$ | `clrMediumSeaGreen` | Normal positive sensitivity (defensive / low-beta) |
| **2** | $\beta_t \ge +L_{\text{high}}$ | `clrDodgerBlue` | High-Beta leader (amplified reaction to benchmark moves) |
| **3** | $-L_{\text{high}} < \beta_t \le -L_{\text{low}}$ | `clrCoral` | Moderate inverse / counter-benchmark regime |
| **4** | $\beta_t \le -L_{\text{high}}$ | `clrCrimson` | Strong inverse divergence against expected link |

### 3.2. Benchmark Source, Orientation & Color Modes

| Setting | Mode | Analytical Behavior |
| :--- | :--- | :--- |
| `InpBenchSource` | `FX_BENCH_CUSTOM_SYMBOL` (default) | Uses any typed symbol in `InpBenchmarkSymbol` (e.g., `USD_EW5`, `USD_BBDXY`, `DXY`, `USDOLLAR`). |
| `InpBenchSource` | `FX_BENCH_EW7_INTERNAL` | Uses the built-in 7-pair G8 Equal-Weighted USD Index (`CUSDIndexCalculator`). |
| `InpOrientMode` | `FX_ORIENT_ALIGNED` | Auto-flips USD-Quote pairs (`-1.0`) so normal USD linkage reads positive across all majors. |
| `InpOrientMode` | `FX_ORIENT_RAW` | Raw chart direction (`EURUSD` ~ `-1.0`, `USDJPY` ~ `+1.0` vs USD strength; also for non-USD benchmarks). |
| `InpColorMode` | `BETA_COLOR_REGIME` | Full 5-zone regime coloring using `InpLowBetaLvl` and `InpHighBetaLvl`. |
| `InpColorMode` | `BETA_COLOR_SIGN` | Binary split: Positive (`Color Index 1`) vs Negative (`Color Index 3`). |
| `InpColorMode` | `BETA_COLOR_SINGLE` | Uniform single-color curve (`InpColorSingle`). |

---

## 4. Enterprise MTF Fast-Path & Two-Pointer Sync Protocol

When projecting higher-timeframe FX Beta onto a lower-timeframe execution chart (`InpTimeframe > Period()`), or aligning a custom benchmark symbol:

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

1. **Unified Source Readiness Guard (`CFXBetaCalculator::EnsureDataReady`):** Validates `_Symbol` (when MTF) plus either the single `InpBenchmarkSymbol` (in `FX_BENCH_CUSTOM_SYMBOL` mode) or all 7 USD basket pairs (in `FX_BENCH_EW7_INTERNAL` mode) via `CDataSync::EnsureHTFDataReady(...)`. During asynchronous server downloads, `OnTimer()` polls once per second and triggers `ChartRedraw(0)` upon readiness.
2. **Custom Symbol Two-Pointer Alignment (`AcquireCustomBenchFull`):** Synchronizes benchmark `Close` values onto the target `ref_time[]` grid starting at `oldest_common = max(ref_time[history_start], bench_time[0])` via carry-forward pointers (`bench_time[ptr + 1] <= t`).
3. **Timestamp-Safe Live Updates:** Both `AcquireCustomBenchNewBar()` and `AcquireCustomBenchLiveTick()` enforce `r[k].time <= t_closed` and `r[k].time <= t_live`, ensuring intra-bar ticks emitted slightly earlier/later by `Benchmarks_LiveService` never introduce look-ahead or bar-boundary glitches.
4. **Live-Tick MTF RAM Snapping:** Intra-bar ticks update only `live_idx = g_htf_count - 1` via Chan’s $O(1)$ formula and vector-assign the active forming LTF block located via $O(\log N)$ `ArrayBsearch()`.

---

## 5. Parameters Reference

### === Timeframe & History Settings ===

- **`InpTimeframe`** (*default: `PERIOD_CURRENT`*): Calculation timeframe (`PERIOD_CURRENT` or higher HTF `PERIOD_M15` to `PERIOD_MN1`).
- **`InpMaxBars`** (*default: `3000`*): Maximum lookback horizon (minimum enforced: `200`).

### === FX Beta & Benchmark Settings ===

- **`InpBetaPeriod`** (*default: `20`*): Rolling lookback window of log-returns (minimum enforced: `3`).
- **`InpOrientMode`** (*default: `FX_ORIENT_ALIGNED`*): Selects `FX_ORIENT_ALIGNED` (Auto USD Base/Quote normalization) or `FX_ORIENT_RAW`.
- **`InpBenchSource`** (*default: `FX_BENCH_CUSTOM_SYMBOL`*): Selects `FX_BENCH_CUSTOM_SYMBOL` (typed symbol) or `FX_BENCH_EW7_INTERNAL` (built-in 7-pair basket).
- **`InpBenchmarkSymbol`** (*default: `"USD_EW5"`*): Name of the Custom/Synthetic or broker benchmark symbol (used when `InpBenchSource = FX_BENCH_CUSTOM_SYMBOL`, e.g., `"USD_EW5"`, `"USD_BBDXY"`, `"DXY"`, `"USDOLLAR"`).

### === Built-In EW7 Basket Symbols (Only if EW7_INTERNAL) ===

- **`InpSymbolPrefix`** (*default: `""`*): Broker symbol prefix (e.g., `"FX:"`).
- **`InpSymbolSuffix`** (*default: `""`*): Broker symbol suffix (e.g., `".m"`, `".raw"`).
- **`InpSymEURUSD` .. `InpSymUSDCAD`**: Base names for the 7 major USD basket constituents (`EURUSD`, `GBPUSD`, `AUDUSD`, `NZDUSD`, `USDJPY`, `USDCHF`, `USDCAD`).

### === Visual Settings - Beta Curve ===

- **`InpColorMode`** (*default: `BETA_COLOR_REGIME`*): Selects `BETA_COLOR_REGIME`, `BETA_COLOR_SIGN`, or `BETA_COLOR_SINGLE`.
- **`InpHighBetaLvl`** (*default: `1.00`*): High-Beta sensitivity threshold (`>= 1.00`).
- **`InpLowBetaLvl`** (*default: `0.25`*): Neutral / decoupled threshold (`0.0 <= Low < High`).
- **`InpLineStyle`** (*default: `STYLE_SOLID`*): Line stroke style.
- **`InpLineWidth`** (*default: `2`*): Line thickness.
- **`InpColorSingle`** (*default: `clrDodgerBlue`*): Color applied in `BETA_COLOR_SINGLE` mode.
- **`InpColorNeutral`** (*default: `clrDarkGray`*): Neutral / decoupled zone color (`Color Index 0`).
- **`InpColorPosNorm`** (*default: `clrMediumSeaGreen`*): Normal positive Beta color (`Color Index 1`).
- **`InpColorPosHigh`** (*default: `clrDodgerBlue`*): High-Beta color (`Color Index 2`).
- **`InpColorNegNorm`** (*default: `clrCoral`*): Moderate inverse Beta color (`Color Index 3`).
- **`InpColorNegHigh`** (*default: `clrCrimson`*): Strong inverse Beta color (`Color Index 4`).

### === Reference Level Lines ===

- **`InpShowRefLevels`** (*default: `true`*): Toggles `+1.0`, `0.0`, and `-1.0` horizontal reference lines.
- **`InpLevelColor`** (*default: `clrDarkGray`*): Uniform color for all three reference lines.
- **`InpLevelStyle`** (*default: `STYLE_DOT`*): Uniform line style applied to all three reference lines.

---

## 6. Quantitative Trading Playbooks

```text
┌────────────────────────────────────────────────────────────────────────┐
│                      FX BETA PRO (v3.00) PLAYBOOKS                     │
├────────────────────────────────────────────────────────────────────────┤
│ 1. Portfolio-Exact USD Beta:   Use USD_EW5 to measure unbiased Beta    │
│                                against your exact 5 traded FX pairs.   │
│ 2. High-Beta Leader Selection: Trade pairs with Aligned Beta >= 1.0    │
│                                when the USD benchmark breaks out.      │
│ 3. Decoupling Alert (< 0.25):  Gray zone signals idiosyncratic news    │
│                                driving the pair independently of USD.  │
│ 4. Risk-Off Inversion (< 0):   Negative Aligned Beta on USDJPY/USDCHF  │
│                                highlights safe-haven flow divergence.  │
└────────────────────────────────────────────────────────────────────────┘
```

### 6.1. Playbook 1: Portfolio-Exact Sensitivity Against `USD_EW5` vs. `USD_BBDXY`

- **Setup:** `InpBenchSource = FX_BENCH_CUSTOM_SYMBOL`, `InpBenchmarkSymbol = "USD_EW5"`, `InpOrientMode = FX_ORIENT_ALIGNED`.
- **Logic:** Unlike `DXY` (which carries a `57.6%` Euro weight and distorts `EURUSD` Beta upward), `USD_EW5` isolates equal `20%` sensitivity across your exact 5 traded pairs (`EURUSD, GBPUSD, AUDUSD, USDJPY, USDCHF`). Compare against `USD_BBDXY` to detect whether broad EM/CAD USD moves match G5 flows.

### 6.2. Playbook 2: High-Beta Breakout Targeting (`Beta >= 1.0`)

- **Logic:** When your synthetic USD benchmark (`USD_EW5`) begins a clean directional impulse, pairs printing Blue (`Beta >= 1.00`, e.g., `AUDUSD`) deliver amplified directional leverage per unit of USD movement.

### 6.3. Playbook 3: Idiosyncratic Decoupling & Safe-Haven Flips

- **Decoupling (`-0.25 < Beta < 0.25`):** Gray readings indicate local central-bank or currency-specific catalysts overpowering USD flows.
- **Inversion (`Beta < 0` in Aligned Mode):** On `USDJPY` or `USDCHF`, a sustained drop into Coral/Crimson signals safe-haven `JPY`/`CHF` demand decoupling from broad USD direction.

### 6.4. Playbook 4: Beta-Normalized Position Sizing

- Scale nominal position risk inversely by $\max(\beta_t, 0.5)$ across concurrent FX positions to equalize USD-factor exposure between low-Beta (`USDCHF`) and high-Beta (`AUDUSD`) pairs.

> **Risk & Testing Disclaimer:** This indicator implements statistical regression and risk-sensitivity mathematics strictly for analytical and research purposes. It does not guarantee profitability or risk-free trading. All strategies, sizing rules, and automated systems built upon this indicator require thorough out-of-sample validation and forward testing; historical backtest results do not guarantee future performance.

---

## 7. Indicator Buffer Map & Developer API

**FX Beta Pro** outputs 2 native buffers bound to 1 plot, formatted to 3 decimal places (`INDICATOR_DIGITS = 3`).

### Output Buffer Indexing

| Buffer Index | Identifier | Buffer Type | Values & Meaning |
| :---: | :--- | :---: | :--- |
| **0** | `BufferBeta` | `INDICATOR_DATA` | Rolling Beta value (`EMPTY_VALUE` during warmup or degenerate benchmark variance) |
| **1** | `BufferBetaColor` | `INDICATOR_COLOR_INDEX` | `0.0` = Neutral, `1.0` = Pos Normal, `2.0` = Pos High, `3.0` = Neg Normal, `4.0` = Neg High |

*All buffers strictly preserve non-series chronological ordering internally (`ArraySetAsSeries = false`), with the live bar at `rates_total - 1`.*

### Expert Advisor / Quantitative Integration (`iCustom`)

Notice that **`InpBenchSource`** (`5th` input) and **`InpBenchmarkSymbol`** (`6th` input) precede the built-in EW7 basket inputs:

```mql5
//--- Create handle for FX Beta Pro (v3.00 - Custom/Synthetic Benchmark Mode)
int handle = iCustom(_Symbol, _Period, "FX_Beta_Pro",
                     PERIOD_CURRENT,             // 1. InpTimeframe
                     3000,                       // 2. InpMaxBars
                     20,                         // 3. InpBetaPeriod
                     FX_ORIENT_ALIGNED,          // 4. InpOrientMode
                     FX_BENCH_CUSTOM_SYMBOL,     // 5. InpBenchSource
                     "USD_EW5"                   // 6. InpBenchmarkSymbol (e.g. USD_EW5, USD_BBDXY, DXY)
                     // Remaining EW7 & visual parameters use defaults
                    );

if(handle == INVALID_HANDLE)
  {
   Print("Critical Error: Failed to create FX_Beta_Pro handle.");
   return;
  }

//--- Read latest finalized (closed bar) Beta value and regime color index
if(BarsCalculated(handle) < 30)
   return;

double beta_val[], beta_col[];
ArraySetAsSeries(beta_val, true);
ArraySetAsSeries(beta_col, true);

if(CopyBuffer(handle, 0, 1, 2, beta_val) == 2 &&
   CopyBuffer(handle, 1, 1, 2, beta_col) == 2)
  {
   double beta_curr = beta_val[0]; // Closed bar (Bar 1)
   double col_curr  = beta_col[0]; // 2.0 = High-Beta (>= 1.0)

   if(beta_curr != EMPTY_VALUE)
     {
      // Example Strategy Filter: Only take USD-aligned momentum trades when High-Beta active
      if(col_curr == 2.0 && beta_curr >= 1.0)
        {
         // Symbol exhibits amplified sensitivity to broad USD moves
        }
     }
  }
```
