# Correlation Pro (v2.00)

## Institutional Universal Cross-Asset Rolling Pearson Correlation Engine

**Enterprise Ultra Edition — Overlap / Bridge / Hold Session Sync & Zero-Drift Chan O(1) Engine for MetaTrader 5*

---

## 1. Executive Summary & Clean-Slate Architecture

**Correlation Pro (v2.00)** is the universal cross-asset rolling Pearson correlation ($r \in [-1.0, +1.0]$) oscillator of the Professional MQL5 Suite. Completing the general cross-asset trio alongside **Beta Pro (v1.00)** and **Alpha Pro (v1.00)**, it measures co-movement between any chart instrument (`NVDA`, `SAP`, `USTEC`, `BTCUSD`, `XAUUSD`) and any classic macro benchmark (`US500`, `USTEC`, `VIX`, `BTCUSD`)—even across mismatched market hours.

Engineered around an **Observation-Stream Synchronization Engine (`Correlation_Calculator.mqh` v2.00)**, it avoids closed-market zero-padding bias and overnight opening-gap misalignment through three selectable synchronization modes (`Overlap`, `Bridge`, `Hold`), while delivering strict $O(1)$ live-tick updates via Chan’s parallel moments identity:

```text
┌────────────────────────────────────────────────────────────────────────┐
│                  CORRELATION PRO ARCHITECTURAL OVERVIEW                │
├────────────────────────────────────────────────────────────────────────┤
│ 1. 3-Mode Session Sync        • CORR_SYNC_ACTIVE_OVERLAP (No-Gap Pure) │
│    (m_obs_x[] / m_obs_y[])    • CORR_SYNC_COMMON_BRIDGE (Full Gap)     │
│                               • CORR_SYNC_TIME_HOLD (24/7 or D1)       │
├────────────────────────────────────────────────────────────────────────┤
│ 2. Stationary Return Math     • CA_CORR_LOG_RETURNS (Default, exact)   │
│                               • CA_CORR_RAW_PRICE (Active-session prices│
├────────────────────────────────────────────────────────────────────────┤
│ 3. Benchmark Inversion Option • InpInvertBench flips benchmark sign    │
│                                 (e.g., VIX inverse panic alignment)    │
├────────────────────────────────────────────────────────────────────────┤
│ 4. Zero-Drift Chan O(1) Math  • Exact 2-pass centered closed-bar math  │
│                               • Chan (N-1)+1 identity + [-1, +1] clamp │
├────────────────────────────────────────────────────────────────────────┤
│ 5. 2026 MTF Fast-Path Protocol• Multi-symbol CDataSync daemon + 2-ptr  │
│                                 sweep + ArrayBsearch live snapping     │
└────────────────────────────────────────────────────────────────────────┘
```

---

## 2. Mathematical Foundations: Observation Sync, Pearson $r$ & Chan $O(1)$

```text
   BENCHMARK SYMBOL (e.g., US500 / VIX)       TARGET SYMBOL (_Symbol)
                  │                                      │
                  └──────────────────┬───────────────────┘
                                     ▼
            EvaluatePairStep(t, b_time, tf_sec, max_gap_sec)
            ├── Inactive Bar  ──> Hold m_closed_corr_val (Zero Dilution)
            └── Valid Active  ──> Append (x_obs, y_obs) to Observation Window
                                     │
                                     ▼
        r[m] = Clamp( Sxy / sqrt(Sxx * Syy), -1.0, +1.0 ) over N pairs
        Live Ticks: Chan O(1) Update if active, or Hold m_closed_corr_val
```

### 2.1. Active Benchmark Gate & Observation Modes

For chart bar timestamp $t = \text{ref\_time}[i]$ and latest benchmark bar timestamp $b_{\text{time}} \le t$:

$$\text{bench\_active} = \left(b_{\text{time}} > 0 \;\land\; t \ge b_{\text{time}} \;\land\; (t - b_{\text{time}}) < \text{tf\_sec}\right)$$

Depending on `InpSyncMode` and `InpDataMode`:

1. **`CORR_SYNC_ACTIVE_OVERLAP` (Default — Intraday Pure Overlap):**
   - In `CA_CORR_LOG_RETURNS` mode, appends $(X_m, Y_m)$ strictly when both symbols are active and $\Delta t \le \text{max\_gap\_sec}$ (`1.5 * tf_sec` intraday; unconstrained on `D1+` charts), eliminating overnight gaps and zero-padding.
   - In `CA_CORR_RAW_PRICE` mode, records $(s_{\text{bench}} \cdot B_t, P_t)$ strictly during active bars so closed hours do not repeat stale prices into the window.
   - During closed gaps, `Correlation[i]` holds `m_closed_corr_val`.
