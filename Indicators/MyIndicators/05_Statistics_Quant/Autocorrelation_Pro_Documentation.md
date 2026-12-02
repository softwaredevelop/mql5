# Autocorrelation Pro (v2.00)

## Institutional Lag-L Serial Autocorrelation & Market Regime Classifier

**Enterprise Ultra Edition — Zero-Drift Chan O(1) Engine with Synthetic Heikin Ashi & MTF Fast-Path for MetaTrader 5*

---

## 1. Executive Summary & Clean-Slate Architecture

**Autocorrelation Pro (v2.00)** is a quantitative market-regime detector measuring the rolling **Lag-$L$ Serial Correlation** ($\rho_L \in [-1.0, +1.0]$) of logarithmic price returns. Unlike directional price oscillators, serial autocorrelation measures **structural price behavior**:

- **Positive Autocorrelation ($\rho_L \ge +T$):** Returns exhibit positive persistence (*Momentum / Trending regime* — yesterday's/last bar's direction tends to continue).
- **Zero Autocorrelation ($-T < \rho_L < +T$):** Returns behave as memoryless noise (*Random Walk / Efficiency regime*).
- **Negative Autocorrelation ($\rho_L \le -T$):** Returns exhibit negative persistence (*Mean Reversion / Choppy oscillation regime* — positive moves tend to snap back immediately).

Modernized around **`Autocorrelation_Calculator.mqh` (v3.00)** and **`MathStatistics_Calculator.mqh` (v2.00)**, the engine eliminates legacy per-tick heap allocations (`vec_x[]`/`vec_y[]`), enforces strict chronological indexing, adds Synthetic Heikin Ashi and configurable Lag-$L$ support, and preserves **100% backward compatibility** for all legacy scripts and `_HA` subclasses:

```text
┌────────────────────────────────────────────────────────────────────────┐
│               AUTOCORRELATION PRO ARCHITECTURAL OVERVIEW               │
├────────────────────────────────────────────────────────────────────────┤
│ 1. Zero-Allocation Chan O(1)  • Eliminates per-tick vec_x/vec_y heap   │
│                                 allocations and 5-pass loops           │
│                               • Exact 2-pass closed + Chan O(1) live   │
├────────────────────────────────────────────────────────────────────────┤
│ 2. Configurable Lag-L Engine  • Default Lag = 1 (serial r[t] vs r[t-1])│
│                               • Supports arbitrary Lag >= 1 horizons   │
├────────────────────────────────────────────────────────────────────────┤
│ 3. Synthetic HA & NaN Guards  • 7 Standard & 7 Synthetic HA sources    │
│                               • Safe MathLog (> 1e-12) & [-1, +1] clamp│
├────────────────────────────────────────────────────────────────────────┤
│ 4. 100% Backward Compatible   • Preserves Init(period), legacy price   │
│                                 overloads & virtual PreparePriceSeries │
├────────────────────────────────────────────────────────────────────────┤
│ 5. 2026 MTF Fast-Path Protocol• Atomic CopyRates() + Two-Pointer Sweep │
│                               • Binary search snapping (ArrayBsearch)  │
└────────────────────────────────────────────────────────────────────────┘
```

---

## 2. Mathematical Foundations: Lag-$L$ Serial Correlation & Chan $O(1)$

```text
                  RAW MARKET OHLC INPUT (Standard or Heikin Ashi)
                                           │
                                           ▼
                   Single-Pass Price Series P[t] (> 1.0e-12 guard)
                   ──> Log-Returns: r[t] = ln(P[t] / P[t-1])
                                           │
                                           ▼
              Pair Series:  X[t] = r[t],   Y[t] = r[t - Lag]   (Lag = L >= 1)
                                           │
                                           ▼
        ρ_L[t] = Clamp( Sxy / sqrt(Sxx * Syy), -1.0, +1.0 ) over N bars
        Live Ticks: Chan O(1) Update (r_live vs fixed closed r[live - L])
```

### 2.1. Log-Returns & Lag-$L$ Pairing

For each bar $t \ge 1$, the single-pass prepared price $P_t$ (Standard or Synthetic Heikin Ashi) is transformed into stationary logarithmic returns with a strict positivity guard preventing `NaN` propagation:

$$r_t = \begin{cases} \ln\left(\dfrac{P_t}{P_{t-1}}\right), & \text{if } P_t > 10^{-12} \text{ and } P_{t-1} > 10^{-12} \\ 0.0, & \text{otherwise} \end{cases}$$

