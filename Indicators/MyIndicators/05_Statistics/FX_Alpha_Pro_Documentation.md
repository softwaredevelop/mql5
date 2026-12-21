# FX Alpha Pro (v3.00)

## Institutional FX-Specific Rolling Alpha Oscillator Against Custom/Synthetic USD Benchmarks or Equal-Weighted G8 Index

**Enterprise Apex Edition — Dual Benchmark Source, Triple Output Scales & Zero-Drift Chan O(1) Engine for MetaTrader 5*

---

## 1. Executive Summary & Architecture Overview

**FX Alpha Pro (v3.00)** is the specialized Forex-class active excess-return ($\alpha$) oscillator of the Professional MQL5 Suite. Built on **`FX_Alpha_Calculator.mqh (v3.00)`**, it isolates idiosyncratic currency outperformance beyond rolling benchmark Beta ($\beta$) against either **any user-specified Custom/Synthetic benchmark symbol** (such as `USD_EW5`, `USD_EW7`, `USD_BBDXY`, `DXY`, or `USDOLLAR`) or the built-in 24/5 **Equal-Weighted 7-Pair G8 USD Index** (`CUSDIndexCalculator`).

Where **FX Beta Pro** measures *how sensitive* an FX pair is to broad US Dollar fluctuations, **FX Alpha Pro** quantifies whether the symbol or its non-USD currency leg is genuinely outperforming or underperforming its benchmark expectation.

```text
┌────────────────────────────────────────────────────────────────────────┐
│                FX ALPHA PRO (v3.00) ARCHITECTURAL OVERVIEW             │
├────────────────────────────────────────────────────────────────────────┤
│ 1. Dual Benchmark Source      • FX_BENCH_CUSTOM_SYMBOL (e.g. USD_EW5)  │
│    (ENUM_FX_BENCH_SOURCE)     • FX_BENCH_EW7_INTERNAL (7-Pair G8 Basket)│
├────────────────────────────────────────────────────────────────────────┤
│ 2. Dual Directional Modes     • ALPHA_DIR_CHART: +Alpha = Long Edge    │
│                               • ALPHA_DIR_VS_USD: +Alpha = Non-USD Win │
├────────────────────────────────────────────────────────────────────────┤
│ 3. Triple Output Scales       • ALPHA_SCALE_CUM_PCT (Window Net %)     │
│                               • ALPHA_SCALE_BPS_BAR (Avg bps per bar)  │
│                               • ALPHA_SCALE_TSTAT_IR (Noise-Adjusted)  │
├────────────────────────────────────────────────────────────────────────┤
│ 4. Zero-Drift Chan O(1) Math  • Exact 2-pass centered closed-bar math  │
│                               • Chan (N-1)+1 identity for α, β, and RSS│
├────────────────────────────────────────────────────────────────────────┤
│ 5. 2026 MTF Fast-Path Protocol• Unified EnsureDataReady() + 2-pointer  │
│                                 sweep + ArrayBsearch live snapping     │
└────────────────────────────────────────────────────────────────────────┘
```

---

## 2. Mathematical Foundations: OLS Alpha, Residual Noise & Chan O(1)

```text
   BENCHMARK SERIES (Custom Symbol or EW7 USD)     TARGET FX SYMBOL (_Symbol)
                        │                                      │
                        ▼                                      ▼
            X[t] = ln(B[t] / B[t-1])                Y[t] = ln(P[t] / P[t-1])
                        │                                      │
                        └──────────────────┬───────────────────┘
                                           ▼
              β[t] = Sxy / Sxx,   α_bar[t] = (mean_Y - β[t] * mean_X) * out_sign
                                           │
               ┌───────────────────────────┼───────────────────────────┐
               ▼                           ▼                           ▼
        ALPHA_SCALE_CUM_PCT       ALPHA_SCALE_BPS_BAR        ALPHA_SCALE_TSTAT_IR
        N * α_bar * 100.0         α_bar * 10000.0           (α_bar * sqrt(N)) / σε
```

### 2.1. Log-Returns & Rolling Regression Alpha