2. **`CORR_SYNC_COMMON_BRIDGE` (Full Overnight Bridge):**
   Measures cumulative log-returns across identical spans from the previous common active bar $t_{\text{last\_common}}$ to $t$, folding overnight moves identically on both symbols.
3. **`CORR_SYNC_TIME_HOLD` (Standard Hold):**
   Records every chart bar, holding the prior benchmark close ($X_m = 0.0$ for returns) during inactive periods. Best for homogeneous 24/7 or 23/5 instruments (`BTC` vs `ETH`, `US500` vs `USTEC`) and `D1` charts.

### 2.2. Pearson Correlation Formula & Numerical Guards

Over the latest $N = \text{InpCorrPeriod}$ paired observations ($N \ge 3$):

$$r_m = \max\left(-1.0,\; \min\left(+1.0,\; \frac{S_{xy, m}}{\sqrt{S_{xx, m} \cdot S_{yy, m}}}\right)\right)$$

- Whenever $S_{xx, m} \le 1.0 \times 10^{-16}$ or $S_{yy, m} \le 1.0 \times 10^{-16}$, division is bypassed and `EMPTY_VALUE` is emitted cleanly.
- Output clamping strictly prevents IEEE-754 rounding artifacts from exceeding $[-1.0, +1.0]$.

### 2.3. Zero-Drift Chan $O(1)$ Live-Tick Identity

When a new bar opens, centered moments over the $N - 1$ finalized observation pairs ($\bar{x}_{N-1}, \bar{y}_{N-1}, S_{xx}, S_{xy}, S_{yy}$) are cached once. On active live intra-bar ticks, $r_{\text{live}}$ updates in $O(1)$ time without loops:

$$\delta_x = X_{\text{live}} - \bar{x}_{N-1}, \qquad \delta_y = Y_{\text{live}} - \bar{y}_{N-1}$$
$$S_{xx,\text{live}} = S_{xx} + \frac{N-1}{N}\delta_x^2, \quad S_{yy,\text{live}} = S_{yy} + \frac{N-1}{N}\delta_y^2, \quad S_{xy,\text{live}} = S_{xy} + \frac{N-1}{N}\delta_x\delta_y$$

---

## 3. Session Sync & Regime Classification Matrices

### 3.1. Synchronization, Data & Color Modes

| Setting | Mode | Analytical Behavior |
| :--- | :--- | :--- |
| `InpSyncMode` | `CORR_SYNC_ACTIVE_OVERLAP` | Intraday pure overlapping bars; excludes overnight gaps and closed-market price repetition. |
| `InpSyncMode` | `CORR_SYNC_COMMON_BRIDGE` | Equal-span bridge returns across closed hours; captures overnight macro synchronization. |
| `InpSyncMode` | `CORR_SYNC_TIME_HOLD` | Standard hold on every chart bar; optimal for `D1` charts and 24/7 or 23/5 pairs. |
| `InpDataMode` | `CA_CORR_LOG_RETURNS` | Computes correlation on stationary log-returns (eliminates trend bias). |
| `InpDataMode` | `CA_CORR_RAW_PRICE` | Computes correlation on closing prices detrended within the rolling window. |
| `InpColorMode` | `CA_CORR_COLOR_REGIME` | Full 5-zone strength coloring using `InpWeakLevel` and `InpStrongLevel`. |
| `InpColorMode` | `CA_CORR_COLOR_SIGN` | Binary split: Positive (`Color Index 1`) vs Negative (`Color Index 3`). |
| `InpColorMode` | `CA_CORR_COLOR_SINGLE` | Uniform single-color curve (`InpColorSingle`). |

### 3.2. 5-Zone Correlation Strength Matrix (`CA_CORR_COLOR_REGIME`)

Let $L_{\text{strong}} = \text{InpStrongLevel}$ (default `0.70`) and $L_{\text{weak}} = \text{InpWeakLevel}$ (default `0.30`):

| Color Index | Condition | Default Color | Quantitative Regime Interpretation |
| :---: | :--- | :---: | :--- |
| **0** | $-L_{\text{weak}} < r_t < +L_{\text{weak}}$ | `clrDarkGray` | Uncorrelated / Independent movement |
| **1** | $+L_{\text{weak}} \le r_t < +L_{\text{strong}}$ | `clrMediumSeaGreen` | Moderate positive co-movement |
| **2** | $r_t \ge +L_{\text{strong}}$ | `clrDodgerBlue` | Strong positive synchronization |
| **3** | $-L_{\text{strong}} < r_t \le -L_{\text{weak}}$ | `clrCoral` | Moderate negative / inverse co-movement |
| **4** | $r_t \le -L_{\text{strong}}$ | `clrCrimson` | Strong negative / mirror-image inversion |