For a lookback window of $N = \text{InpPeriod}$ ($N \ge 5$) and lag $L = \text{InpLag}$ ($L \ge 1$), the first valid autocorrelation index is $\text{first\_ac} = N + L$ (ensuring every lagged return $r_{t-L}$ originates from valid bar $1$ or later). Bars $0 \dots \text{first\_ac}-1$ emit `EMPTY_VALUE`.

### 2.2. Rolling Sample Autocorrelation & Degenerate Guards

Over the rolling window $[t - N + 1, t]$ pairing $X_j = r_j$ and $Y_j = r_{j-L}$:

$$S_{xx, t} = \sum_{j=t-N+1}^{t} (X_j - \bar{X}_t)^2, \quad S_{yy, t} = \sum_{j=t-N+1}^{t} (Y_j - \bar{Y}_t)^2, \quad S_{xy, t} = \sum_{j=t-N+1}^{t} (X_j - \bar{X}_t)(Y_j - \bar{Y}_t)$$

$$\rho_{L, t} = \max\left(-1.0,\; \min\left(+1.0,\; \frac{S_{xy, t}}{\sqrt{S_{xx, t} \cdot S_{yy, t}}}\right)\right)$$

Whenever $S_{xx, t} \le 1.0 \times 10^{-16}$ or $S_{yy, t} \le 1.0 \times 10^{-16}$ (flat market window), division is bypassed and `EMPTY_VALUE` is returned cleanly.

### 2.3. Zero-Drift Chan $O(1)$ Live-Tick Identity

When a new bar opens, centered moments ($\bar{x}_{N-1}, \bar{y}_{N-1}, S_{xx}, S_{xy}, S_{yy}$) are cached over the $N - 1$ finalized pairs. On live intra-bar ticks, $y_{\text{live}} = r_{\text{live}-L}$ is already a **finalized closed return** (because $L \ge 1$), while $x_{\text{live}} = r_{\text{live}}$ updates instantaneously in $O(1)$ time without loops:

$$\delta_x = x_{\text{live}} - \bar{x}_{N-1}, \qquad \delta_y = y_{\text{live}} - \bar{y}_{N-1}$$
$$S_{xx,\text{live}} = S_{xx} + \frac{N-1}{N}\delta_x^2, \quad S_{yy,\text{live}} = S_{yy} + \frac{N-1}{N}\delta_y^2, \quad S_{xy,\text{live}} = S_{xy} + \frac{N-1}{N}\delta_x\delta_y$$

---

## 3. Regime Classification & Mode Comparison Matrices

### 3.1. 3-Zone Market Regime Matrix

Let $T = \text{InpThreshold}$ (default `0.10`):

| Color Index | Condition | Default Color | Quantitative Market Regime |
| :---: | :--- | :---: | :--- |
| **0** | $\rho_{L, t} \le -T$ | `clrCrimson` | **Mean Reversion Regime:** Serial negative persistence; breakouts tend to fail and snap back. |
| **1** | $-T < \rho_{L, t} < +T$ (or `EMPTY_VALUE`) | `clrDarkGray` | **Random Walk / Noise:** Memoryless bar-to-bar returns; low directional predictability. |
| **2** | $\rho_{L, t} \ge +T$ | `clrMediumSeaGreen` | **Trend / Momentum Regime:** Serial positive persistence; directional impulses tend to follow through. |

*(Color index mapping `0 = Red, 1 = Gray, 2 = Green` strictly matches v1.00 for seamless backward compatibility with existing scripts.)*

### 3.2. Plot Style & Lag Configuration

| Setting | Mode / Value | Analytical Behavior |
| :--- | :--- | :--- |
| `InpPlotStyle` | `AC_PLOT_HISTOGRAM` | Zero-centered 3-color impulse bars (`DRAW_COLOR_HISTOGRAM`, omits redundant `0.0` level). |
| `InpPlotStyle` | `AC_PLOT_LINE` | Continuous 3-color curve (`DRAW_COLOR_LINE`, includes `0.0` level). |
| `InpLag` | `1` (Default) | Bar-to-bar immediate serial dependence ($r_t$ vs $r_{t-1}$). |
| `InpLag` | `2 .. 24` | Multi-bar echo / cyclical mean-reversion detection (e.g., `Lag = 4` on M15 tests hourly rhythm). |
| `InpSourcePrice` | `PRICE_CLOSE_STD` vs `PRICE_HA_*` | Raw price action regimes vs smoothed Synthetic Heikin Ashi persistence regimes. |

---

## 4. Enterprise MTF Fast-Path Protocol

When projecting higher-timeframe Autocorrelation onto a lower-timeframe execution chart (`InpTimeframe > Period()`):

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