Over a rolling window of $N = \text{InpAlphaPeriod}$ (enforced $N \ge 4$ so residual degrees of freedom $N - 2 \ge 2$), let $X_t = \ln(B_t / B_{t-1})$ be the benchmark log-return and $Y_t = \ln(P_t / P_{t-1})$ be the raw chart log-return. From the centered sample moments ($\bar{X}_t, \bar{Y}_t, S_{xx}, S_{xy}, S_{yy}$):

$$\beta_t = \frac{S_{xy}}{S_{xx}}, \qquad \alpha_{\text{bar}, t} = \left(\bar{Y}_t - \beta_t \bar{X}_t\right) \cdot \text{output\_sign}$$

**Understanding `ALPHA_DIR_CHART` vs `ALPHA_DIR_VS_USD`:**

- **`ALPHA_DIR_CHART` ($\text{output\_sign} = +1.0$ unconditionally):** Because $\beta_t$ carries the natural sign of the pair (`EURUSD` $\beta \approx -1.0$, `USDJPY` $\beta \approx +0.8$), the $-\beta_t \bar{X}_t$ term automatically resolves Base/Quote orientation in chart space. Positive Alpha always signals chart-upward outperformance (`BUY` edge); negative Alpha always signals chart-downward outperformance (`SELL` edge). Also recommended when comparing against non-USD benchmarks.
- **`ALPHA_DIR_VS_USD` ($\text{output\_sign} = -1.0$ for USD-Base pairs, $+1.0$ for USD-Quote pairs):** Intended for USD-strength benchmarks (`USD_EW5`, `USD_EW7`, `USD_BBDXY`, `DXY`, `USDOLLAR`). Flips USD-Base pairs (`USDJPY`, `USDCHF`, `USDCAD`) so that **positive Alpha consistently indicates strength of the non-USD currency leg** (`EUR`, `GBP`, `AUD`, `NZD`, `JPY`, `CHF`, `CAD`) relative to USD regardless of quotation order.

### 2.2. Output Scaling Formulas

1. **Cumulative Window Excess Return (`ALPHA_SCALE_CUM_PCT`):**
   $$A_{\text{cum}, t} = 100.0 \cdot N \cdot \alpha_{\text{bar}, t}$$
   Expresses total net outperformance accumulated across the $N$-bar rolling window directly in percent (`%`).

2. **Average Excess Return per Bar (`ALPHA_SCALE_BPS_BAR`):**
   $$A_{\text{bps}, t} = 10000.0 \cdot \alpha_{\text{bar}, t}$$
   Expresses average bar-by-bar Alpha in basis points (`1 bps = 0.01%`).

3. **Regression Alpha t-Statistic / Information Ratio (`ALPHA_SCALE_TSTAT_IR`):**
   Using the regression Residual Sum of Squares ($\text{RSS}_t$) and residual standard error ($\sigma_{\varepsilon, t}$):
   $$\text{RSS}_t = \max\left(0.0,\; S_{yy} - \beta_t S_{xy}\right), \qquad \sigma_{\varepsilon, t} = \sqrt{\frac{\text{RSS}_t}{N - 2}}$$
   $$t\text{-Stat}_t = \frac{\alpha_{\text{bar}, t} \cdot \sqrt{N}}{\sigma_{\varepsilon, t}}$$
   Divides excess return by idiosyncratic noise volatility—producing a scale-free statistical significance score across timeframes and volatility regimes.

### 2.3. Zero-Drift Chan $O(1)$ Live-Tick Identity & Boundary Guards

At each new bar, the engine caches the exact centered moments over the $N - 1$ finalized bars ($\bar{x}_{N-1}, \bar{y}_{N-1}, S_{xx}, S_{xy}, S_{yy}$). On live intra-bar ticks, all moments update in $O(1)$ time with zero loops:

$$\delta_x = X_{\text{live}} - \bar{x}_{N-1}, \qquad \delta_y = Y_{\text{live}} - \bar{y}_{N-1}$$
$$\bar{X} = \bar{x}_{N-1} + \frac{\delta_x}{N}, \qquad \bar{Y} = \bar{y}_{N-1} + \frac{\delta_y}{N}$$
$$S_{xx,\text{live}} = S_{xx} + \frac{N-1}{N}\delta_x^2, \quad S_{xy,\text{live}} = S_{xy} + \frac{N-1}{N}\delta_x\delta_y, \quad S_{yy,\text{live}} = S_{yy} + \frac{N-1}{N}\delta_y^2$$

