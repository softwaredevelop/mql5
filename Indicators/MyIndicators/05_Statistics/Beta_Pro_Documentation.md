# Beta Pro (v1.00)

## Institutional Universal Cross-Asset Rolling Beta Engine with Asynchronous Session Synchronization

**Enterprise Ultra Edition — Overlap / Bridge / Hold Session Sync & Zero-Drift Chan O(1) Engine for MetaTrader 5*

---

## 1. Executive Summary & Clean-Slate Architecture

**Beta Pro (v1.00)** is the universal cross-asset rolling Beta ($\beta$) oscillator of the Professional MQL5 Suite. Unlike FX-specific Beta engines designed around homogeneous 24/5 currency pairs, **Beta Pro** compares any chart instrument (`NVDA`, `SAP`, `USTEC`, `BTCUSD`, `XAUUSD`) against any classic macro or sector benchmark (`US500`, `USTEC`, `VIX`, `BTCUSD`)—even when their trading hours differ dramatically (e.g., `USTEC 01:00–24:00` vs `NVDA 11:05–02:55` vs `SAP 16:30–23:00` vs `VIX 01:00–23:59`).

Naive multi-symbol indicators fail on mismatched trading hours due to **zero-padding bias** (inserting artificial `0.0` returns while one market is closed) and **opening-gap misalignment** (matching a 17-hour overnight gap on one asset against a single 15-minute bar on another). **Beta Pro** solves both via an **Observation-Stream Synchronization Engine (`Beta_Calculator.mqh` v1.00)** offering three selectable synchronization modes:

```text
┌────────────────────────────────────────────────────────────────────────┐
│                    BETA PRO ARCHITECTURAL OVERVIEW                     │
├────────────────────────────────────────────────────────────────────────┤
│ 1. 3-Mode Session Sync        • BETA_SYNC_ACTIVE_OVERLAP (No-Gap Pure) │
│    (m_obs_x[] / m_obs_y[])    • BETA_SYNC_COMMON_BRIDGE (Full Gap Sync)│
│                               • BETA_SYNC_TIME_HOLD (24/7 or D1 Charts)│
├────────────────────────────────────────────────────────────────────────┤
│ 2. Asynchronous History Fetch • Automatically pulls up to 4x benchmark │
│                                 bars to cover 24h vs 6.5h sessions     │
├────────────────────────────────────────────────────────────────────────┤
│ 3. Benchmark Inversion Option • InpInvertBench flips benchmark sign    │
│                                 (e.g., convert VIX into stress-beta)   │
├────────────────────────────────────────────────────────────────────────┤
│ 4. Zero-Drift Chan O(1) Math  • Exact 2-pass centered closed-bar math  │
│                               • Chan (N-1)+1 identity on active ticks  │
├────────────────────────────────────────────────────────────────────────┤
│ 5. 2026 MTF Fast-Path Protocol• Multi-symbol CDataSync daemon + 2-ptr  │
│                                 sweep + ArrayBsearch live snapping     │
└────────────────────────────────────────────────────────────────────────┘
```

---

## 2. Mathematical Foundations: Observation Sync & Chan $O(1)$ Beta

```text
   BENCHMARK SYMBOL (e.g., US500 / VIX)       TARGET SYMBOL (_Symbol)
                  │                                      │
                  └──────────────────┬───────────────────┘
                                     ▼
            EvaluatePairStep(t, b_time, tf_sec, max_gap_sec)
            ├── Inactive Bar  ──> Hold m_closed_beta_val (Zero Dilution)
            └── Valid Active  ──> Append (x_obs, y_obs) to Observation Window
                                     │
                                     ▼
        Closed Obs: Exact 2-Pass Centered Cov(X,Y) / Var(X) over N pairs
        Live Ticks: Chan O(1) Update if active, or Hold m_closed_beta_val
```

### 2.1. Active Benchmark Bar Detection & Gap Filtering

For a chart bar timestamp $t = \text{ref\_time}[i]$ and the latest benchmark bar timestamp $b_{\text{time}} \le t$, the benchmark is classified as **actively trading** during that candle interval if:

$$\text{bench\_active} = \left(b_{\text{time}} > 0 \;\land\; t \ge b_{\text{time}} \;\land\; (t - b_{\text{time}}) < \text{tf\_sec}\right)$$

From this active-session gate, `EvaluatePairStep()` builds the observation stream $(X_m, Y_m)$ according to `InpSyncMode`:

