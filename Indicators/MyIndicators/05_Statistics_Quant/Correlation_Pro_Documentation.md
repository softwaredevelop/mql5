# Correlation Pro (v1.00)

## Institutional Multi-Asset & FX Rolling Pearson Correlation Engine

**Enterprise Ultra Edition — Timestamp-Aligned & Zero-Drift Chan O(1) Correlation Suite for MetaTrader 5*

---

## 1. Executive Summary & Clean-Slate Architecture

**Correlation Pro (v1.00)** is a universal, multi-asset rolling Pearson correlation ($r \in [-1.0, +1.0]$) oscillator engineered for Forex, Crypto, Equities, and Commodities. It supports two primary reference modes:

1. **`CORR_REF_EW_USD` (Default):** Measures the active symbol against the unbiased **Equal-Weighted 7-Pair G8 USD Index** (`CUSDIndexCalculator`), with optional automatic `USD Base/Quote` orientation alignment.
2. **`CORR_REF_SYMBOL`:** Measures correlation against any single broker symbol (`BTCUSD`, `ETHUSD`, `XAUUSD`, `US500`, `EURUSD`, `DXY`) without loading the 7-pair FX basket.

Engineered around a **Zero-Drift Chan $O(1)$ Composition Architecture (`Correlation_Calculator.mqh` v1.00)**, it aligns symbols with differing market hours or missing illiquid candles via a Two-Pointer timestamp sweep and defaults to **Logarithmic Returns** (`CORR_DATA_LOG_RETURNS`) to eliminate non-stationary spurious price correlations:

```text
┌────────────────────────────────────────────────────────────────────────┐
│                  CORRELATION PRO ARCHITECTURAL OVERVIEW                │
├────────────────────────────────────────────────────────────────────────┤
│ 1. Dual Reference Engine      • CORR_REF_EW_USD: 7-Pair G8 USD Basket  │
│                               • CORR_REF_SYMBOL: Any Broker Instrument │
├────────────────────────────────────────────────────────────────────────┤
│ 2. Stationary Return Math     • CORR_DATA_LOG_RETURNS (Default, exact) │
│                               • CORR_DATA_RAW_PRICE (Detrended window) │
├────────────────────────────────────────────────────────────────────────┤
│ 3. Timestamp-Aligned Sweep    • Immune to missing bars & async trading │
│                                 schedules (e.g., US500 vs EURUSD)      │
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
   REFERENCE (EW USD Index / Symbol)          TARGET SYMBOL (_Symbol)
                  │                                      │
                  ▼                                      ▼
       X[t] = ln(R[t] / R[t-1])            Y[t] = sign * ln(P[t] / P[t-1])
       (or Raw Price R[t])                  (or sign * Raw Price P[t])
                  │                                      │
                  └──────────────────┬───────────────────┘
                                     ▼
        r[t] = Clamp( Sxy / sqrt(Sxx * Syy), -1.0, +1.0 ) over N bars
        Live Ticks: Chan O(1) Parallel Moment Update (Zero Drift)
```

### 2.1. Observation Series & Orientation Sign

Over a rolling window of $N = \text{InpCorrPeriod}$ observations ($N \ge 3$):

- **Log-Return Mode (`CORR_DATA_LOG_RETURNS`):**
  $$X_t = \ln\left(\frac{R_t}{R_{t-1}}\right), \qquad Y_t = \text{sign} \cdot \ln\left(\frac{P_t}{P_{t-1}}\right)$$
  Using log-returns ensures covariance measures genuine co-movement rather than shared long-term price drift.
- **Raw Price Mode (`CORR_DATA_RAW_PRICE`):**
  $$X_t = R_t, \qquad Y_t = \text{sign} \cdot P_t$$

When `InpOrientMode = CORR_ORIENT_ALIGNED` and the reference measures US Dollar strength (`CORR_REF_EW_USD` or custom symbol containing `"DXY"` / `"USDX"`), USD-Quote pairs (`EURUSD`, `GBPUSD`, `AUDUSD`, `NZDUSD`, `XAUUSD`) receive $\text{sign} = -1.0$ so normal USD-linked majors cluster positively (`+0.70` to `+0.98`). For non-USD references (e.g., `ETHUSD` vs `BTCUSD`), $\text{sign} = +1.0$ automatically.

### 2.2. Pearson Correlation Formula & Numerical Guards

From centered sample moments over $[t - N + 1, t]$:

$$S_{xx, t} = \sum_{j=0}^{N-1} (X_{t-j} - \bar{X}_t)^2, \quad S_{yy, t} = \sum_{j=0}^{N-1} (Y_{t-j} - \bar{Y}_t)^2, \quad S_{xy, t} = \sum_{j=0}^{N-1} (X_{t-j} - \bar{X}_t)(Y_{t-j} - \bar{Y}_t)$$

