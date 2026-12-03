# Alpha Pro (v1.00)

## Institutional Universal Cross-Asset Rolling Alpha Engine with Asynchronous Session Synchronization

**Enterprise Ultra Edition — Overlap / Bridge / Hold Session Sync, Residual t-Stat & Zero-Drift Chan O(1) Engine for MetaTrader 5*

---

## 1. Executive Summary & Clean-Slate Architecture

**Alpha Pro (v1.00)** is the universal cross-asset active excess-return ($\alpha$) oscillator of the Professional MQL5 Suite. Companion to **Beta Pro (v1.00)**, it measures idiosyncratic outperformance or underperformance of any chart symbol (`NVDA`, `SAP`, `USTEC`, `BTCUSD`, `XAUUSD`) relative to any benchmark (`US500`, `USTEC`, `VIX`, `BTCUSD`)—even when their trading hours differ sharply.

Using an **Observation-Stream Synchronization Engine (`Alpha_Calculator.mqh` v1.00)**, **Alpha Pro** solves both **zero-padding bias** (closed-market `0.0` return dilution) and **opening-gap misalignment** via three selectable synchronization modes (`Overlap`, `Bridge`, `Hold`), while delivering three output scales (`Cum%`, `bps/bar`, and noise-normalized `t-Stat IR`) in strict $O(1)$ live-tick time:

```text
┌────────────────────────────────────────────────────────────────────────┐
│                   ALPHA PRO ARCHITECTURAL OVERVIEW                     │
├────────────────────────────────────────────────────────────────────────┤
│ 1. 3-Mode Session Sync        • ALPHA_SYNC_ACTIVE_OVERLAP (No-Gap Pure)│
│    (m_obs_x[] / m_obs_y[])    • ALPHA_SYNC_COMMON_BRIDGE (Full Gap)    │
│                               • ALPHA_SYNC_TIME_HOLD (24/7 or D1)      │
├────────────────────────────────────────────────────────────────────────┤
│ 2. Triple Output Scales       • CA_ALPHA_CUM_PCT (Window Net Excess %) │
│                               • CA_ALPHA_BPS_BAR (Avg bps / active obs)│
│                               • CA_ALPHA_TSTAT_IR (Noise-Adjusted IR)  │
├────────────────────────────────────────────────────────────────────────┤
│ 3. Asynchronous History Fetch • Automatically pulls up to 4x benchmark │
│                                 bars to cover 24h vs 6.5h sessions     │
├────────────────────────────────────────────────────────────────────────┤
│ 4. Zero-Drift Chan O(1) Math  • Exact 2-pass centered closed-bar math  │
│                               • Chan (N-1)+1 identity for α, β, and RSS│
├────────────────────────────────────────────────────────────────────────┤
│ 5. 2026 MTF Fast-Path Protocol• Multi-symbol CDataSync daemon + 2-ptr  │
│                                 sweep + ArrayBsearch live snapping     │
└────────────────────────────────────────────────────────────────────────┘
```

---

## 2. Mathematical Foundations: Observation Sync, Alpha Scales & Chan $O(1)$

```text
   BENCHMARK SYMBOL (e.g., US500 / BTCUSD)    TARGET SYMBOL (_Symbol)
                  │                                      │
                  └──────────────────┬───────────────────┘
                                     ▼
            EvaluatePairStep(t, b_time, tf_sec, max_gap_sec)
            ├── Inactive Bar  ──> Hold m_closed_alpha_val (Zero Dilution)
            └── Valid Active  ──> Append (x_obs, y_obs) to Observation Window
                                     │
                                     ▼
        β = Sxy / Sxx,   α_obs = mean_Y - β * mean_X
        ├── CA_ALPHA_CUM_PCT  : N * α_obs * 100.0
        ├── CA_ALPHA_BPS_BAR  : α_obs * 10000.0
        └── CA_ALPHA_TSTAT_IR : (α_obs * sqrt(N)) / sqrt(RSS / (N - 2))
```

### 2.1. Active Session Gate & Sync Modes

For chart bar timestamp $t = \text{ref\_time}[i]$ and latest benchmark bar timestamp $b_{\text{time}} \le t$:

$$\text{bench\_active} = \left(b_{\text{time}} > 0 \;\land\; t \ge b_{\text{time}} \;\land\; (t - b_{\text{time}}) < \text{tf\_sec}\right)$$

