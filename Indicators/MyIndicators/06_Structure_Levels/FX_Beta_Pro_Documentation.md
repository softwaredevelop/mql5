# FX Beta Pro (v1.10)

## Institutional Single-Symbol Rolling Beta Oscillator Against Equal-Weighted G8 USD Index

**Enterprise Ultra Edition — Zero-Drift Chan O(1) Variance Engine for MetaTrader 5*

---

## 1. Executive Summary & Clean-Slate Architecture

**FX Beta Pro (v1.10)** measures the rolling systematic sensitivity ($\beta$) of the active chart symbol relative to the **Equal-Weighted 7-Pair G8 USD Index** (`CUSDIndexCalculator`) or an optional user-specified benchmark symbol (such as `DXY` or `BTCUSD`).

Designed as a focused, single-symbol quantitative building block, it resolves the two major flaws of naive rolling Beta implementations in MetaTrader 5:

1. **Base/Quote Inversion Distortion:** Forex pairs quote USD on opposite sides (`EURUSD` falls when USD rises, while `USDJPY` rises when USD rises). `FX_ORIENT_ALIGNED` automatically inspects broker currency metadata (`SYMBOL_CURRENCY_BASE` / `SYMBOL_CURRENCY_PROFIT`) to align USD exposure without destroying negative regime-inversion signals (unlike naive `MathAbs()`).
2. **Floating-Point Cancellation Drift:** Naive `sum += new - old` rolling loops accumulate floating-point precision drift on tiny intraday log-returns. **FX Beta Pro** computes exact two-pass centered variance/covariance on closed bars and applies **Chan’s Parallel Variance Identity** on live ticks for strict $O(1)$ speed with zero numerical drift:

```text
┌────────────────────────────────────────────────────────────────────────┐
│                    FX BETA PRO ARCHITECTURAL OVERVIEW                  │
├────────────────────────────────────────────────────────────────────────┤
│ 1. Benchmark Composition      • Embeds CUSDIndexCalculator (7-pair EW  │
│                                 USD basket) or Custom Symbol benchmark │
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
│ 5. 2026 MTF Fast-Path Protocol• Multi-symbol CDataSync daemon + 2-ptr  │
│                                 sweep + ArrayBsearch live snapping     │
└────────────────────────────────────────────────────────────────────────┘
```

---

## 2. Mathematical Foundations: Rolling Beta & Chan O(1) Variance