$$r_t = \max\left(-1.0,\; \min\left(+1.0,\; \frac{S_{xy, t}}{\sqrt{S_{xx, t} \cdot S_{yy, t}}}\right)\right)$$

**Degenerate Variance & Clamping Guards:**

- If $S_{xx, t} \le 1.0 \times 10^{-16}$ or $S_{yy, t} \le 1.0 \times 10^{-16}$ (either instrument is completely flat across the lookback window), division is skipped and `EMPTY_VALUE` is emitted cleanly.
- Output clamping strictly prevents IEEE-754 rounding artifacts (`1.0000000000000002`) from breaching $[-1.0, +1.0]$.

### 2.3. Zero-Drift Chan $O(1)$ Live-Tick Identity

At each new bar opening, the engine caches exact centered moments over the $N - 1$ closed bars ($\bar{x}_{N-1}, \bar{y}_{N-1}, S_{xx}, S_{xy}, S_{yy}$). On live intra-bar ticks, the forming observation $(X_{\text{live}}, Y_{\text{live}})$ is folded in without loops:

$$\delta_x = X_{\text{live}} - \bar{x}_{N-1}, \qquad \delta_y = Y_{\text{live}} - \bar{y}_{N-1}$$
$$S_{xx,\text{live}} = S_{xx} + \frac{N-1}{N}\delta_x^2, \quad S_{yy,\text{live}} = S_{yy} + \frac{N-1}{N}\delta_y^2, \quad S_{xy,\text{live}} = S_{xy} + \frac{N-1}{N}\delta_x\delta_y$$

---

## 3. Regime Classification & Configuration Matrices

### 3.1. 5-Zone Correlation Strength Matrix (`CORR_COLOR_REGIME`)

Let $L_{\text{strong}} = \text{InpStrongLevel}$ (default `0.70`) and $L_{\text{weak}} = \text{InpWeakLevel}$ (default `0.30`):

| Color Index | Condition | Default Color | Quantitative Regime Interpretation |
| :---: | :--- | :---: | :--- |
| **0** | $-L_{\text{weak}} < r_t < +L_{\text{weak}}$ | `clrDarkGray` | Uncorrelated / Independent movement |
| **1** | $+L_{\text{weak}} \le r_t < +L_{\text{strong}}$ | `clrMediumSeaGreen` | Moderate positive co-movement |
| **2** | $r_t \ge +L_{\text{strong}}$ | `clrDodgerBlue` | Strong positive synchronization (high collinearity) |
| **3** | $-L_{\text{strong}} < r_t \le -L_{\text{weak}}$ | `clrCoral` | Moderate negative / inverse co-movement |
| **4** | $r_t \le -L_{\text{strong}}$ | `clrCrimson` | Strong negative / mirror-image inversion |

### 3.2. Reference, Data, Orientation & Color Modes

| Setting | Mode | Analytical Behavior |
| :--- | :--- | :--- |
| `InpRefMode` | `CORR_REF_EW_USD` | Correlates chart symbol against the Equal-Weighted 7-Pair G8 USD Index. |
| `InpRefMode` | `CORR_REF_SYMBOL` | Correlates chart symbol against `InpRefSymbol` (no FX basket overhead). |
| `InpDataMode` | `CORR_DATA_LOG_RETURNS` | Computes correlation on stationary bar-by-bar log-returns (eliminates trend bias). |
| `InpDataMode` | `CORR_DATA_RAW_PRICE` | Computes correlation on raw closing prices detrended within the rolling window. |
| `InpOrientMode` | `CORR_ORIENT_ALIGNED` | Auto-flips USD-Quote pairs (`-1.0`) when measuring against USD-strength benchmarks. |
| `InpOrientMode` | `CORR_ORIENT_RAW` | Uses raw chart direction unconditionally (`EURUSD` vs `USDCHF` reads ~ `-0.90`). |
| `InpColorMode` | `CORR_COLOR_REGIME` | Full 5-zone strength coloring using `InpWeakLevel` and `InpStrongLevel`. |
| `InpColorMode` | `CORR_COLOR_SIGN` | Binary split: Positive (`Color Index 1`) vs Negative (`Color Index 3`). |
| `InpColorMode` | `CORR_COLOR_SINGLE` | Uniform single-color curve (`InpColorSingle`). |

---

## 4. Enterprise MTF Fast-Path Protocol

When projecting higher-timeframe Correlation onto a lower-timeframe execution chart (`InpTimeframe > Period()`):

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

