# FX Correlation Pro (v1.00)

## Institutional FX-Specific Rolling Pearson Correlation Against Equal-Weighted G8 USD Index

**Enterprise Ultra Edition — Pure 24/5 FX Benchmark & Zero-Drift Chan O(1) Engine for MetaTrader 5*

---

## 1. Executive Summary & Clean-Slate Architecture

**FX Correlation Pro (v1.00)** is the specialized Forex-class rolling Pearson correlation ($r \in [-1.0, +1.0]$) oscillator of the Professional MQL5 Suite. Completing the specialized FX quantitative trio alongside **FX Beta Pro (v2.00)** and **FX Alpha Pro (v2.00)**, it operates exclusively against the homogeneous 24/5 **Equal-Weighted 7-Pair G8 USD Index** (`CUSDIndexCalculator`).

By restricting the benchmark strictly to the 7-pair G8 USD basket, the indicator avoids cross-asset session-gap artifacts, handles 1–2 minute Friday close discrepancies cleanly via Two-Pointer timestamp alignment, and offers automatic `USD Base/Quote` orientation alignment (`FX_ORIENT_ALIGNED`):

```text
┌────────────────────────────────────────────────────────────────────────┐
│                 FX CORRELATION PRO ARCHITECTURAL OVERVIEW              │
├────────────────────────────────────────────────────────────────────────┤
│ 1. Pure EW-USD Benchmark      • Embeds CUSDIndexCalculator (7-pair     │
│                                 24/5 G8 USD basket, zero session gaps) │
├────────────────────────────────────────────────────────────────────────┤
│ 2. Stationary Return Math     • FX_CORR_LOG_RETURNS (Default, exact)   │
│                               • FX_CORR_RAW_PRICE (Detrended window)   │
├────────────────────────────────────────────────────────────────────────┤
│ 3. Auto USD Orientation       • Inspects Base/Profit currency metadata │
│    (FX_ORIENT_ALIGNED)        • Preserves true negative regime flips   │
├────────────────────────────────────────────────────────────────────────┤
│ 4. Zero-Drift Chan O(1) Math  • Exact 2-pass centered closed-bar math  │
│                               • Chan (N-1)+1 identity on live ticks    │
├────────────────────────────────────────────────────────────────────────┤
│ 5. 2026 MTF Fast-Path Protocol• Multi-symbol CDataSync daemon + 2-ptr  │
│                                 sweep + ArrayBsearch live snapping     │
└────────────────────────────────────────────────────────────────────────┘
```

---

## 2. Mathematical Foundations: Rolling Pearson Correlation & Chan O(1)

```text
   EW G8 USD INDEX (7-Pair Basket)            TARGET FX SYMBOL (_Symbol)
                  │                                      │
                  ▼                                      ▼
       X[t] = ln(B[t] / B[t-1])            Y[t] = sign * ln(P[t] / P[t-1])
       (or Raw Price B[t])                  (or sign * Raw Price P[t])
                  │                                      │
                  └──────────────────┬───────────────────┘
                                     ▼
        r[t] = Clamp( Sxy / sqrt(Sxx * Syy), -1.0, +1.0 ) over N bars
        Live Ticks: Chan O(1) Parallel Moment Update (Zero Drift)
```

### 2.1. Observation Series & USD Orientation Sign

Over a rolling window of $N = \text{InpCorrPeriod}$ observations ($N \ge 3$):

- **Log-Return Mode (`FX_CORR_LOG_RETURNS`):**
  $$X_t = \ln\left(\frac{B_t}{B_{t-1}}\right), \qquad Y_t = \text{sign} \cdot \ln\left(\frac{P_t}{P_{t-1}}\right)$$
  Measuring correlation on stationary log-returns eliminates spurious correlation induced by shared long-term price trends.
- **Raw Price Mode (`FX_CORR_RAW_PRICE`):**
  $$X_t = B_t, \qquad Y_t = \text{sign} \cdot P_t$$

When `InpOrientMode = FX_ORIENT_ALIGNED`:

$$\text{sign} = \begin{cases} -1.0, & \text{if } \text{QuoteCurrency} = \text{USD} \text{ (e.g., EURUSD, GBPUSD, AUDUSD, NZDUSD, XAUUSD)} \\ +1.0, & \text{if } \text{BaseCurrency} = \text{USD} \text{ or non-USD cross (e.g., USDJPY, USDCHF, EURJPY)} \end{cases}$$

When `InpOrientMode = FX_ORIENT_RAW`, $\text{sign} = +1.0$ unconditionally, preserving raw chart direction (`EURUSD` ~ `-0.90`, `USDJPY` ~ `+0.75` vs EW-USD).

### 2.2. Pearson Correlation Formula & Numerical Guards