Whenever $S_{xx} \le 1.0 \times 10^{-16}$ (degenerate benchmark variance) or $\sigma_{\varepsilon} \le 1.0 \times 10^{-12}$ in `t-Stat` mode, `EMPTY_VALUE` is emitted cleanly.

---

## 3. Regime Classification & Mode Comparison Matrices

### 3.1. 5-Zone Alpha Regime Matrix (`ALPHA_COLOR_REGIME`)

Let $L_{\text{high}} = \text{InpHighAlphaLvl}$ (default `0.25`) and $L_{\text{low}} = \text{InpLowAlphaLvl}$ (default `0.05`):

| Color Index | Condition | Default Color | Quantitative Regime Interpretation |
| :---: | :--- | :---: | :--- |
| **0** | $-L_{\text{low}} < \alpha_t < +L_{\text{low}}$ | `clrDarkGray` | Equilibrium / Noise (moves purely with benchmark Beta) |
| **1** | $+L_{\text{low}} \le \alpha_t < +L_{\text{high}}$ | `clrMediumSeaGreen` | Moderate positive excess return |
| **2** | $\alpha_t \ge +L_{\text{high}}$ | `clrDodgerBlue` | Strong positive Alpha breakout / outperformance |
| **3** | $-L_{\text{high}} < \alpha_t \le -L_{\text{low}}$ | `clrCoral` | Moderate negative excess return |
| **4** | $\alpha_t \le -L_{\text{high}}$ | `clrCrimson` | Strong negative Alpha breakdown / underperformance |

### 3.2. Benchmark Source, Direction, Scale & Plot Modes

| Setting | Mode | Analytical Behavior |
| :--- | :--- | :--- |
| `InpBenchSource` | `FX_BENCH_CUSTOM_SYMBOL` (default) | Uses any typed symbol in `InpBenchmarkSymbol` (e.g., `USD_EW5`, `USD_BBDXY`, `DXY`, `USDOLLAR`). |
| `InpBenchSource` | `FX_BENCH_EW7_INTERNAL` | Uses the built-in 7-pair G8 Equal-Weighted USD Index (`CUSDIndexCalculator`). |
| `InpDirMode` | `ALPHA_DIR_CHART` | `+Alpha` means chart-upward outperformance (`Long` edge); `-Alpha` means chart-downward (`Short` edge). |
| `InpDirMode` | `ALPHA_DIR_VS_USD` | Isolates non-USD currency strength uniformly across all USD pairs (`+Alpha` = strong non-USD currency). |
| `InpScaleMode` | `ALPHA_SCALE_CUM_PCT` | Rolling window net excess return in percent (`%`, 3 digits). Recommended thresholds: `0.25 / 0.05`. |
| `InpScaleMode` | `ALPHA_SCALE_BPS_BAR` | Average bar-by-bar excess return in basis points (`bps`, 3 digits). |
| `InpScaleMode` | `ALPHA_SCALE_TSTAT_IR` | Noise-normalized regression t-Statistic (2 digits). Recommended thresholds: `2.00 / 0.50`. |
| `InpPlotStyle` | `ALPHA_PLOT_HISTOGRAM` | Zero-centered colored impulse bars (`DRAW_COLOR_HISTOGRAM`, redundant `0.0` level omitted). |
| `InpPlotStyle` | `ALPHA_PLOT_LINE` | Continuous colored oscillator curve (`DRAW_COLOR_LINE`, includes `0.0` level). |

---

## 4. Enterprise MTF Fast-Path & Two-Pointer Sync Protocol

When projecting higher-timeframe FX Alpha onto a lower-timeframe execution chart (`InpTimeframe > Period()`), or aligning a custom benchmark symbol:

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