1. **Adaptive Multi-Symbol Readiness Daemon:** `EnsureAllDataReady()` checks `_Symbol` plus either all 7 USD basket symbols (`CORR_REF_EW_USD`) or `InpRefSymbol` (`CORR_REF_SYMBOL`) via `CDataSync::EnsureHTFDataReady(...)`. `OnTimer()` polls asynchronously once per second during cold startup and triggers `ChartRedraw(0)` once all histories are synchronized. Transient gaps on live ticks return `prev_calculated` to preserve existing history.
2. **Atomic HTF Sync & Two-Pointer Sweep:** On startup or HTF bar closure, `CopyRates()` pulls up to `InpMaxBars` HTF bars, executes `CCorrelationCalculator` on the HTF domain, and projects values onto LTF candles via an $O(N)$ linear sweep.
3. **Live-Tick Binary Snapping:** Intra-bar ticks recalculate only `live_idx = g_htf_count - 1` via Chan’s $O(1)$ formula and update only the active forming LTF block located with $O(\log N)$ `ArrayBsearch()`.

---

## 5. Parameters Reference

### === Timeframe & History Settings ===

- **`InpTimeframe`** (*default: `PERIOD_CURRENT`*): Calculation timeframe (`PERIOD_CURRENT` or higher HTF `PERIOD_M15` to `PERIOD_MN1`).
- **`InpMaxBars`** (*default: `3000`*): Maximum lookback horizon (minimum enforced: `200`).

### === Correlation Core Settings ===

- **`InpCorrPeriod`** (*default: `20`*): Rolling lookback window (minimum enforced: `3`).
- **`InpRefMode`** (*default: `CORR_REF_EW_USD`*): Selects `CORR_REF_EW_USD` or `CORR_REF_SYMBOL`.
- **`InpRefSymbol`** (*default: `"BTCUSD"`*): Reference symbol when `InpRefMode = CORR_REF_SYMBOL`.
- **`InpDataMode`** (*default: `CORR_DATA_LOG_RETURNS`*): Selects `CORR_DATA_LOG_RETURNS` or `CORR_DATA_RAW_PRICE`.
- **`InpOrientMode`** (*default: `CORR_ORIENT_ALIGNED`*): Selects `CORR_ORIENT_ALIGNED` or `CORR_ORIENT_RAW`.

### === Forex Basket Symbols (When EW USD Index Active) ===

- **`InpSymbolPrefix`** (*default: `""`*): Broker symbol prefix (e.g., `"FX:"`).
- **`InpSymbolSuffix`** (*default: `""`*): Broker symbol suffix (e.g., `".m"`, `".raw"`).
- **`InpSymEURUSD` .. `InpSymUSDCAD`**: Base names for the 7 major USD basket constituents (`EURUSD`, `GBPUSD`, `AUDUSD`, `NZDUSD`, `USDJPY`, `USDCHF`, `USDCAD`).

### === Visual Settings - Correlation Curve ===