1. **`BETA_SYNC_ACTIVE_OVERLAP` (Intraday Pure Overlap — Default):**
   An observation pair is appended **only** when both symbols are active and the elapsed time since the previous common active bar satisfies $\Delta t \le \text{max\_gap\_sec}$ (where $\text{max\_gap\_sec} = 1.5 \times \text{tf\_sec}$ on intraday timeframes and unconstrained on `D1+` charts to allow weekend transitions):
   $$X_m = s_{\text{bench}} \cdot \ln\left(\frac{B(t)}{B(t_{\text{prev}})}\right), \qquad Y_m = \ln\left(\frac{P(t)}{P(t_{\text{prev}})}\right)$$
   Closed-market intervals and opening-gap bars re-anchor the reference prices without polluting the variance/covariance window. While inactive, `Beta[i]` holds the last valid active reading.

2. **`BETA_SYNC_COMMON_BRIDGE` (Full Overnight Bridge):**
   Whenever both symbols share an active bar, returns are measured from the **most recent previous common active bar** $t_{\text{last\_common}}$, bridging closed sessions identically on both instruments:
   $$X_m = s_{\text{bench}} \cdot \ln\left(\frac{B(t)}{B(t_{\text{last\_common}})}\right), \qquad Y_m = \ln\left(\frac{P(t)}{P(t_{\text{last\_common}})}\right)$$

3. **`BETA_SYNC_TIME_HOLD` (Standard Two-Pointer Hold):**
   Records an observation on every chart bar, holding the prior benchmark close ($X_m = 0.0$) during inactive gaps. Designed for homogeneous 24/7 or 23/5 markets (`BTC` vs `ETH`, `US500` vs `USTEC`) and Daily (`D1`) charts.

### 2.2. Centered Rolling Beta & Chan $O(1)$ Live-Tick Identity

Over the latest $N = \text{InpBetaPeriod}$ paired observations $[m - N + 1, m]$:

$$\beta_m = \frac{\sum_{j=0}^{N-1} (X_{m-j} - \bar{X}_m)(Y_{m-j} - \bar{Y}_m)}{\sum_{j=0}^{N-1} (X_{m-j} - \bar{X}_m)^2}$$

When a new bar opens, the engine caches exact centered moments over the $N - 1$ finalized observation pairs ($\bar{x}_{N-1}, \bar{y}_{N-1}, S_{xx}, S_{xy}$). On live intra-bar ticks, if the current bar forms a valid active observation $(X_{\text{live}}, Y_{\text{live}})$, Beta updates in $O(1)$ time with zero drift:

$$\delta_x = X_{\text{live}} - \bar{x}_{N-1}, \qquad \delta_y = Y_{\text{live}} - \bar{y}_{N-1}$$
$$\beta_{\text{live}} = \frac{S_{xy} + \frac{N - 1}{N}\, \delta_x\, \delta_y}{S_{xx} + \frac{N - 1}{N}\, \delta_x^2}$$

If the benchmark is currently closed or the forming candle is an unbridged opening-gap bar in `Overlap` mode, `Beta` holds `m_closed_beta_val` in $O(1)$ time. Whenever $S_{xx} \le 1.0 \times 10^{-16}$, `EMPTY_VALUE` is emitted cleanly.

---

## 3. Session Sync & Regime Classification Matrices

### 3.1. Session Synchronization Mode Comparison

| Mode | Handling of Closed Market | Handling of Opening Gap | Optimal Instrument Pairings |
| :--- | :--- | :--- | :--- |
| `BETA_SYNC_ACTIVE_OVERLAP` | Holds last valid Beta (no `0.0` dilution) | Excluded; re-anchors cleanly at open | Intraday equities vs futures (`SAP` vs `USTEC`, `NVDA` vs `US500`) |
| `BETA_SYNC_COMMON_BRIDGE` | Holds last valid Beta until re-open | Included via equal-span bridge return | Capturing overnight earnings/macro reactions alongside intraday beta |
| `BETA_SYNC_TIME_HOLD` | Inserts `X = 0.0` return | Unbridged single-bar return | `D1` daily charts, 24/7 Crypto (`BTC` vs `ETH`), 23/5 Indices (`US500` vs `USTEC`) |

### 3.2. 5-Zone Beta Sensitivity Matrix (`CA_BETA_COLOR_REGIME`)

Let $L_{\text{high}} = \text{InpHighBetaLvl}$ (default `1.00`) and $L_{\text{low}} = \text{InpLowBetaLvl}$ (default `0.25`):

| Color Index | Condition | Default Color | Quantitative Regime Interpretation |
| :---: | :--- | :---: | :--- |
| **0** | $-L_{\text{low}} < \beta_t < +L_{\text{low}}$ | `clrDarkGray` | Neutral / Decoupled from benchmark |
| **1** | $+L_{\text{low}} \le \beta_t < +L_{\text{high}}$ | `clrMediumSeaGreen` | Defensive positive Beta (lower volatility than benchmark) |
| **2** | $\beta_t \ge +L_{\text{high}}$ | `clrDodgerBlue` | Aggressive High-Beta (amplifies benchmark swings) |
| **3** | $-L_{\text{high}} < \beta_t \le -L_{\text{low}}$ | `clrCoral` | Moderate inverse relationship |
| **4** | $\beta_t \le -L_{\text{high}}$ | `clrCrimson` | Strong inverse relationship (e.g., `VIX` or inverse hedge) |