1. **`ALPHA_SYNC_ACTIVE_OVERLAP` (Default — Pure Overlapping Session):**
   Appends $(X_m, Y_m)$ strictly when both symbols are active and $\Delta t \le \text{max\_gap\_sec}$ (`1.5 * tf_sec` intraday; unconstrained on `D1+` charts). Because every observation spans an identical bar duration (e.g., 15m vs 15m), residual noise variance $\sigma_\varepsilon^2$ stays homogeneous—making `t-Stat` statistically clean. Closed intervals and opening-gap candles hold `m_closed_alpha_val`.
2. **`ALPHA_SYNC_COMMON_BRIDGE` (Full Overnight Bridge):**
   Measures cumulative log-returns across identical spans from the previous common active bar $t_{\text{last\_common}}$ to $t$, folding earnings and overnight gap Alpha directly into the rolling window.
3. **`ALPHA_SYNC_TIME_HOLD` (Standard Hold):**
   Records every chart bar, holding the prior benchmark close ($X_m = 0.0$) during inactive periods. Best for homogeneous 24/7 or 23/5 instruments (`BTC` vs `ETH`, `US500` vs `USTEC`) and `D1` daily charts.

### 2.2. Regression Alpha, Residual t-Stat & Sign Invariance

Over the latest $N = \text{InpAlphaPeriod}$ paired observations ($N \ge 4$ so residual degrees of freedom $N - 2 \ge 2$):

$$\beta_m = \frac{S_{xy}}{S_{xx}}, \qquad \alpha_{\text{obs}, m} = \bar{Y}_m - \beta_m \bar{X}_m$$

- **Cumulative Window Excess Return (`CA_ALPHA_CUM_PCT`):** $100.0 \cdot N \cdot \alpha_{\text{obs}, m}$ (3 decimals, `%`)
- **Average Excess Return per Observation (`CA_ALPHA_BPS_BAR`):** $10000.0 \cdot \alpha_{\text{obs}, m}$ (3 decimals, `bps`)
- **Regression Alpha t-Statistic (`CA_ALPHA_TSTAT_IR`):**
  $$\text{RSS}_m = \max\left(0.0,\; S_{yy} - \beta_m S_{xy}\right), \qquad \sigma_{\varepsilon, m} = \sqrt{\frac{\text{RSS}_m}{N - 2}}, \qquad t\text{-Stat}_m = \frac{\alpha_{\text{obs}, m} \cdot \sqrt{N}}{\sigma_{\varepsilon, m}}$$

*Mathematical Note on Benchmark Polarity:* Regression Alpha is algebraically invariant to inverting the explanatory benchmark ($X \to -X \implies \beta \to -\beta \implies \bar{Y} - (-\beta)(-\bar{X}) = \bar{Y} - \beta \bar{X}$), so no redundant inversion toggle is required.

### 2.3. Zero-Drift Chan $O(1)$ Live-Tick Identity

When a new bar opens, centered moments over the $N - 1$ finalized observations ($\bar{x}_{N-1}, \bar{y}_{N-1}, S_{xx}, S_{xy}, S_{yy}$) are cached once. On active live ticks, all moments update in strict $O(1)$ time without loops:

$$\delta_x = X_{\text{live}} - \bar{x}_{N-1}, \qquad \delta_y = Y_{\text{live}} - \bar{y}_{N-1}$$
$$\bar{X} = \bar{x}_{N-1} + \frac{\delta_x}{N}, \qquad \bar{Y} = \bar{y}_{N-1} + \frac{\delta_y}{N}$$
$$S_{xx,\text{live}} = S_{xx} + \frac{N-1}{N}\delta_x^2, \quad S_{xy,\text{live}} = S_{xy} + \frac{N-1}{N}\delta_x\delta_y, \quad S_{yy,\text{live}} = S_{yy} + \frac{N-1}{N}\delta_y^2$$

Whenever $S_{xx} \le 1.0 \times 10^{-16}$ or $\sigma_\varepsilon \le 1.0 \times 10^{-12}$ (`t-Stat` mode), `EMPTY_VALUE` is emitted cleanly.

---

## 3. Session Sync, Scale & Regime Matrices

### 3.1. Synchronization & Scale Modes