```text
   BENCHMARK (EW USD Index / Custom)          TARGET SYMBOL (_Symbol)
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

When `InpOrientMode = FX_ORIENT_ALIGNED` and the benchmark measures US Dollar strength (`BENCH_EW_USD_INDEX` or custom symbol containing `"DXY"` / `"USDX"`):

$$\text{sign} = \begin{cases} -1.0, & \text{if } \text{QuoteCurrency} = \text{USD} \text{ (e.g., EURUSD, GBPUSD, AUDUSD, NZDUSD, XAUUSD)} \\ +1.0, & \text{if } \text{BaseCurrency} = \text{USD} \text{ or non-USD cross (e.g., USDJPY, USDCHF, EURJPY)} \end{cases}$$

When `InpOrientMode = FX_ORIENT_RAW`, $\text{sign} = +1.0$ unconditionally, reflecting raw chart-direction sensitivity.

### 2.2. Two-Pass Centered Rolling Beta

Over a rolling lookback window of $N = \text{InpBetaPeriod}$ returns $[t - N + 1, t]$:

$$\bar{X}_t = \frac{1}{N} \sum_{j=0}^{N-1} X_{t-j}, \qquad \bar{Y}_t = \frac{1}{N} \sum_{j=0}^{N-1} Y_{t-j}$$

$$\beta_t = \frac{\sum_{j=0}^{N-1} (X_{t-j} - \bar{X}_t)(Y_{t-j} - \bar{Y}_t)}{\sum_{j=0}^{N-1} (X_{t-j} - \bar{X}_t)^2}$$

**Degenerate Variance Guard:** Whenever $\sum (X_{t-j} - \bar{X}_t)^2 \le 1.0 \times 10^{-16}$ (flat or illiquid benchmark window), division is skipped and `EMPTY_VALUE` is returned cleanly.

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
| **0** | $-L_{\text{low}} < \beta_t < +L_{\text{low}}$ | `clrDarkGray` | Neutral / Decoupled from USD benchmark |
| **1** | $+L_{\text{low}} \le \beta_t < +L_{\text{high}}$ | `clrMediumSeaGreen` | Normal positive USD sensitivity (defensive / low-beta) |
| **2** | $\beta_t \ge +L_{\text{high}}$ | `clrDodgerBlue` | High-Beta leader (amplified reaction to USD moves) |
| **3** | $-L_{\text{high}} < \beta_t \le -L_{\text{low}}$ | `clrCoral` | Moderate inverse / counter-benchmark regime |
| **4** | $\beta_t \le -L_{\text{high}}$ | `clrCrimson` | Strong inverse divergence against expected USD link |

### 3.2. Benchmark, Orientation & Color Modes

| Setting | Mode | Analytical Behavior |
| :--- | :--- | :--- |
| `InpBenchMode` | `BENCH_EW_USD_INDEX` | Compares target symbol against the unbiased 7-pair Equal-Weighted G8 USD Index. |
| `InpBenchMode` | `BENCH_CUSTOM_SYMBOL` | Compares target symbol against any broker symbol (e.g., `DXY`, `US500`, `BTCUSD`). |
| `InpOrientMode` | `FX_ORIENT_ALIGNED` | Auto-flips USD-Quote pairs (`-1.0`) so normal USD linkage reads positive across all majors. |
| `InpOrientMode` | `FX_ORIENT_RAW` | Raw chart direction (`EURUSD` ~ `-1.0`, `USDJPY` ~ `+1.0` vs USD strength). |
| `InpColorMode` | `BETA_COLOR_REGIME` | Full 5-zone regime coloring using `InpLowBetaLvl` and `InpHighBetaLvl`. |
| `InpColorMode` | `BETA_COLOR_SIGN` | Binary split: Positive (`Color Index 1`) vs Negative (`Color Index 3`). |
| `InpColorMode` | `BETA_COLOR_SINGLE` | Uniform single-color curve (`InpColorSingle`). |

---

## 4. Enterprise MTF Fast-Path Protocol

When projecting higher-timeframe Beta onto a lower-timeframe execution chart (`InpTimeframe > Period()`):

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

1. **Multi-Symbol Readiness Guard:** `EnsureAllDataReady()` validates the target symbol plus all 7 basket symbols (or the custom benchmark symbol) via `CDataSync::EnsureHTFDataReady(...)`. During asynchronous server downloads, `OnTimer()` polls once per second and triggers `ChartRedraw(0)` once all symbols are ready. If transient missing data occurs on live ticks (`prev_calculated > 0`), `OnCalculate()` returns `prev_calculated` rather than `0`, preserving existing plotted history.
2. **Atomic HTF Sync & Sweep:** On startup or HTF bar closure, `CopyRates()` pulls up to `InpMaxBars` HTF bars for `_Symbol`, executes `CFXBetaCalculator` on the HTF domain, and maps results onto LTF candles via an $O(N)$ **Two-Pointer Chronological Sweep**.
3. **Live-Tick RAM Snapping:** Intra-bar ticks update only `live_idx = g_htf_count - 1` via Chan’s $O(1)$ formula and vector-assign the active forming LTF block located via $O(\log N)$ `ArrayBsearch()`.

---

## 5. Parameters Reference

### === Timeframe & History Settings ===

- **`InpTimeframe`** (*default: `PERIOD_CURRENT`*): Calculation timeframe (`PERIOD_CURRENT` or higher HTF `PERIOD_M15` to `PERIOD_MN1`).
- **`InpMaxBars`** (*default: `3000`*): Maximum lookback horizon (minimum enforced: `200`).

### === Beta Core Settings ===

- **`InpBetaPeriod`** (*default: `20`*): Rolling lookback window of log-returns (minimum enforced: `3`).
- **`InpBenchMode`** (*default: `BENCH_EW_USD_INDEX`*): Selects `BENCH_EW_USD_INDEX` or `BENCH_CUSTOM_SYMBOL`.
- **`InpCustomBench`** (*default: `"DXY"`*): Custom benchmark symbol name when `InpBenchMode = BENCH_CUSTOM_SYMBOL`.
- **`InpOrientMode`** (*default: `FX_ORIENT_ALIGNED`*): Selects `FX_ORIENT_ALIGNED` (Auto USD Base/Quote normalization) or `FX_ORIENT_RAW`.

### === Forex Basket Symbols (When EW USD Index Active) ===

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
│                       FX BETA PRO PLAYBOOKS                            │
├────────────────────────────────────────────────────────────────────────┤
│ 1. High-Beta Leader Selection: Trade pairs with Aligned Beta >= 1.0    │
│                                when EW USD Index breaks out cleanly.   │
│ 2. Decoupling Alert (< 0.25):  Gray zone signals idiosyncratic news    │
│                                driving the pair independently of USD.  │
│ 3. Risk-Off Inversion (< 0):   Negative Aligned Beta on USDJPY/USDCHF  │
│                                highlights safe-haven flow divergence.  │
│ 4. Beta-Adjusted Lot Sizing:   Scale position volume inversely by Beta │
│                                to equalize USD-factor risk per trade.  │
└────────────────────────────────────────────────────────────────────────┘
```