1. **Unified Source Readiness Daemon (`CFXAlphaCalculator::EnsureDataReady`):** Verifies `_Symbol` (if MTF) plus either the single `InpBenchmarkSymbol` (in `FX_BENCH_CUSTOM_SYMBOL` mode) or all 7 USD basket pairs (in `FX_BENCH_EW7_INTERNAL` mode) via `CDataSync::EnsureHTFDataReady(...)`. `OnTimer()` polls asynchronously once per second during cold startup and triggers `ChartRedraw(0)` on completion.
2. **Custom Symbol Two-Pointer Alignment (`AcquireCustomBenchFull`):** Synchronizes benchmark `Close` values onto the target `ref_time[]` grid starting at `oldest_common = max(ref_time[history_start], bench_time[0])` via carry-forward pointers (`bench_time[ptr + 1] <= t`).
3. **Timestamp-Safe Live Updates:** `AcquireCustomBenchNewBar()` and `AcquireCustomBenchLiveTick()` enforce `r[k].time <= t_closed` and `r[k].time <= t_live`, ensuring intra-bar ticks emitted by `Benchmarks_LiveService` stay strictly synchronized with bar boundaries.
4. **Live-Tick MTF Binary Snapping:** Intra-bar ticks recompute only `live_idx = g_htf_count - 1` via Chan’s $O(1)$ formulas and update only the active forming LTF block located with $O(\log N)$ `ArrayBsearch()`.

---

## 5. Parameters Reference

### === Timeframe & History Settings ===

- **`InpTimeframe`** (*default: `PERIOD_CURRENT`*): Calculation timeframe (`PERIOD_CURRENT` or higher HTF `PERIOD_M15` to `PERIOD_MN1`).
- **`InpMaxBars`** (*default: `3000`*): Maximum lookback horizon (minimum enforced: `200`).

### === FX Alpha & Benchmark Settings ===

- **`InpAlphaPeriod`** (*default: `20`*): Rolling OLS regression window of log-returns (minimum enforced: `4`).
- **`InpDirMode`** (*default: `ALPHA_DIR_CHART`*): Selects `ALPHA_DIR_CHART` or `ALPHA_DIR_VS_USD`.
- **`InpScaleMode`** (*default: `ALPHA_SCALE_CUM_PCT`*): Selects `ALPHA_SCALE_CUM_PCT`, `ALPHA_SCALE_BPS_BAR`, or `ALPHA_SCALE_TSTAT_IR`.
- **`InpBenchSource`** (*default: `FX_BENCH_CUSTOM_SYMBOL`*): Selects `FX_BENCH_CUSTOM_SYMBOL` (typed symbol) or `FX_BENCH_EW7_INTERNAL` (built-in 7-pair basket).
- **`InpBenchmarkSymbol`** (*default: `"USD_EW5"`*): Name of the Custom/Synthetic or broker benchmark symbol (used when `InpBenchSource = FX_BENCH_CUSTOM_SYMBOL`, e.g., `"USD_EW5"`, `"USD_BBDXY"`, `"DXY"`, `"USDOLLAR"`).

### === Built-In EW7 Basket Symbols (Only if EW7_INTERNAL) ===

- **`InpSymbolPrefix`** (*default: `""`*): Broker symbol prefix (e.g., `"FX:"`).
- **`InpSymbolSuffix`** (*default: `""`*): Broker symbol suffix (e.g., `".m"`, `".raw"`).
- **`InpSymEURUSD` .. `InpSymUSDCAD`**: Base names for the 7 major USD basket constituents (`EURUSD`, `GBPUSD`, `AUDUSD`, `NZDUSD`, `USDJPY`, `USDCHF`, `USDCAD`).

### === Visual Settings - Alpha Curve ===