| Setting | Mode | Analytical Behavior |
| :--- | :--- | :--- |
| `InpSyncMode` | `ALPHA_SYNC_ACTIVE_OVERLAP` | Intraday pure overlapping bars; excludes overnight gaps so `t-Stat` noise stays homogeneous. |
| `InpSyncMode` | `ALPHA_SYNC_COMMON_BRIDGE` | Equal-span bridge returns across closed hours; captures earnings/overnight gap Alpha. |
| `InpSyncMode` | `ALPHA_SYNC_TIME_HOLD` | Standard hold on every chart bar; optimal for `D1` charts and 24/7 or 23/5 asset pairs. |
| `InpScaleMode` | `CA_ALPHA_CUM_PCT` | Rolling window net excess return (`%`, 3 digits). Default thresholds: `1.00 / 0.20`. |
| `InpScaleMode` | `CA_ALPHA_BPS_BAR` | Average excess return per active observation (`bps`, 3 digits). |
| `InpScaleMode` | `CA_ALPHA_TSTAT_IR` | Noise-normalized regression t-Statistic (2 digits). Recommended thresholds: `2.00 / 0.50`. |

### 3.2. 5-Zone Alpha Regime Matrix (`CA_ALPHA_COLOR_REGIME`)

Let $L_{\text{high}} = \text{InpHighAlphaLvl}$ (default `1.00`) and $L_{\text{low}} = \text{InpLowAlphaLvl}$ (default `0.20`):

| Color Index | Condition | Default Color | Quantitative Regime Interpretation |
| :---: | :--- | :---: | :--- |
| **0** | $-L_{\text{low}} < \alpha_t < +L_{\text{low}}$ | `clrDarkGray` | Equilibrium / Noise (explained purely by benchmark Beta) |
| **1** | $+L_{\text{low}} \le \alpha_t < +L_{\text{high}}$ | `clrMediumSeaGreen` | Moderate positive excess return |
| **2** | $\alpha_t \ge +L_{\text{high}}$ | `clrDodgerBlue` | Strong positive Alpha outperformance |
| **3** | $-L_{\text{high}} < \alpha_t \le -L_{\text{low}}$ | `clrCoral` | Moderate negative excess return |
| **4** | $\alpha_t \le -L_{\text{high}}$ | `clrCrimson` | Strong negative Alpha underperformance |

---

## 4. Enterprise MTF Fast-Path Protocol

When projecting higher-timeframe Cross-Asset Alpha onto a lower-timeframe execution chart (`InpTimeframe > Period()`):

```text
  HTF Domain (e.g. H1 / D1)
  [ HTF Bar 0 ]────────────────────────>[ HTF Bar 1 ]────────────────────────>[ HTF Forming ]
        │                                     │                                     │
        ▼ (Chronological 2-Pointer Projection)▼                                     ▼
  LTF Domain (e.g. M15)
  [m15][m15][m15][m15][m15][m15][m15][m15][m15][m15][m15][m15][m15][m15][m15][m15][m15][m15]
  └───────────────────┘ └───────────────────┘ └───────────────────┘ └───────────────────────┘
     Flat Step 0           Flat Step 1           Flat Step 2           Forming Block (Live)
```

1. **Multi-Symbol Readiness Guard:** `EnsureAllDataReady()` validates `_Symbol` (if MTF) and `InpBenchmarkSym` via `CDataSync::EnsureHTFDataReady(...)`. `OnTimer()` polls asynchronously once per second and triggers `ChartRedraw(0)` on completion. Transient live gaps return `prev_calculated` rather than `0`.
2. **Extended Benchmark Depth:** On initial sync, `RunFullSync()` fetches up to `4 * InpMaxBars + 500` benchmark bars so a 24-hour benchmark covers 3,000 bars of a 6.5-hour equity chart.
3. **Two-Pointer Sweep & Live Snapping:** Projects HTF Alpha onto LTF candles in $O(N)$ time, while intra-bar ticks update only `live_idx` and assign the forming LTF block located via $O(\log N)$ `ArrayBsearch()`.

---

## 5. Parameters Reference

### === Timeframe & History Settings ===