From centered sample moments over $[t - N + 1, t]$:

$$S_{xx, t} = \sum_{j=0}^{N-1} (X_{t-j} - \bar{X}_t)^2, \quad S_{yy, t} = \sum_{j=0}^{N-1} (Y_{t-j} - \bar{Y}_t)^2, \quad S_{xy, t} = \sum_{j=0}^{N-1} (X_{t-j} - \bar{X}_t)(Y_{t-j} - \bar{Y}_t)$$

$$r_t = \max\left(-1.0,\; \min\left(+1.0,\; \frac{S_{xy, t}}{\sqrt{S_{xx, t} \cdot S_{yy, t}}}\right)\right)$$

**Degenerate Variance & Clamping Guards:**

- Whenever $S_{xx, t} \le 1.0 \times 10^{-16}$ or $S_{yy, t} \le 1.0 \times 10^{-16}$ (flat benchmark or target window), division is skipped and `EMPTY_VALUE` is emitted cleanly.
- Output clamping strictly prevents IEEE-754 rounding artifacts (`1.0000000000000002`) from breaching $[-1.0, +1.0]$.

### 2.3. Zero-Drift Chan $O(1)$ Live-Tick Identity

On every new bar opening, centered moments over the $N - 1$ finalized closed bars ($\bar{x}_{N-1}, \bar{y}_{N-1}, S_{xx}, S_{xy}, S_{yy}$) are cached once. On live intra-bar ticks, the forming observation $(X_{\text{live}}, Y_{\text{live}})$ updates $r_{\text{live}}$ in strict $O(1)$ time with zero loops:

$$\delta_x = X_{\text{live}} - \bar{x}_{N-1}, \qquad \delta_y = Y_{\text{live}} - \bar{y}_{N-1}$$
$$S_{xx,\text{live}} = S_{xx} + \frac{N-1}{N}\delta_x^2, \quad S_{yy,\text{live}} = S_{yy} + \frac{N-1}{N}\delta_y^2, \quad S_{xy,\text{live}} = S_{xy} + \frac{N-1}{N}\delta_x\delta_y$$

---

## 3. Regime Classification & Configuration Matrices

### 3.1. 5-Zone Correlation Strength Matrix (`FX_CORR_COLOR_REGIME`)

Let $L_{\text{strong}} = \text{InpStrongLevel}$ (default `0.70`) and $L_{\text{weak}} = \text{InpWeakLevel}$ (default `0.30`):

| Color Index | Condition | Default Color | Quantitative Regime Interpretation |
| :---: | :--- | :---: | :--- |
| **0** | $-L_{\text{weak}} < r_t < +L_{\text{weak}}$ | `clrDarkGray` | Uncorrelated / Independent from EW-USD flows |
| **1** | $+L_{\text{weak}} \le r_t < +L_{\text{strong}}$ | `clrMediumSeaGreen` | Moderate positive co-movement with EW-USD |
| **2** | $r_t \ge +L_{\text{strong}}$ | `clrDodgerBlue` | Strong positive synchronization (high USD-factor collinearity) |
| **3** | $-L_{\text{strong}} < r_t \le -L_{\text{weak}}$ | `clrCoral` | Moderate negative / counter-USD co-movement |
| **4** | $r_t \le -L_{\text{strong}}$ | `clrCrimson` | Strong negative / mirror-image USD inversion |

### 3.2. Data, Orientation & Color Modes

| Setting | Mode | Analytical Behavior |
| :--- | :--- | :--- |
| `InpDataMode` | `FX_CORR_LOG_RETURNS` | Computes correlation on stationary bar-by-bar log-returns (eliminates trend bias). |
| `InpDataMode` | `FX_CORR_RAW_PRICE` | Computes correlation on raw closing prices detrended within the rolling window. |
| `InpOrientMode` | `FX_ORIENT_ALIGNED` | Auto-flips USD-Quote pairs (`-1.0`) so normal USD linkage reads positive across all majors. |
| `InpOrientMode` | `FX_ORIENT_RAW` | Uses raw chart direction unconditionally (`EURUSD` reads negative, `USDJPY` reads positive). |
| `InpColorMode` | `FX_CORR_COLOR_REGIME` | Full 5-zone strength coloring using `InpWeakLevel` and `InpStrongLevel`. |
| `InpColorMode` | `FX_CORR_COLOR_SIGN` | Binary split: Positive (`Color Index 1`) vs Negative (`Color Index 3`). |
| `InpColorMode` | `FX_CORR_COLOR_SINGLE` | Uniform single-color curve (`InpColorSingle`). |

---

## 4. Enterprise MTF Fast-Path Protocol

When projecting higher-timeframe FX Correlation onto a lower-timeframe execution chart (`InpTimeframe > Period()`):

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