- **`InpPlotStyle`** (*default: `ALPHA_PLOT_HISTOGRAM`*): Selects `ALPHA_PLOT_HISTOGRAM` or `ALPHA_PLOT_LINE`.
- **`InpColorMode`** (*default: `ALPHA_COLOR_REGIME`*): Selects `ALPHA_COLOR_REGIME`, `ALPHA_COLOR_SIGN`, or `ALPHA_COLOR_SINGLE`.
- **`InpHighAlphaLvl`** (*default: `0.25`*): Strong Alpha threshold (calibrate to `2.00` when using `ALPHA_SCALE_TSTAT_IR`).
- **`InpLowAlphaLvl`** (*default: `0.05`*): Noise dead-zone threshold (`0.0 <= Low < High`; calibrate to `0.50` for `tStat`).
- **`InpLineStyle`** (*default: `STYLE_SOLID`*): Line stroke style (`ALPHA_PLOT_LINE` mode).
- **`InpLineWidth`** (*default: `2`*): Line thickness / histogram bar width.
- **`InpColorSingle`** (*default: `clrDodgerBlue`*): Color applied when `InpColorMode = ALPHA_COLOR_SINGLE`.
- **`InpColorNeutral`** (*default: `clrDarkGray`*): Noise zone color (`Color Index 0`).
- **`InpColorPosNorm`** (*default: `clrMediumSeaGreen`*): Moderate positive Alpha color (`Color Index 1`).
- **`InpColorPosHigh`** (*default: `clrDodgerBlue`*): Strong positive Alpha color (`Color Index 2`).
- **`InpColorNegNorm`** (*default: `clrCoral`*): Moderate negative Alpha color (`Color Index 3`).
- **`InpColorNegHigh`** (*default: `clrCrimson`*): Strong negative Alpha color (`Color Index 4`).

### === Reference Level Lines ===

- **`InpShowRefLevels`** (*default: `true`*): Displays `+InpHighAlphaLvl` and `-InpHighAlphaLvl` (plus `0.0` in Line mode).
- **`InpLevelColor`** (*default: `clrDarkGray`*): Color of reference levels.
- **`InpLevelStyle`** (*default: `STYLE_DOT`*): Style of reference levels.

---

## 6. Quantitative Trading Playbooks

```text
┌────────────────────────────────────────────────────────────────────────┐
│                     FX ALPHA PRO (v3.00) PLAYBOOKS                     │
├────────────────────────────────────────────────────────────────────────┤
│ 1. Statistically Valid Alpha:  Use ALPHA_SCALE_TSTAT_IR; trade breakouts│
│                                only when |t-Stat| >= 2.0 (95% conf.).  │
│ 2. Portfolio-Exact Alpha:      Use USD_EW5 to isolate true currency    │
│                                edge against your 5 traded FX pairs.    │
│ 3. Cross-Currency Alpha Pair:  Under ALPHA_DIR_VS_USD, pair highest    │
│                                +Alpha currency vs lowest -Alpha one.   │
│ 4. MTF Alpha Bias Alignment:   Restrict M15 entries to direction of H1 │
│                                / H4 FX Alpha excess-return regime.     │
└────────────────────────────────────────────────────────────────────────┘
```

### 6.1. Playbook 1: Noise-Filtered Significance Filter (`ALPHA_SCALE_TSTAT_IR`)

- **Setup:** `InpScaleMode = ALPHA_SCALE_TSTAT_IR`, `InpBenchSource = FX_BENCH_CUSTOM_SYMBOL`, `InpBenchmarkSymbol = "USD_EW5"`, `InpHighAlphaLvl = 2.0`, `InpLowAlphaLvl = 0.5`.
- **Logic:** Because `t-Stat` scales excess return by its own residual noise, values between `-0.5` and `+0.5` (`clrDarkGray`) represent pure USD-driven noise. Sustained readings `>= +2.0` (`clrDodgerBlue`) confirm statistically significant upward idiosyncratic flow independent of the USD basket.

### 6.2. Playbook 2: Idiosyncratic Leader Confirmation (`ALPHA_DIR_CHART`)

- **Setup:** `InpScaleMode = ALPHA_SCALE_CUM_PCT`, `InpDirMode = ALPHA_DIR_CHART`.
- **Logic:** When a trend breakout triggers on `GBPUSD` or `AUDUSD`, verify `BufferAlpha > +0.05%` (`clrMediumSeaGreen` / `clrDodgerBlue`). Avoid longing pairs printing negative Alpha against `USD_EW5` even if price ticks higher briefly on a weak USD spike—those pairs are lagging the rest of your FX portfolio.