- **`InpTimeframe`** (*default: `PERIOD_CURRENT`*): Calculation timeframe (`PERIOD_CURRENT` or higher HTF `PERIOD_M15` to `PERIOD_MN1`).
- **`InpMaxBars`** (*default: `3000`*): Maximum target chart lookback horizon (minimum enforced: `200`).

### === Cross-Asset Alpha Core Settings ===

- **`InpBenchmarkSym`** (*default: `"US500"`*): Any valid broker symbol used as benchmark (e.g., `"US500"`, `"USTEC"`, `"VIX"`, `"BTCUSD"`).
- **`InpAlphaPeriod`** (*default: `20`*): Rolling window of valid paired observations (minimum enforced: `4`).
- **`InpSyncMode`** (*default: `ALPHA_SYNC_ACTIVE_OVERLAP`*): Selects `ALPHA_SYNC_ACTIVE_OVERLAP`, `ALPHA_SYNC_COMMON_BRIDGE`, or `ALPHA_SYNC_TIME_HOLD`.
- **`InpScaleMode`** (*default: `CA_ALPHA_CUM_PCT`*): Selects `CA_ALPHA_CUM_PCT`, `CA_ALPHA_BPS_BAR`, or `CA_ALPHA_TSTAT_IR`.

### === Visual Settings - Alpha Curve ===

- **`InpPlotStyle`** (*default: `CA_ALPHA_PLOT_HISTOGRAM`*): Selects `CA_ALPHA_PLOT_HISTOGRAM` (`0.0` level omitted) or `CA_ALPHA_PLOT_LINE` (`0.0` level shown).
- **`InpColorMode`** (*default: `CA_ALPHA_COLOR_REGIME`*): Selects `CA_ALPHA_COLOR_REGIME`, `CA_ALPHA_COLOR_SIGN`, or `CA_ALPHA_COLOR_SINGLE`.
- **`InpHighAlphaLvl`** (*default: `1.00`*): Strong Alpha threshold (calibrate to `2.00` when using `CA_ALPHA_TSTAT_IR`).
- **`InpLowAlphaLvl`** (*default: `0.20`*): Noise dead-zone threshold (`0.0 <= Low < High`; calibrate to `0.50` for `tStat`).
- **`InpLineStyle`**, **`InpLineWidth`**, **`InpColorSingle`**, **`InpColorNeutral`**, **`InpColorPosNorm`**, **`InpColorPosHigh`**, **`InpColorNegNorm`**, **`InpColorNegHigh`**: Complete styling customization.

### === Reference Level Lines ===

- **`InpShowRefLevels`** (*default: `true`*): Displays `+InpHighAlphaLvl` and `-InpHighAlphaLvl` (plus `0.0` in Line mode).
- **`InpLevelColor`**, **`InpLevelStyle`**: Color and style of reference lines.

---

## 6. Quantitative Trading Playbooks

```text
┌────────────────────────────────────────────────────────────────────────┐
│                       ALPHA PRO PLAYBOOKS                              │
├────────────────────────────────────────────────────────────────────────┤
│ 1. Pure Stock Selection:    Use ALPHA_SYNC_ACTIVE_OVERLAP + tStat >= 2 │
│                             to isolate NVDA/SAP idiosyncratic strength.│
│ 2. Overnight Gap Alpha:     Use ALPHA_SYNC_COMMON_BRIDGE to capture    │
│                             pre-market/earnings excess returns vs index│
│ 3. Crypto Altcoin Leaders:  Attach on ETH/SOL vs BTCUSD (Time-Hold) to │
│                             spot capital rotating out of BTC into alts.│
│ 4. D1 Institutional Alpha:  Project D1 tStat Alpha onto M15 execution  │
│                             charts to align intraday trades with macro.│
└────────────────────────────────────────────────────────────────────────┘
```

### 6.1. Playbook 1: Intraday Equity Alpha Isolation (`Overlap` + `t-Stat`)

- **Setup:** Attach `Alpha_Pro` on `NVDA` or `SAP` (`M15`) with `InpBenchmarkSym = "US500"`, `InpSyncMode = ALPHA_SYNC_ACTIVE_OVERLAP`, `InpScaleMode = CA_ALPHA_TSTAT_IR`, `InpHighAlphaLvl = 2.0`, `InpLowAlphaLvl = 0.5`.
- **Logic:** Filters out broad index movement cleanly during overlapping cash hours. Only take momentum long breakouts when `t-Stat >= +2.0` (`clrDodgerBlue`), confirming statistically significant institutional accumulation in the single stock.