1. **Multi-Symbol Readiness Daemon:** `EnsureAllDataReady()` validates `_Symbol` (if MTF) plus all 7 USD basket constituents via `CDataSync::EnsureHTFDataReady(...)`. `OnTimer()` polls asynchronously once per second during cold startup and triggers `ChartRedraw(0)` once all histories are synchronized. Transient gaps on live ticks return `prev_calculated` to preserve existing history.
2. **Atomic HTF Sync & Two-Pointer Sweep:** On startup or HTF bar closure, `CopyRates()` pulls up to `InpMaxBars` HTF bars, executes `CFXCorrelationCalculator` on the HTF domain, and projects values onto LTF candles via an $O(N)$ linear sweep.
3. **Live-Tick Binary Snapping:** Intra-bar ticks recalculate only `live_idx = g_htf_count - 1` via Chan’s $O(1)$ formula and update only the active forming LTF block located with $O(\log N)$ `ArrayBsearch()`.

---

## 5. Parameters Reference

### === Timeframe & History Settings ===

- **`InpTimeframe`** (*default: `PERIOD_CURRENT`*): Calculation timeframe (`PERIOD_CURRENT` or higher HTF `PERIOD_M15` to `PERIOD_MN1`).
- **`InpMaxBars`** (*default: `3000`*): Maximum lookback horizon (minimum enforced: `200`).

### === FX Correlation Core Settings ===

- **`InpCorrPeriod`** (*default: `20`*): Rolling lookback window (minimum enforced: `3`).
- **`InpDataMode`** (*default: `FX_CORR_LOG_RETURNS`*): Selects `FX_CORR_LOG_RETURNS` or `FX_CORR_RAW_PRICE`.
- **`InpOrientMode`** (*default: `FX_ORIENT_ALIGNED`*): Selects `FX_ORIENT_ALIGNED` or `FX_ORIENT_RAW`.

### === Forex Basket Symbols (7-Pair Equal-Weighted USD) ===

- **`InpSymbolPrefix`** (*default: `""`*): Broker symbol prefix (e.g., `"FX:"`).
- **`InpSymbolSuffix`** (*default: `""`*): Broker symbol suffix (e.g., `".m"`, `".raw"`).
- **`InpSymEURUSD` .. `InpSymUSDCAD`**: Base names for the 7 major USD basket constituents (`EURUSD`, `GBPUSD`, `AUDUSD`, `NZDUSD`, `USDJPY`, `USDCHF`, `USDCAD`).

### === Visual Settings - Correlation Curve ===

- **`InpFixScale`** (*default: `true`*): Locks subwindow Y-axis to `[-1.05, +1.05]` for distortion-free reading.
- **`InpColorMode`** (*default: `FX_CORR_COLOR_REGIME`*): Selects `FX_CORR_COLOR_REGIME`, `FX_CORR_COLOR_SIGN`, or `FX_CORR_COLOR_SINGLE`.
- **`InpStrongLevel`** (*default: `0.70`*): Strong correlation threshold (`0.10 .. 1.00`).
- **`InpWeakLevel`** (*default: `0.30`*): Uncorrelated dead-zone threshold (`0.00 .. InpStrongLevel`).
- **`InpLineStyle`** (*default: `STYLE_SOLID`*): Line stroke style.
- **`InpLineWidth`** (*default: `2`*): Line thickness.
- **`InpColorSingle`** (*default: `clrDodgerBlue`*): Color applied in `FX_CORR_COLOR_SINGLE` mode.
- **`InpColorNeutral`** (*default: `clrDarkGray`*): Uncorrelated zone color (`Color Index 0`).
- **`InpColorPosNorm`** (*default: `clrMediumSeaGreen`*): Moderate positive color (`Color Index 1`).
- **`InpColorPosStrong`** (*default: `clrDodgerBlue`*): Strong positive color (`Color Index 2`).
- **`InpColorNegNorm`** (*default: `clrCoral`*): Moderate negative color (`Color Index 3`).
- **`InpColorNegStrong`** (*default: `clrCrimson`*): Strong negative color (`Color Index 4`).

### === Reference Level Lines ===

- **`InpShowRefLevels`** (*default: `true`*): Displays `+InpStrongLevel`, `0.0`, and `-InpStrongLevel` horizontal guide lines.
- **`InpLevelColor`** (*default: `clrDarkGray`*): Color of reference levels.
- **`InpLevelStyle`** (*default: `STYLE_DOT`*): Style of reference levels.

---

## 6. Quantitative Trading Playbooks