---

## 4. Enterprise MTF Fast-Path Protocol

When projecting higher-timeframe Cross-Asset Beta onto a lower-timeframe execution chart (`InpTimeframe > Period()`):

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

1. **Multi-Symbol Readiness Guard:** `EnsureAllDataReady()` validates `_Symbol` (if MTF) and `InpBenchmarkSym` via `CDataSync::EnsureHTFDataReady(...)`. During asynchronous server downloads, `OnTimer()` polls once per second and triggers `ChartRedraw(0)` once synchronized. Transient live gaps return `prev_calculated` rather than `0`.
2. **Extended Benchmark Depth:** On initial sync, `RunFullSync()` automatically requests up to `4 * InpMaxBars + 500` benchmark bars so a 24-hour benchmark fully covers 3,000 bars of a 6.5-hour cash equity chart.
3. **Two-Pointer Sweep & Live Snapping:** Projects HTF Beta onto LTF bars in $O(N)$ time, while intra-bar ticks update only `live_idx` and vector-assign the forming LTF block located via $O(\log N)$ `ArrayBsearch()`.

---

## 5. Parameters Reference

### === Timeframe & History Settings ===

- **`InpTimeframe`** (*default: `PERIOD_CURRENT`*): Calculation timeframe (`PERIOD_CURRENT` or higher HTF `PERIOD_M15` to `PERIOD_MN1`).
- **`InpMaxBars`** (*default: `3000`*): Maximum target chart lookback horizon (minimum enforced: `200`).

### === Cross-Asset Beta Core Settings ===

- **`InpBenchmarkSym`** (*default: `"US500"`*): Any valid broker symbol used as benchmark (e.g., `"US500"`, `"USTEC"`, `"VIX"`, `"BTCUSD"`).
- **`InpBetaPeriod`** (*default: `20`*): Rolling window of valid paired observations (minimum enforced: `3`).
- **`InpSyncMode`** (*default: `BETA_SYNC_ACTIVE_OVERLAP`*): Selects `BETA_SYNC_ACTIVE_OVERLAP`, `BETA_SYNC_COMMON_BRIDGE`, or `BETA_SYNC_TIME_HOLD`.
- **`InpInvertBench`** (*default: `false`*): Multiplies benchmark returns by `-1.0` (useful when benchmarking equities against `VIX`).

### === Visual Settings - Beta Curve ===

- **`InpColorMode`** (*default: `CA_BETA_COLOR_REGIME`*): Selects `CA_BETA_COLOR_REGIME`, `CA_BETA_COLOR_SIGN`, or `CA_BETA_COLOR_SINGLE`.
- **`InpHighBetaLvl`** (*default: `1.00`*): High-Beta threshold (`>= 1.00`; calibrate to e.g. `1.50` for high-beta tech stocks).
- **`InpLowBetaLvl`** (*default: `0.25`*): Neutral / decoupled threshold (`0.0 <= Low < High`).
- **`InpLineStyle`** (*default: `STYLE_SOLID`*): Line stroke style.
- **`InpLineWidth`** (*default: `2`*): Line thickness.
- **`InpColorSingle`**, **`InpColorNeutral`**, **`InpColorPosNorm`**, **`InpColorPosHigh`**, **`InpColorNegNorm`**, **`InpColorNegHigh`**: Full 5-zone color customization.

### === Reference Level Lines ===

- **`InpShowRefLevels`** (*default: `true`*): Displays `+InpHighBetaLvl`, `0.0`, and `-InpHighBetaLvl` horizontal guide lines.
- **`InpLevelColor`** (*default: `clrDarkGray`*): Color of reference levels.
- **`InpLevelStyle`** (*default: `STYLE_DOT`*): Style of reference levels.

---

## 6. Quantitative Trading Playbooks

```text
┌────────────────────────────────────────────────────────────────────────┐
│                       BETA PRO PLAYBOOKS                               │
├────────────────────────────────────────────────────────────────────────┤
│ 1. High-Beta Equity Rotation: Target NVDA/tech stocks when Beta >= 1.5 │
│                               during US500/USTEC bullish breakouts.    │
│ 2. Intraday Overlap Purity:   Use BETA_SYNC_ACTIVE_OVERLAP for SAP vs  │
│                               USTEC on M15 to eliminate overnight gaps.│
│ 3. VIX Stress Sensitivity:    Attach Beta Pro vs VIX (InpInvertBench = │
│                               true) to measure equity panic leverage.  │
│ 4. Daily (D1) Structural Beta:Project D1 Beta onto M15 charts for clean│
│                               macro beta-weighted position sizing.     │
└────────────────────────────────────────────────────────────────────────┘
```