1. **Asynchronous Readiness Daemon:** `OnTimer()` delegates once per second to `CDataSync::OnTimerUpdate(...)`; `OnCalculate()` gates execution via `CDataSync::EnsureHTFDataReady(...)` and returns `prev_calculated` on transient live gaps.
2. **Atomic Bulk Copy & Two-Pointer Sweep:** On startup or HTF bar closure, a single `CopyRates()` retrieves up to 3,000 HTF bars, executes `CAutocorrelationCalculator` on the HTF domain, and maps results onto LTF candles via an $O(N)$ linear sweep.
3. **Live-Tick RAM Snapping:** Intra-bar ticks fetch only the single forming HTF candle (`CopyRates(..., 0, 1, htf_rate)`), update `live_idx = g_htf_count - 1` via Chan’s $O(1)$ identity, and vector-assign only the active forming LTF block located via $O(\log N)$ `ArrayBsearch()`.

---

## 5. Parameters Reference

### === Timeframe Settings ===

- **`InpTimeframe`** (*default: `PERIOD_CURRENT`*): Calculation timeframe (`PERIOD_CURRENT` or higher HTF `PERIOD_M15` to `PERIOD_MN1`).

### === Autocorrelation Core Settings ===

- **`InpPeriod`** (*default: `20`*): Rolling sample window of return pairs (minimum enforced: `5`).
- **`InpLag`** (*default: `1`*): Lag offset $L$ between current and past return ($L \ge 1$).
- **`InpSourcePrice`** (*default: `PRICE_CLOSE_STD`*): Applied price source (7 Standard or 7 Synthetic Heikin Ashi modes).

### === Visual Settings ===

- **`InpPlotStyle`** (*default: `AC_PLOT_HISTOGRAM`*): Selects `AC_PLOT_HISTOGRAM` or `AC_PLOT_LINE`.
- **`InpThreshold`** (*default: `0.10`*): Regime significance threshold (`0.00 <= InpThreshold < 1.00`).
- **`InpFixScale`** (*default: `true`*): Locks subwindow Y-axis to `[-1.05, +1.05]`.
- **`InpLineStyle`** (*default: `STYLE_SOLID`*): Line stroke style (`AC_PLOT_LINE` mode).
- **`InpLineWidth`** (*default: `2`*): Histogram bar width / line thickness.
- **`InpColorMeanRev`** (*default: `clrCrimson`*): Color when `AC <= -InpThreshold` (`Color Index 0`).
- **`InpColorRandom`** (*default: `clrDarkGray`*): Color inside random-walk band (`Color Index 1`).
- **`InpColorTrend`** (*default: `clrMediumSeaGreen`*): Color when `AC >= +InpThreshold` (`Color Index 2`).

### === Reference Level Lines ===

- **`InpShowRefLevels`** (*default: `true`*): Displays `+InpThreshold` and `-InpThreshold` (plus `0.0` in Line mode).
- **`InpLevelColor`** (*default: `clrDarkGray`*): Color of reference levels.
- **`InpLevelStyle`** (*default: `STYLE_DOT`*): Style of reference levels.

---

## 6. Quantitative Trading Playbooks

```text
┌────────────────────────────────────────────────────────────────────────┐
│                    AUTOCORRELATION PRO PLAYBOOKS                       │
├────────────────────────────────────────────────────────────────────────┤
│ 1. Strategy Regime Switch:   Green (AC >= +0.10) -> Enable Breakout /  │
│                              Trend EAs; Red (AC <= -0.10) -> Reversion.│
│ 2. Breakout False-Start Guard: Avoid momentum entries during Red zones │
│                              where serial correlation favors snapbacks.│
│ 3. Random Walk Stand-Aside:  Gray zone (-0.10 < AC < +0.10) warns of   │
│                              low serial edge -> tighten risk/size.     │
│ 4. MTF Structural Filter:    Use H1/H4 AC regime to gate M15 trend vs  │
│                              mean-reversion sub-strategies.            │
└────────────────────────────────────────────────────────────────────────┘
```

### 6.1. Playbook 1: Automated Regime Switching (Trend vs. Mean Reversion)

- **Setup:** `InpPeriod = 20` or `30`, `InpLag = 1`, `InpThreshold = 0.10`.
- **Execution Rule:**
  - When `BufColors == 2.0` (`AC >= +0.10`, Green): Route signals to trend-following / `Ehlers Squeeze` breakout strategies.
  - When `BufColors == 0.0` (`AC <= -0.10`, Red): Suppress breakout entries and enable band-fade / mean-reversion models (`Ehlers Bands %B` extreme reversals).

### 6.2. Playbook 2: Choppy Market Protection