---

## 4. Enterprise MTF Fast-Path Protocol

When projecting higher-timeframe Cross-Asset Correlation onto a lower-timeframe execution chart (`InpTimeframe > Period()`):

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
3. **Two-Pointer Sweep & Live Snapping:** Projects HTF Correlation onto LTF candles in $O(N)$ time, while intra-bar ticks update only `live_idx` and vector-assign the forming LTF block located via $O(\log N)$ `ArrayBsearch()`.

---

## 5. Parameters Reference

### === Timeframe & History Settings ===

- **`InpTimeframe`** (*default: `PERIOD_CURRENT`*): Calculation timeframe (`PERIOD_CURRENT` or higher HTF `PERIOD_M15` to `PERIOD_MN1`).
- **`InpMaxBars`** (*default: `3000`*): Maximum target chart lookback horizon (minimum enforced: `200`).

### === Cross-Asset Correlation Core Settings ===

- **`InpBenchmarkSym`** (*default: `"US500"`*): Any valid broker symbol used as benchmark (e.g., `"US500"`, `"USTEC"`, `"VIX"`, `"BTCUSD"`).
- **`InpCorrPeriod`** (*default: `20`*): Rolling window of valid paired observations (minimum enforced: `3`).
- **`InpSyncMode`** (*default: `CORR_SYNC_ACTIVE_OVERLAP`*): Selects `CORR_SYNC_ACTIVE_OVERLAP`, `CORR_SYNC_COMMON_BRIDGE`, or `CORR_SYNC_TIME_HOLD`.
- **`InpDataMode`** (*default: `CA_CORR_LOG_RETURNS`*): Selects `CA_CORR_LOG_RETURNS` or `CA_CORR_RAW_PRICE`.
- **`InpInvertBench`** (*default: `false`*): Multiplies benchmark series by `-1.0` (useful when aligning inverse benchmarks like `VIX`).

### === Visual Settings - Correlation Curve ===

- **`InpFixScale`** (*default: `true`*): Locks subwindow Y-axis to `[-1.05, +1.05]`.
- **`InpColorMode`** (*default: `CA_CORR_COLOR_REGIME`*): Selects `CA_CORR_COLOR_REGIME`, `CA_CORR_COLOR_SIGN`, or `CA_CORR_COLOR_SINGLE`.
- **`InpStrongLevel`** (*default: `0.70`*): Strong correlation threshold (`0.10 .. 1.00`).
- **`InpWeakLevel`** (*default: `0.30`*): Uncorrelated dead-zone threshold (`0.00 .. InpStrongLevel`).
- **`InpLineStyle`**, **`InpLineWidth`**, **`InpColorSingle`**, **`InpColorNeutral`**, **`InpColorPosNorm`**, **`InpColorPosStrong`**, **`InpColorNegNorm`**, **`InpColorNegStrong`**: Complete visual styling customization.

### === Reference Level Lines ===

- **`InpShowRefLevels`** (*default: `true`*): Displays `+InpStrongLevel`, `0.0`, and `-InpStrongLevel` horizontal guide lines.
- **`InpLevelColor`**, **`InpLevelStyle`**: Color and style of reference lines.

---

## 6. Quantitative Trading Playbooks

```text
┌────────────────────────────────────────────────────────────────────────┐
│                     CORRELATION PRO PLAYBOOKS                          │
├────────────────────────────────────────────────────────────────────────┤
│ 1. Intraday Equity Sync:    Use CORR_SYNC_ACTIVE_OVERLAP for SAP vs    │
│                             USTEC on M15 to eliminate gap noise.       │
│ 2. Crypto Lead-Lag Filter:  Confirm ETH/SOL breakouts with BTCUSD when │
│                             r >= +0.70 (Time-Hold, Log-Returns).       │
│ 3. VIX Inverse Stress Lock: Track US500 vs VIX (r <= -0.70 confirms    │
│                             pure volatility-driven equity selloffs).   │
│ 4. D1 Portfolio Hedging:    Project D1 correlation onto M15 charts to  │
│                             avoid overlapping equity/index risk.       │
└────────────────────────────────────────────────────────────────────────┘
```

### 6.1. Playbook 1: Pure Overlapping Equity-to-Index Correlation (`Overlap` Mode)