- **`InpFixScale`** (*default: `true`*): Locks subwindow Y-axis to `[-1.05, +1.05]` for distortion-free reading.
- **`InpColorMode`** (*default: `CORR_COLOR_REGIME`*): Selects `CORR_COLOR_REGIME`, `CORR_COLOR_SIGN`, or `CORR_COLOR_SINGLE`.
- **`InpStrongLevel`** (*default: `0.70`*): Strong correlation threshold (`0.10 .. 1.00`).
- **`InpWeakLevel`** (*default: `0.30`*): Uncorrelated dead-zone threshold (`0.00 .. InpStrongLevel`).
- **`InpLineStyle`** (*default: `STYLE_SOLID`*): Line stroke style.
- **`InpLineWidth`** (*default: `2`*): Line thickness.
- **`InpColorSingle`** (*default: `clrDodgerBlue`*): Color applied in `CORR_COLOR_SINGLE` mode.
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
│                      CORRELATION PRO PLAYBOOKS                         │
├────────────────────────────────────────────────────────────────────────┤
│ 1. Portfolio Risk Control:    Avoid stacking simultaneous positions on │
│                               pairs with |r| >= 0.70 (hidden leverage).│
│ 2. Divergence Confirmation:   Require strong positive/negative r when  │
│                               using a lead benchmark (e.g., BTC/ETH).  │
│ 3. Regime Break Alert:        Sudden drop from >= +0.70 into gray zone │
│                               signals structural catalyst / decoupling.│
│ 4. Macro Cross-Asset Link:    Track XAUUSD vs DXY or US500 vs USDJPY   │
│                               across H1/H4 regimes cleanly.            │
└────────────────────────────────────────────────────────────────────────┘
```

### 6.1. Playbook 1: Portfolio Concentration Risk Guard

- **Setup:** Measure correlation of open/candidate positions against `EW USD Index` (`CORR_REF_EW_USD`) or against an existing anchor trade (`CORR_REF_SYMBOL`).
- **Rule:** If `EURUSD`, `GBPUSD`, and `AUDUSD` all read `r >= +0.80` against `EW-USD`, taking long positions on all three simultaneously multiplies single-factor USD risk nearly 3x. Cap aggregate correlated exposure accordingly.

### 6.2. Playbook 2: Lead-Lag & Breakout Confirmation (`CORR_REF_SYMBOL`)

- **Setup:** Attach `Correlation_Pro` on `ETHUSD` with `InpRefMode = CORR_REF_SYMBOL`, `InpRefSymbol = "BTCUSD"`.
- **Logic:** When `r >= +0.70` (`clrDodgerBlue`), `ETHUSD` closely tracks `BTCUSD` momentum—use `BTCUSD` breakouts to confirm `ETHUSD` setups. When `r` drops into the gray uncorrelated zone (`-0.30 < r < +0.30`), `ETH`-specific catalysts are driving price independently.

### 6.3. Playbook 3: Inverse Mirror Hedge Validation

- **Setup:** Attach `Correlation_Pro` on `EURUSD` with `InpRefMode = CORR_REF_SYMBOL`, `InpRefSymbol = "USDCHF"`, `InpOrientMode = CORR_ORIENT_RAW`.
- **Logic:** Normally `EURUSD` and `USDCHF` maintain `r <= -0.80` (`clrCrimson`). A temporary breakdown toward `0.0` signals either an SNB/CHF intervention shock or asymmetric European flows—alerting pair-trading models to halt naive mean-reversion entries until stability returns.

### 6.4. Playbook 4: Multi-Timeframe Cross-Asset Alignment

- **Setup:** Run `InpTimeframe = PERIOD_H4` on an M15 execution chart for `XAUUSD` vs `US500` or `EW-USD`.
- **Logic:** Identifies macro risk-on/risk-off regime shifts before intraday momentum systems are whipsawed by changing cross-asset linkages.

> **Risk & Testing Disclaimer:** This indicator implements statistical Pearson correlation mathematics strictly for analytical and research purposes. It does not guarantee profitability or risk-free trading. All strategies, risk limits, and automated systems built upon this indicator require thorough out-of-sample validation and forward testing; historical backtest results do not guarantee future performance.

---

## 7. Indicator Buffer Map & Developer API

**Correlation Pro** outputs 2 native buffers bound to 1 plot, formatted to 3 decimal places (`INDICATOR_DIGITS = 3`).

### Output Buffer Indexing

| Buffer Index | Identifier | Buffer Type | Values & Meaning |
| :---: | :--- | :---: | :--- |
| **0** | `BufferCorr` | `INDICATOR_DATA` | Rolling Pearson correlation `[-1.000 .. +1.000]` (`EMPTY_VALUE` on warmup/zero variance) |
| **1** | `BufferCorrColor` | `INDICATOR_COLOR_INDEX` | `0.0` = Uncorrelated, `1.0` = Pos Mod, `2.0` = Pos Strong, `3.0` = Neg Mod, `4.0` = Neg Strong |

*All buffers strictly preserve non-series chronological ordering internally (`ArraySetAsSeries = false`), with the live bar at `rates_total - 1`.*

### Expert Advisor / Quantitative Integration (`iCustom`)

```mql5
//--- Create handle for Native or MTF Correlation Pro (Against EW USD Index)
int handle = iCustom(_Symbol, _Period, "Correlation_Pro",
                     PERIOD_CURRENT,             // InpTimeframe
                     3000,                       // InpMaxBars
                     20,                         // InpCorrPeriod
                     CORR_REF_EW_USD,            // InpRefMode
                     "BTCUSD",                   // InpRefSymbol
                     CORR_DATA_LOG_RETURNS,      // InpDataMode
                     CORR_ORIENT_ALIGNED,        // InpOrientMode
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
   Print("Critical Error: Failed to create Correlation_Pro handle.");
   return;
  }

//--- Read latest finalized (closed bar) Correlation value
double corr_val[];
ArraySetAsSeries(corr_val, true);

if(CopyBuffer(handle, 0, 1, 2, corr_val) == 2)
  {
   double r_curr = corr_val[0]; // Closed bar (Bar 1)

   if(r_curr != EMPTY_VALUE)
     {
      // Example Strategy Filter: Only trade USD-factor continuation when correlation >= 0.70
      if(r_curr >= 0.70)
        {
         // Strong positive alignment with the reference benchmark
        }
     }
  }
```