- **Logic:** Even when a price chart looks directional over a few bars, negative Lag-1 autocorrelation reveals rapid candle-by-candle reversals (wicky stop-hunts). Requiring `AC > -0.10` before firing breakout orders significantly reduces whipsaw drawdowns.

### 6.3. Playbook 3: Multi-Horizon Lag Testing (`InpLag > 1`)

- **Setup:** Test `InpLag = 2` or `InpLag = 4` on intraday charts.
- **Logic:** Markets sometimes exhibit zero Lag-1 correlation while displaying strong negative Lag-2 or Lag-4 autocorrelation due to institutional execution slicing or session-boundary mean reversion.

### 6.4. Playbook 4: Multi-Timeframe Regime Gating

- **Setup:** Run `InpTimeframe = PERIOD_H1` on an M15 chart.
- **Logic:** Aligns lower-timeframe execution tactics with the prevailing higher-timeframe serial persistence regime.

> **Risk & Testing Disclaimer:** This indicator implements statistical serial autocorrelation mathematics strictly for analytical and research purposes. It does not guarantee profitability or risk-free trading. All strategies, regime filters, and automated systems built upon this indicator require thorough out-of-sample validation and forward testing; historical backtest results do not guarantee future performance.

---

## 7. Indicator Buffer Map & Developer API

**Autocorrelation Pro** outputs 2 native buffers bound to 1 plot, formatted to 3 decimal places (`INDICATOR_DIGITS = 3`).

### Output Buffer Indexing

| Buffer Index | Identifier | Buffer Type | Values & Meaning |
| :---: | :--- | :---: | :--- |
| **0** | `BufAC` | `INDICATOR_DATA` | Rolling Lag-$L$ autocorrelation `[-1.000 .. +1.000]` (`EMPTY_VALUE` during warmup/zero variance) |
| **1** | `BufColors` | `INDICATOR_COLOR_INDEX` | `0.0` = Mean Reversion (Red), `1.0` = Random Walk (Gray), `2.0` = Trend / Momentum (Green) |

### Backward-Compatible Engine API (`Autocorrelation_Calculator.mqh` v3.00 & `MathStatistics_Calculator.mqh` v2.00)

All legacy interfaces remain 100% intact for downstream scripts and subclasses:

- `CAutocorrelationCalculator::Init(int period)` $\rightarrow$ delegates to `Init(period, 1, PRICE_CLOSE_STD)`.
- `CAutocorrelationCalculator::Calculate(rates_total, prev_calculated, ENUM_APPLIED_PRICE price_type, open, high, low, close, out_ac)` $\rightarrow$ preserved.
- `virtual bool PreparePriceSeries(int, int, ENUM_APPLIED_PRICE, ...)` $\rightarrow$ preserved for subclass overrides.
- `CMathStatisticsCalculator`: `CalculateBeta`, `CalculateAlpha`, `Mean`, `Variance`, `Covariance`, `ComputeReturns`, `CalculateCorrelation` $\rightarrow$ all signatures preserved with added include guard, zero-division guards, `NaN` protection, and correlation clamping.

### Expert Advisor / Quantitative Integration (`iCustom`)

```mql5
//--- Create handle for Native or MTF Autocorrelation Pro
int handle = iCustom(_Symbol, _Period, "Autocorrelation_Pro",
                     PERIOD_CURRENT,             // InpTimeframe
                     20,                         // InpPeriod
                     1,                          // InpLag
                     PRICE_CLOSE_STD,            // InpSourcePrice
                     AC_PLOT_HISTOGRAM,          // InpPlotStyle
                     0.10,                       // InpThreshold
                     true                        // InpFixScale
                     // ... visual parameters fall back to defaults
                    );

if(handle == INVALID_HANDLE)
  {
   Print("Critical Error: Failed to create Autocorrelation_Pro handle.");
   return;
  }

//--- Read latest finalized (closed bar) Autocorrelation & Regime Color Index
double ac_val[], ac_col[];
ArraySetAsSeries(ac_val, true);
ArraySetAsSeries(ac_col, true);

if(CopyBuffer(handle, 0, 1, 2, ac_val) == 2 &&
   CopyBuffer(handle, 1, 1, 2, ac_col) == 2)
  {
   double ac_curr  = ac_val[0]; // Closed bar (Bar 1)
   double col_curr = ac_col[0]; // 0.0=MeanRev, 1.0=Random, 2.0=Momentum

   if(ac_curr != EMPTY_VALUE)
     {
      if(col_curr == 2.0)
        {
         // Market is in Positive Persistence (Momentum / Trend) regime
        }
      else if(col_curr == 0.0)
        {
         // Market is in Negative Persistence (Mean Reversion) regime
        }
     }
  }
```