### 6.1. Playbook 1: High-Beta Breakout Targeting (`Beta >= 1.0`)

- **Setup:** `InpOrientMode = FX_ORIENT_ALIGNED`, `InpBetaPeriod = 20`.
- **Logic:** When the Equal-Weighted USD Index begins a clean directional impulse, pairs printing Blue (`Beta >= 1.00`, e.g., `AUDUSD` or `NZDUSD` at `1.25–1.50`) deliver the highest directional leverage per unit of USD movement.

### 6.2. Playbook 2: Idiosyncratic Decoupling Detection (`-0.25 < Beta < 0.25`)

- **Logic:** When a major pair drops into the gray decoupled zone (e.g., `GBPUSD` ahead of a Bank of England rate decision), USD-driven trading rules lose predictive edge because local currency flows dominate price action. Stand aside or apply pair-specific catalysts.

### 6.3. Playbook 3: Safe-Haven Regime Flip Detection (`Beta < 0` in Aligned Mode)

- **Logic:** Under `FX_ORIENT_ALIGNED`, `USDJPY` and `USDCHF` normally maintain positive Beta (`+0.5` to `+1.2`). A sustained shift below `0.0` (`clrCoral` / `clrCrimson`) indicates that risk-off safe-haven flows into `JPY` or `CHF` are overpowering broad USD dynamics.

### 6.4. Playbook 4: Volatility-Normalized Position Sizing

- **Quantitative Sizing Concept:** To equalize exposure to broad USD shocks across concurrent positions, scale nominal position risk by $1 / \max(\beta_t, 0.5)$ rather than assigning identical lot sizes to low-Beta (`USDCHF` $\beta \approx 0.70$) and high-Beta (`AUDUSD` $\beta \approx 1.35$) pairs.

> **Risk & Testing Disclaimer:** This indicator implements statistical regression and risk-sensitivity mathematics strictly for analytical and research purposes. It does not guarantee profitability or risk-free trading. All strategies, sizing rules, and automated systems built upon this indicator require thorough out-of-sample validation and forward testing; historical backtest results do not guarantee future performance.

---

## 7. Indicator Buffer Map & Developer API

**FX Beta Pro** outputs 2 native buffers bound to 1 plot, formatted to 3 decimal places (`INDICATOR_DIGITS = 3`).

### Output Buffer Indexing

| Buffer Index | Identifier | Buffer Type | Values & Meaning |
| :---: | :--- | :---: | :--- |
| **0** | `BufferBeta` | `INDICATOR_DATA` | Rolling Beta value (`EMPTY_VALUE` during warmup or degenerate benchmark variance) |
| **1** | `BufferBetaColor` | `INDICATOR_COLOR_INDEX` | `0.0` = Neutral, `1.0` = Pos Normal, `2.0` = Pos High, `3.0` = Neg Normal, `4.0` = Neg High |

*All buffers strictly maintain non-series chronological ordering internally (`ArraySetAsSeries = false`), with the live bar at `rates_total - 1`.*

### Expert Advisor / Quantitative Integration (`iCustom`)

```mql5
//--- Create handle for Native or MTF FX Beta Pro (Aligned against EW USD Index)
int handle = iCustom(_Symbol, _Period, "FX_Beta_Pro",
                     PERIOD_CURRENT,             // InpTimeframe
                     3000,                       // InpMaxBars
                     20,                         // InpBetaPeriod
                     BENCH_EW_USD_INDEX,         // InpBenchMode
                     "DXY",                      // InpCustomBench
                     FX_ORIENT_ALIGNED,          // InpOrientMode
                     "",                         // InpSymbolPrefix
                     "",                         // InpSymbolSuffix
                     "EURUSD",                   // InpSymEURUSD
                     "GBPUSD",                   // InpSymGBPUSD
                     "AUDUSD",                   // InpSymAUDUSD
                     "NZDUSD",                   // InpSymNZDUSD
                     "USDJPY",                   // InpSymUSDJPY
                     "USDCHF",                   // InpSymUSDCHF
                     "USDCAD"                    // InpSymUSDCAD
                     // ... visual parameters fall back to defaults
                    );

if(handle == INVALID_HANDLE)
  {
   Print("Critical Error: Failed to create FX_Beta_Pro handle.");
   return;
  }

//--- Read latest finalized (closed bar) Beta value and regime color index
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