### 6.1. Playbook 1: Asynchronous Intraday Equity vs. Futures Beta (`Overlap` Mode)

- **Setup:** Attach `Beta_Pro` on `SAP` (`M15`) with `InpBenchmarkSym = "USTEC"`, `InpSyncMode = BETA_SYNC_ACTIVE_OVERLAP`.
- **Logic:** Excludes the 17.5-hour European overnight closure gap and computes pure 15-minute sensitivity strictly during the `16:30–23:00` overlapping session, preventing morning gap spikes from distorting intraday Beta.

### 6.2. Playbook 2: Earnings / Overnight Gap Sensitivity (`Bridge` Mode)

- **Setup:** Switch `InpSyncMode = BETA_SYNC_COMMON_BRIDGE` on `NVDA` (`M15` or `H1`) vs `"US500"`.
- **Logic:** Pairs `NVDA`'s pre-market/open jumps against `US500`'s exact cumulative move over the identical closed interval, capturing macro overnight sensitivity cleanly.

### 6.3. Playbook 3: Inverted Volatility Stress Beta (`VIX` Benchmark)

- **Setup:** On `US500` or `USTEC`, set `InpBenchmarkSym = "VIX"`, `InpInvertBench = true`, `InpHighBetaLvl = 0.25`, `InpLowBetaLvl = 0.05`.
- **Logic:** Tracks how aggressively the index responds per 1% inverse swing in implied volatility (`VIX`).

### 6.4. Playbook 4: Daily (`D1`) Macro Beta Weighting on Intraday Charts

- **Setup:** Set `InpTimeframe = PERIOD_D1`, `InpSyncMode = BETA_SYNC_TIME_HOLD` on an `M15` equity or crypto chart.
- **Logic:** Eliminates all intraday session-hour asymmetry and projects stationary daily Beta (`20` trading days ~ 1 month) for portfolio hedging and risk parity sizing.

> **Risk & Testing Disclaimer:** This indicator implements statistical ordinary least squares regression across asynchronous time series strictly for analytical and research purposes. It does not guarantee profitability or risk-free trading. All strategies, hedging ratios, and automated systems built upon this indicator require thorough out-of-sample validation and forward testing; historical backtest results do not guarantee future performance.

---

## 7. Indicator Buffer Map & Developer API

**Beta Pro** outputs 2 native buffers bound to 1 plot, formatted to 3 decimal places (`INDICATOR_DIGITS = 3`).

### Output Buffer Indexing

| Buffer Index | Identifier | Buffer Type | Values & Meaning |
| :---: | :--- | :---: | :--- |
| **0** | `BufferBeta` | `INDICATOR_DATA` | Rolling Cross-Asset Beta (`EMPTY_VALUE` during warmup or degenerate variance; holds last active reading during closed gaps) |
| **1** | `BufferBetaColor` | `INDICATOR_COLOR_INDEX` | `0.0` = Neutral, `1.0` = Pos Normal, `2.0` = Pos High, `3.0` = Neg Normal, `4.0` = Neg High |

*All buffers strictly maintain non-series chronological ordering internally (`ArraySetAsSeries = false`), with the live bar at `rates_total - 1`.*

### Expert Advisor / Quantitative Integration (`iCustom`)

```mql5
//--- Create handle for Native or MTF Cross-Asset Beta Pro (Active Overlap Mode vs US500)
int handle = iCustom(_Symbol, _Period, "Beta_Pro",
                     PERIOD_CURRENT,             // InpTimeframe
                     3000,                       // InpMaxBars
                     "US500",                    // InpBenchmarkSym
                     20,                         // InpBetaPeriod
                     BETA_SYNC_ACTIVE_OVERLAP,   // InpSyncMode
                     false                       // InpInvertBench
                     // ... visual & level parameters fall back to defaults
                    );

if(handle == INVALID_HANDLE)
  {
   Print("Critical Error: Failed to create Beta_Pro handle.");
   return;
  }

//--- Read latest finalized (closed bar) Cross-Asset Beta value
double beta_val[];
ArraySetAsSeries(beta_val, true);

if(CopyBuffer(handle, 0, 1, 2, beta_val) == 2)
  {
   double beta_curr = beta_val[0]; // Closed bar (Bar 1)

   if(beta_curr != EMPTY_VALUE)
     {
      // Example Strategy Filter: Identify High-Beta momentum leader (>= 1.25 vs US500)
      if(beta_curr >= 1.25)
        {
         // Symbol amplifies US500 moves with High-Beta leverage
        }
     }
  }
```