### 6.3. Playbook 3: Uniform Non-USD Currency Strength Isolation (`ALPHA_DIR_VS_USD`)

- **Setup:** Switch `InpDirMode = ALPHA_DIR_VS_USD` across major charts benchmarked against `USD_EW5` or `USD_BBDXY`.
- **Logic:** Every chart now displays the excess return of its non-USD currency leg (`EUR`, `GBP`, `AUD`, `JPY`, `CHF`) against USD. Comparing `EURUSD` Alpha (`+0.30%`) vs `USDJPY` Alpha (`-0.25%`) immediately identifies `EURJPY` (`Long`) as an asymmetric cross-pair candidate.

### 6.4. Playbook 4: Multi-Timeframe Alpha Regime Filtering

- **Setup:** Attach an H1-configured `FX_Alpha_Pro` (`InpTimeframe = PERIOD_H1`) onto an M15 execution chart.
- **Rule:** Allow M15 trend-continuation entries strictly when H1 Alpha holds outside the gray dead zone in the trade's direction.

> **Risk & Testing Disclaimer:** This indicator implements statistical ordinary least squares regression and excess-return mathematics strictly for analytical and research purposes. It does not guarantee profitability or risk-free trading. All strategies and automated systems built upon this indicator require thorough out-of-sample validation and forward testing; historical backtest results do not guarantee future performance.

---

## 7. Indicator Buffer Map & Developer API

**FX Alpha Pro** outputs 2 native buffers bound to 1 plot, formatted to 3 decimal places (`Cum%` / `bps`) or 2 decimal places (`t-Stat`).

### Output Buffer Indexing

| Buffer Index | Identifier | Buffer Type | Values & Meaning |
| :---: | :--- | :---: | :--- |
| **0** | `BufferAlpha` | `INDICATOR_DATA` | Rolling Alpha in selected scale (`EMPTY_VALUE` during warmup or degenerate variance/noise) |
| **1** | `BufferAlphaColor` | `INDICATOR_COLOR_INDEX` | `0.0` = Noise, `1.0` = Pos Normal, `2.0` = Pos Strong, `3.0` = Neg Normal, `4.0` = Neg Strong |

*All buffers strictly preserve non-series chronological ordering internally (`ArraySetAsSeries = false`), with the live bar at `rates_total - 1`.*

### Expert Advisor / Quantitative Integration (`iCustom`)

Notice that **`InpBenchSource`** (`6th` input) and **`InpBenchmarkSymbol`** (`7th` input) precede the built-in EW7 basket inputs:

```mql5
//--- Create handle for FX Alpha Pro (v3.00 - Custom/Synthetic Benchmark Mode)
int handle = iCustom(_Symbol, _Period, "FX_Alpha_Pro",
                     PERIOD_CURRENT,             // 1. InpTimeframe
                     3000,                       // 2. InpMaxBars
                     20,                         // 3. InpAlphaPeriod
                     ALPHA_DIR_CHART,            // 4. InpDirMode
                     ALPHA_SCALE_TSTAT_IR,       // 5. InpScaleMode
                     FX_BENCH_CUSTOM_SYMBOL,     // 6. InpBenchSource
                     "USD_EW5"                   // 7. InpBenchmarkSymbol (e.g. USD_EW5, USD_BBDXY, DXY)
                     // Remaining EW7 & visual parameters use defaults
                    );

if(handle == INVALID_HANDLE)
  {
   Print("Critical Error: Failed to create FX_Alpha_Pro handle.");
   return;
  }

//--- Read latest finalized (closed bar) Alpha value
if(BarsCalculated(handle) < 30)
   return;

double alpha_val[];
ArraySetAsSeries(alpha_val, true);

if(CopyBuffer(handle, 0, 1, 2, alpha_val) == 2)
  {
   double alpha_curr = alpha_val[0]; // Closed bar (Bar 1)

   if(alpha_curr != EMPTY_VALUE)
     {
      // Example Strategy Filter: Statistically significant positive Alpha (t-Stat >= +2.0)
      if(alpha_curr >= 2.0)
        {
         // Symbol exhibits strong chart-upward outperformance beyond USD exposure
        }
     }
  }
```