```text
┌────────────────────────────────────────────────────────────────────────┐
│                     FX CORRELATION PRO PLAYBOOKS                       │
├────────────────────────────────────────────────────────────────────────┤
│ 1. USD Portfolio Exposure Cap: Avoid stacking concurrent majors when   │
│                                all exhibit Aligned r >= +0.75 vs USD.  │
│ 2. USD-Factor Breakout Filter: Only apply EW-USD trend bias when the   │
│                                target pair confirms r >= +0.70.        │
│ 3. Idiosyncratic Catalyst:     Drop into gray zone (-0.30 < r < +0.30) │
│                                warns local news overrides USD flows.   │
│ 4. Safe-Haven Regime Flip:     Negative Aligned r on USDJPY/USDCHF     │
│                                signals risk-off capital rotation.      │
└────────────────────────────────────────────────────────────────────────┘
```

### 6.1. Playbook 1: Hidden USD Concentration Guard

- **Setup:** Monitor `FX_Correlation_Pro` (`FX_ORIENT_ALIGNED`) across active major charts.
- **Rule:** When `EURUSD`, `GBPUSD`, `AUDUSD`, and `NZDUSD` all read `r >= +0.80` (`clrDodgerBlue`), simultaneous positions across these pairs behave almost identically to one concentrated US Dollar bet. Scale total lot exposure accordingly.

### 6.2. Playbook 2: Macro USD Confirmation Gating

- **Logic:** When using `USD_Index_Pro` or an H4 USD bias to filter intraday breakouts on a major pair, require `BufferCorr >= +0.70`. If the pair is temporarily uncorrelated (`-0.30 < r < +0.30`, gray zone), broad USD direction loses predictive power on that pair.

### 6.3. Playbook 3: Safe-Haven Inversion Detection (`USDJPY` / `USDCHF`)

- **Logic:** Under `FX_ORIENT_ALIGNED`, `USDJPY` and `USDCHF` typically maintain strong positive correlation with `EW-USD`. A sharp collapse below `-0.30` (`clrCoral` / `clrCrimson`) indicates that macro risk-off flows into `JPY` or `CHF` are decoupling the pair from normal Dollar dynamics.

### 6.4. Playbook 4: Cross-Pair Independence Verification (`EURGBP`, `AUDNZD`)

- **Logic:** Attaching `FX_Correlation_Pro` to a non-USD cross such as `EURGBP` or `AUDNZD` verifies whether the cross is genuinely USD-neutral (`-0.30 < r < +0.30`)—making it ideal for portfolio diversification when USD majors are all tightly collinear.

> **Risk & Testing Disclaimer:** This indicator implements statistical Pearson correlation mathematics strictly for analytical and research purposes. It does not guarantee profitability or risk-free trading. All strategies, risk limits, and automated systems built upon this indicator require thorough out-of-sample validation and forward testing; historical backtest results do not guarantee future performance.

---

## 7. Indicator Buffer Map & Developer API

**FX Correlation Pro** outputs 2 native buffers bound to 1 plot, formatted to 3 decimal places (`INDICATOR_DIGITS = 3`).

### Output Buffer Indexing

| Buffer Index | Identifier | Buffer Type | Values & Meaning |
| :---: | :--- | :---: | :--- |
| **0** | `BufferCorr` | `INDICATOR_DATA` | Rolling Pearson correlation `[-1.000 .. +1.000]` (`EMPTY_VALUE` on warmup/zero variance) |
| **1** | `BufferCorrColor` | `INDICATOR_COLOR_INDEX` | `0.0` = Uncorrelated, `1.0` = Pos Mod, `2.0` = Pos Strong, `3.0` = Neg Mod, `4.0` = Neg Strong |

*All buffers strictly preserve non-series chronological ordering internally (`ArraySetAsSeries = false`), with the live bar at `rates_total - 1`.*

### Expert Advisor / Quantitative Integration (`iCustom`)

```mql5
//--- Create handle for Native or MTF FX Correlation Pro (v1.00 - Specialized EW-USD)
int handle = iCustom(_Symbol, _Period, "FX_Correlation_Pro",
                     PERIOD_CURRENT,             // InpTimeframe
                     3000,                       // InpMaxBars
                     20,                         // InpCorrPeriod
                     FX_CORR_LOG_RETURNS,        // InpDataMode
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
   Print("Critical Error: Failed to create FX_Correlation_Pro handle.");
   return;
  }

//--- Read latest finalized (closed bar) FX Correlation value
double corr_val[];
ArraySetAsSeries(corr_val, true);

if(CopyBuffer(handle, 0, 1, 2, corr_val) == 2)
  {
   double r_curr = corr_val[0]; // Closed bar (Bar 1)

   if(r_curr != EMPTY_VALUE)
     {
      // Example Strategy Filter: Require strong positive USD linkage (>= 0.70)
      if(r_curr >= 0.70)
        {
         // Pair is strongly synchronized with the Equal-Weighted G8 USD Index
        }
     }
  }
```