- **Setup:** Attach `Correlation_Pro` on `SAP` (`M15`) with `InpBenchmarkSym = "USTEC"`, `InpSyncMode = CORR_SYNC_ACTIVE_OVERLAP`.
- **Logic:** Excludes the 17.5-hour closed window and measures true bar-to-bar co-movement strictly during overlapping trading hours. When `r >= +0.70` (`clrDodgerBlue`), index momentum reliably drives the single stock; when `r` drops into the gray zone (`-0.30 < r < +0.30`), stock-specific catalysts dominate.

### 6.2. Playbook 2: Crypto Portfolio Risk Guard (`BTCUSD` Benchmark)

- **Setup:** On `ETHUSD` or `SOLUSD` (`M15`/`H1`), set `InpBenchmarkSym = "BTCUSD"`, `InpSyncMode = CORR_SYNC_TIME_HOLD`.
- **Logic:** When multiple altcoins show `r >= +0.80` against `BTCUSD`, simultaneous entries carry concentrated BTC-factor risk. Reduce per-trade allocation accordingly.

### 6.3. Playbook 3: Volatility Regime Verification (`VIX` Benchmark)

- **Setup:** On `US500`, set `InpBenchmarkSym = "VIX"`, `InpInvertBench = false`.
- **Logic:** Normally `US500` and `VIX` maintain strong negative correlation (`r <= -0.70`, `clrCrimson`). Sudden decoupling toward `0.0` warns of abnormal hedging or volatility-crush mechanics ahead of major macro events.

### 6.4. Playbook 4: Daily (`D1`) Macro Diversification

- **Setup:** Set `InpTimeframe = PERIOD_D1` on an intraday chart (`XAUUSD` vs `US500`).
- **Logic:** Verifies whether gold is currently acting as a risk-on correlated asset (`+`), an uncorrelated diversifier (gray), or a safe-haven inverse hedge (`-`).

> **Risk & Testing Disclaimer:** This indicator implements statistical Pearson correlation across asynchronous time series strictly for analytical and research purposes. It does not guarantee profitability or risk-free trading. All strategies, portfolio allocations, and automated systems built upon this indicator require thorough out-of-sample validation and forward testing; historical backtest results do not guarantee future performance.

---

## 7. Indicator Buffer Map & Developer API

**Correlation Pro** outputs 2 native buffers bound to 1 plot, formatted to 3 decimal places (`INDICATOR_DIGITS = 3`).

### Output Buffer Indexing

| Buffer Index | Identifier | Buffer Type | Values & Meaning |
| :---: | :--- | :---: | :--- |
| **0** | `BufferCorr` | `INDICATOR_DATA` | Rolling Cross-Asset Pearson correlation `[-1.000 .. +1.000]` (`EMPTY_VALUE` on warmup/zero variance; holds last active reading during closed gaps) |
| **1** | `BufferCorrColor` | `INDICATOR_COLOR_INDEX` | `0.0` = Uncorrelated, `1.0` = Pos Mod, `2.0` = Pos Strong, `3.0` = Neg Mod, `4.0` = Neg Strong |

*All buffers strictly preserve non-series chronological ordering internally (`ArraySetAsSeries = false`), with the live bar at `rates_total - 1`.*

### Expert Advisor / Quantitative Integration (`iCustom`)

```mql5
//--- Create handle for Native or MTF Cross-Asset Correlation Pro (Overlap Mode vs US500)
int handle = iCustom(_Symbol, _Period, "Correlation_Pro",
                     PERIOD_CURRENT,             // InpTimeframe
                     3000,                       // InpMaxBars
                     "US500",                    // InpBenchmarkSym
                     20,                         // InpCorrPeriod
                     CORR_SYNC_ACTIVE_OVERLAP,   // InpSyncMode
                     CA_CORR_LOG_RETURNS,        // InpDataMode
                     false                       // InpInvertBench
                     // ... visual & level parameters fall back to defaults
                    );

if(handle == INVALID_HANDLE)
  {
   Print("Critical Error: Failed to create Correlation_Pro handle.");
   return;
  }

//--- Read latest finalized (closed bar) Cross-Asset Correlation value
double corr_val[];
ArraySetAsSeries(corr_val, true);

if(CopyBuffer(handle, 0, 1, 2, corr_val) == 2)
  {
   double r_curr = corr_val[0]; // Closed bar (Bar 1)

   if(r_curr != EMPTY_VALUE)
     {
      // Example Strategy Filter: Confirm strong alignment with US500 benchmark (>= 0.70)
      if(r_curr >= 0.70)
        {
         // Symbol is moving in tight synchronization with US500
        }
     }
  }
```