### 6.2. Playbook 2: Earnings & Gap Excess Return (`Bridge` Mode)

- **Setup:** Switch `InpSyncMode = ALPHA_SYNC_COMMON_BRIDGE`, `InpScaleMode = CA_ALPHA_CUM_PCT`.
- **Logic:** Directly measures whether a stock's opening gap represents true idiosyncratic Alpha (`>= +1.0%` beyond index Beta) or merely passive index tracking (`clrDarkGray`).

### 6.3. Playbook 3: Crypto Altcoin Rotation (`BTCUSD` Benchmark)

- **Setup:** On `SOLUSD` or `ETHUSD` (`H1`), set `InpBenchmarkSym = "BTCUSD"`, `InpSyncMode = ALPHA_SYNC_TIME_HOLD`.
- **Logic:** Because crypto trades 24/7, `TIME_HOLD` captures every bar. Rising positive Alpha (`>= +1.0%` or `t-Stat >= +2.0`) identifies altcoins leading capital inflows ahead of broader market rallies.

### 6.4. Playbook 4: Daily (`D1`) Macro Alpha Gating

- **Setup:** Set `InpTimeframe = PERIOD_D1` on an intraday execution chart.
- **Logic:** Eliminates intraday noise and session mismatches, gating intraday setups strictly toward assets exhibiting positive multi-week daily Alpha.

> **Risk & Testing Disclaimer:** This indicator implements statistical ordinary least squares regression across asynchronous time series strictly for analytical and research purposes. It does not guarantee profitability or risk-free trading. All strategies and automated systems built upon this indicator require thorough out-of-sample validation and forward testing; historical backtest results do not guarantee future performance.

---

## 7. Indicator Buffer Map & Developer API

**Alpha Pro** outputs 2 native buffers bound to 1 plot, formatted to 3 decimal places (`Cum%` / `bps`) or 2 decimal places (`t-Stat`).

### Output Buffer Indexing

| Buffer Index | Identifier | Buffer Type | Values & Meaning |
| :---: | :--- | :---: | :--- |
| **0** | `BufferAlpha` | `INDICATOR_DATA` | Rolling Cross-Asset Alpha (`EMPTY_VALUE` during warmup or degenerate variance/noise; holds last active reading during closed gaps) |
| **1** | `BufferAlphaColor` | `INDICATOR_COLOR_INDEX` | `0.0` = Noise, `1.0` = Pos Normal, `2.0` = Pos Strong, `3.0` = Neg Normal, `4.0` = Neg Strong |

*All buffers strictly preserve non-series chronological ordering internally (`ArraySetAsSeries = false`), with the live bar at `rates_total - 1`.*

### Expert Advisor / Quantitative Integration (`iCustom`)

```mql5
//--- Create handle for Native or MTF Cross-Asset Alpha Pro (t-Stat Overlap Mode vs US500)
int handle = iCustom(_Symbol, _Period, "Alpha_Pro",
                     PERIOD_CURRENT,             // InpTimeframe
                     3000,                       // InpMaxBars
                     "US500",                    // InpBenchmarkSym
                     20,                         // InpAlphaPeriod
                     ALPHA_SYNC_ACTIVE_OVERLAP,  // InpSyncMode
                     CA_ALPHA_TSTAT_IR           // InpScaleMode
                     // ... visual & level parameters fall back to defaults
                    );

if(handle == INVALID_HANDLE)
  {
   Print("Critical Error: Failed to create Alpha_Pro handle.");
   return;
  }

//--- Read latest finalized (closed bar) Cross-Asset Alpha value
double alpha_val[];
ArraySetAsSeries(alpha_val, true);

if(CopyBuffer(handle, 0, 1, 2, alpha_val) == 2)
  {
   double alpha_curr = alpha_val[0]; // Closed bar (Bar 1)

   if(alpha_curr != EMPTY_VALUE)
     {
      // Example Strategy Filter: Statistically significant idiosyncratic outperformance (t-Stat >= +2.0)
      if(alpha_curr >= 2.0)
        {
         // Symbol demonstrates genuine upward Alpha independent of US500 Beta
        }
     }
  }
```
