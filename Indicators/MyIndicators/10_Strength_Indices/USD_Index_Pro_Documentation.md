# Equal-Weighted USD Index Pro (v1.10)

## Institutional 7-Pair Geometric G8 USD Reference Benchmark & Multi-Timeframe Engine

**Enterprise Ultra Edition — Timestamp-Aligned Multi-Symbol DSP Architecture for MetaTrader 5*

---

## 1. Executive Summary & Clean-Slate Architecture

**Equal-Weighted USD Index Pro (v1.10)** is the foundational Forex benchmark engine of the Professional MQL5 Suite. Unlike the traditional US Dollar Index (`DXY`)—which suffers from a **57.6% EUR overweighting** and completely omits `AUD` and `NZD`—this indicator synthesizes an unbiased, equal-weighted geometric benchmark across all **7 major USD pairs (`EURUSD`, `GBPUSD`, `AUDUSD`, `NZDUSD`, `USDJPY`, `USDCHF`, `USDCAD`)**.

Designed strictly as a **Pure Reference Benchmark & Single Source of Truth (SSOT)** for downstream **Alpha, Beta, and Rolling Correlation** models, it deliberately operates on simultaneous raw `Close` prices without smoothing lag.

Engineered around a **Thread-Safe Non-Jagged Cache Architecture (`USD_Index_Calculator.mqh` v1.10)**, it solves the three primary defects of naive multi-symbol MT5 indicators: asynchronous bar formation, missing illiquid candles, and $O(N)$ per-tick recalculation:

```text
┌────────────────────────────────────────────────────────────────────────┐
│               EQUAL-WEIGHTED USD INDEX ARCHITECTURAL OVERVIEW          │
├────────────────────────────────────────────────────────────────────────┤
│ 1. Non-Jagged Multi-Symbol    • 7 independent SSymHistoryCache structs │
│    Cache (§10.2 Safe)         • Zero static method arrays; 100% safe   │
│                                 across 180+ concurrent chart instances │
├────────────────────────────────────────────────────────────────────────┤
│ 2. Two-Pointer Timestamp      • Aligns all 7 pairs to exact ref_time[] │
│    Alignment (No iBarShift)   • Immune to missing M1/M5 broker candles │
├────────────────────────────────────────────────────────────────────────┤
│ 3. 3-Tier O(1) Execution      • Cold Start: Atomic CopyRates() sync    │
│                               • New Bar: Finalize closed bar (4 bars)  │
│                               • Live Tick: Anchor update from 2 bars   │
├────────────────────────────────────────────────────────────────────────┤
│ 4. Dual Output Scales         • USDX_MODE_INDEX_100 (Geometric Base100)│
│    (3-Digit Precision)        • USDX_MODE_CUM_PCT (0.000% Cum. Return) │
├────────────────────────────────────────────────────────────────────────┤
│ 5. Asynchronous Basket Daemon • OnInit() existence check + CDataSync   │
│                               • OnTimer() background server download   │
└────────────────────────────────────────────────────────────────────────┘
```

---

## 2. Mathematical Foundations: Equal-Weighted Log-Return Basket

```text
   7 MAJOR FX PAIRS (Simultaneous Raw Close Prices, Timestamp-Aligned)
     ├── USD-Quote (-1): EURUSD, GBPUSD, AUDUSD, NZDUSD
     └── USD-Base  (+1): USDJPY, USDCHF, USDCAD
                                 │
                                 ▼
              Bar Log-Return: R[s, t] = ln(Close[s, t] / Close[s, t-1])
              Basket Return:  R_USD[t] = (1 / 7) * Sum(sign[s] * R[s, t])
                                 │
              ┌──────────────────┴──────────────────┐
              ▼                                     ▼
     USDX_MODE_INDEX_100                   USDX_MODE_CUM_PCT
   I[t] = I[t-1] * exp(R_USD[t])         C[t] = C[t-1] + 100 * R_USD[t]
        (Starts at 100.000)                    (Starts at 0.000%)
```

### 2.1. Pair Orientation Normalization & Basket Log-Return

Because Forex quotes express currency ratios (`BASE / QUOTE`), an appreciation of the US Dollar drives `USD/XXX` pairs upward and `XXX/USD` pairs downward. Each basket constituent $s \in \{0..6\}$ is assigned an exact orientation sign $\text{sign}_s$:

$$\text{sign}_s = \begin{cases} -1, & s \in \{\text{EURUSD},\, \text{GBPUSD},\, \text{AUDUSD},\, \text{NZDUSD}\} \\ +1, & s \in \{\text{USDJPY},\, \text{USDCHF},\, \text{USDCAD}\} \end{cases}$$

For every aligned bar $t > \text{first\_valid}$, the logarithmic return of pair $s$ and the equal-weighted USD basket return $R_{\text{USD}, t}$ are computed as:

$$R_{s, t} = \ln\left(\frac{P_{s, t}}{P_{s, t-1}}\right), \qquad R_{\text{USD}, t} = \frac{1}{7} \sum_{s=0}^{6} \text{sign}_s \cdot R_{s, t}$$

*Why Raw `Close` Prices Are Enforced:* Within an open bar, `High` and `Low` extremes across the 7 pairs occur at different intra-bar timestamps. Using `Close` guarantees simultaneous, arbitrage-consistent snapshots across all 7 instruments and exact mathematical compatibility with downstream `Close`-to-`Close` Alpha, Beta, and Correlation engines.

### 2.2. Output Scaling Modes

1. **Base-100 Geometric Index (`USDX_MODE_INDEX_100`):**
   $$I_{\text{first\_valid}} = 100.0, \qquad I_t = I_{t-1} \cdot \exp\left(R_{\text{USD}, t}\right) = 100.0 \cdot \exp\left(\sum_{j=\text{first\_valid}+1}^{t} R_{\text{USD}, j}\right)$$
   Produces a true multiplicative price-like index immune to compounding drift, directly suitable for trendlines, volatility channels, and support/resistance analysis.

2. **Cumulative Percentage Return (`USDX_MODE_CUM_PCT`):**
   $$C_{\text{first\_valid}} = 0.0, \qquad C_t = C_{t-1} + 100.0 \cdot R_{\text{USD}, t}$$
   Displays exact cumulative logarithmic percentage appreciation/depreciation of the US Dollar relative to the `0.000%` start-of-window baseline with 3-digit resolution (`INDICATOR_DIGITS = 3`).

### 2.3. Common Horizon & Missing-Bar Alignment

Before computing returns, `RunFullSync()` determines the latest start timestamp across all 7 symbols (`oldest_common`). Bars prior to `oldest_common` emit `EMPTY_VALUE`. During the $O(N)$ Two-Pointer Sweep, if a specific symbol has a missing illiquid bar at timestamp $t$, its pointer holds the most recent valid close ($R_{s,t} = 0$) and automatically re-locks at the next timestamp without shifting any other pair.

---

## 3. Benchmark Weighting & Mode Comparison Matrices

### 3.1. Equal-Weighted G8 USD Index vs. Traditional ICE DXY

| Currency Pair / Component | ICE US Dollar Index (`DXY`) | Equal-Weighted USD Index Pro | Analytical Impact |
| :--- | :---: | :---: | :--- |
| **EUR (`EURUSD`)** | `57.6%` | `14.286%` (1/7) | Eliminates extreme EUR bias in USD measurement |
| **JPY (`USDJPY`)** | `13.6%` | `14.286%` (1/7) | Balanced Asian session & yield-spread representation |
| **GBP (`GBPUSD`)** | `11.9%` | `14.286%` (1/7) | Equal European major weighting |
| **CAD (`USDCAD`)** | `9.1%` | `14.286%` (1/7) | Equal North American / energy-linked FX weighting |
| **CHF (`USDCHF`)** | `3.6%` | `14.286%` (1/7) | Captures Swiss safe-haven flows properly |
| **AUD (`AUDUSD`)** | `0.0%` (Omitted) | `14.286%` (1/7) | Incorporates Asia-Pacific commodity FX beta |
| **NZD (`NZDUSD`)** | `0.0%` (Omitted) | `14.286%` (1/7) | Completes full G8 institutional FX coverage |
| **SEK (`USDSEK`)** | `4.2%` | `0.0%` | Avoids exotic spread/liquidity distortion on M1/M5 |

### 3.2. Calculation & Color Modes

| Setting | Mode | Behavior & Use Case |
| :--- | :--- | :--- |
| `InpCalcMode` | `USDX_MODE_INDEX_100` | Multiplicative Base-100 geometric index (`100.000` baseline). Best for chart structure & MTF trend regimes. |
| `InpCalcMode` | `USDX_MODE_CUM_PCT` | Additive cumulative log-return percentage (`0.000%` baseline). Best for measuring exact percentage USD strength shifts. |
| `InpColorMode` | `USDX_COLOR_SLOPE` | Bar-to-bar color switching (`clrDodgerBlue` rising, `clrCrimson` falling, `clrDarkGray` flat). |
| `InpColorMode` | `USDX_COLOR_SINGLE` | Uniform single-color curve (`InpColorSingle`). |

---

## 4. Enterprise MTF Fast-Path Protocol

When projecting a higher-timeframe USD Index onto a lower-timeframe execution chart (`InpTimeframe > Period()`):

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

1. **Multi-Symbol Readiness Guard:** `EnsureBasketDataReady()` verifies all 7 pairs via `CDataSync::EnsureHTFDataReady(...)`. During initial terminal warm-up, `OnTimer()` polls asynchronously once per second and triggers `ChartRedraw(0)` as soon as all 7 histories are available.
2. **Atomic HTF Sync & Sweep:** On startup or HTF bar closure, `CopyTime()` acquires the HTF reference axis, `CUSDIndexCalculator` computes the aligned 7-pair basket on the HTF domain, and an $O(N)$ **Two-Pointer Chronological Sweep** maps values onto LTF bars with zero `iBarShift()` calls.
3. **O(1) Live-Tick Anchor Mocking:** Intra-bar ticks query only the last 2 HTF bars per symbol, update `live_idx = g_htf_count - 1` from `m_anchor_prev_index`, and assign only the forming LTF block located via $O(\log N)$ `ArrayBsearch()`.

---

## 5. Parameters Reference

### === Timeframe & History Settings ===

- **`InpTimeframe`** (*default: `PERIOD_CURRENT`*): Calculation timeframe. Use `PERIOD_CURRENT` for native execution or select a higher timeframe (`PERIOD_M15` through `PERIOD_MN1`) for synchronized MTF staircase projection.
- **`InpMaxBars`** (*default: `3000`*): Maximum lookback horizon (minimum enforced: `200`). Controls memory footprint and guarantees fast startup across all 7 symbols.

### === USD Index Core Settings ===

- **`InpCalcMode`** (*default: `USDX_MODE_INDEX_100`*): Selects `USDX_MODE_INDEX_100` (Base-100 geometric curve) or `USDX_MODE_CUM_PCT` (0.000% cumulative percentage return).
- **`InpColorMode`** (*default: `USDX_COLOR_SLOPE`*): Selects `USDX_COLOR_SLOPE` (bar-to-bar direction) or `USDX_COLOR_SINGLE` (uniform line color).

### === Forex Basket Symbols (7-Pair Equal-Weighted USD) ===

- **`InpSymbolPrefix`** (*default: `""`*): Optional broker prefix prepended to all 7 basket symbols (e.g., `"FX:"`).
- **`InpSymbolSuffix`** (*default: `""`*): Optional broker suffix appended to all 7 basket symbols (e.g., `".m"`, `".raw"`, `"i"`).
- **`InpSymEURUSD`** (*default: `"EURUSD"`*): Base symbol name for EUR/USD.
- **`InpSymGBPUSD`** (*default: `"GBPUSD"`*): Base symbol name for GBP/USD.
- **`InpSymAUDUSD`** (*default: `"AUDUSD"`*): Base symbol name for AUD/USD.
- **`InpSymNZDUSD`** (*default: `"NZDUSD"`*): Base symbol name for NZD/USD.
- **`InpSymUSDJPY`** (*default: `"USDJPY"`*): Base symbol name for USD/JPY.
- **`InpSymUSDCHF`** (*default: `"USDCHF"`*): Base symbol name for USD/CHF.
- **`InpSymUSDCAD`** (*default: `"USDCAD"`*): Base symbol name for USD/CAD.

### === Visual Settings - USD Index Curve ===

- **`InpLineStyle`** (*default: `STYLE_SOLID`*): Line stroke style.
- **`InpLineWidth`** (*default: `2`*): Line thickness.
- **`InpColorSingle`** (*default: `clrDodgerBlue`*): Color applied when `InpColorMode = USDX_COLOR_SINGLE`.
- **`InpColorNeutral`** (*default: `clrDarkGray`*): Color applied on flat/unchanged bars (`Color Index 0`).
- **`InpColorBull`** (*default: `clrDodgerBlue`*): Color applied when USD is strengthening (`Color Index 1`).
- **`InpColorBear`** (*default: `clrCrimson`*): Color applied when USD is weakening (`Color Index 2`).

---

## 6. Quantitative Trading Playbooks

```text
┌────────────────────────────────────────────────────────────────────────┐
│                   EQUAL-WEIGHTED USD INDEX PLAYBOOKS                   │
├────────────────────────────────────────────────────────────────────────┤
│ 1. Pure USD Macro Bias:     Trade USD pairs only when EW USD Index     │
│                             confirms clean directional slope/structure.│
│ 2. Non-EUR Divergence:      Spot DXY distortion when EUR moves sharply │
│                             while EW USD Index stays flat -> fade EUR. │
│ 3. Relative Alpha Hunting:  Compare pair return against EW USD Index   │
│                             to isolate strongest/weakest non-USD leg.  │
│ 4. MTF USD Regime Filter:   Project H4 EW USD Index onto M15 chart to  │
│                             filter counter-dollar intraday scalps.     │
└────────────────────────────────────────────────────────────────────────┘
```

### 6.1. Playbook 1: Unbiased USD Macro Confirmation

- **Setup:** Attach `USD_Index_Pro` (`USDX_MODE_INDEX_100`) on your execution chart.
- **Logic:** Before executing a USD-pair breakout (e.g., `AUDUSD` or `USDJPY`), verify that the Equal-Weighted USD Index simultaneously breaks structure in the supporting USD direction. This filters out single-pair idiosyncratic spikes that lack broad dollar backing.

### 6.2. Playbook 2: Exploiting `DXY` Distortion Divergences

- **Logic:** Because `DXY` is 57.6% EUR, ECB news can push `DXY` sharply even when `AUD`, `NZD`, `CAD`, `JPY`, and `CHF` are unchanged against USD. Comparing `DXY` against `EW USD Index` immediately reveals whether a move is a **broad USD flow** or an **isolated EUR event**—allowing targeted execution on EUR crosses (`EURGBP`, `EURJPY`, `EURAUD`) instead of noisy USD pairs.

### 6.3. Playbook 3: Foundation for FX Alpha & Beta Ranking

- **Setup:** Use `USD_Index_Pro` (`USDX_MODE_CUM_PCT` or `USDX_MODE_INDEX_100`) as the common benchmark for cross-sectional pair evaluation.
- **Logic:** Compute single-bar benchmark return $R_{\text{USD}, t}$ directly from adjacent buffer values (`ln(I[t] / I[t-1])` in Base-100 mode or `(C[t] - C[t-1]) * 0.01` in Cumulative % mode) to derive true unbiased Beta and Alpha across all 7 majors.

### 6.4. Playbook 4: Multi-Timeframe Dollar Trend Alignment

- **Setup:** Run `USD_Index_Pro` with `InpTimeframe = PERIOD_H4` on an M15 chart.
- **Rule:** Restrict M15 setups to trades aligned with the H4 USD slope (`BufferIndexColor_H4 == 1.0` favors shorting `EURUSD`/`GBPUSD`/`AUDUSD` and longing `USDJPY`/`USDCHF`/`USDCAD`; `2.0` favors the inverse).

> **Risk & Testing Disclaimer:** This indicator implements mathematical multi-currency index synthesis strictly for analytical and research purposes. It does not guarantee profitability or risk-free trading. All strategies and automated systems built upon this indicator require thorough out-of-sample validation and forward testing; historical backtest results do not guarantee future performance.

---

## 7. Indicator Buffer Map & Developer API

**Equal-Weighted USD Index Pro** outputs 2 native buffers bound to 1 plot, formatted to 3 decimal places (`INDICATOR_DIGITS = 3`).

### Output Buffer Indexing

| Buffer Index | Identifier | Buffer Type | Values & Meaning |
| :---: | :--- | :---: | :--- |
| **0** | `BufferIndex` | `INDICATOR_DATA` | Base-100 geometric index (`100.000` start) or Cumulative % (`0.000` start); `EMPTY_VALUE` prior to common basket horizon |
| **1** | `BufferIndexColor` | `INDICATOR_COLOR_INDEX` | `0.0` = Neutral / Single, `1.0` = USD Strengthening, `2.0` = USD Weakening |

*All buffers strictly preserve non-series chronological ordering internally (`ArraySetAsSeries = false`), with the live bar at `rates_total - 1`.*

### Expert Advisor / Quantitative Scanner Integration (`iCustom`)

Example MQL5 snippet demonstrating how an EA reads finalized USD Index values and reconstructs the exact bar-over-bar USD benchmark log-return for downstream Alpha/Beta calculations:

```mql5
//--- Create handle for Native or MTF Equal-Weighted USD Index Pro
int handle = iCustom(_Symbol, _Period, "USD_Index_Pro",
                     PERIOD_CURRENT,             // InpTimeframe
                     3000,                       // InpMaxBars
                     USDX_MODE_INDEX_100,        // InpCalcMode
                     USDX_COLOR_SLOPE,           // InpColorMode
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
   Print("Critical Error: Failed to create USD_Index_Pro handle.");
   return;
  }

//--- Read latest finalized (closed bar) USD Index and Color State
double idx_val[], idx_col[];
ArraySetAsSeries(idx_val, true);
ArraySetAsSeries(idx_col, true);

if(CopyBuffer(handle, 0, 1, 2, idx_val) == 2 &&
   CopyBuffer(handle, 1, 1, 2, idx_col) == 2)
  {
   double usd_curr = idx_val[0]; // Closed bar (Bar 1)
   double usd_prev = idx_val[1]; // Previous closed bar (Bar 2)
   double usd_dir  = idx_col[0]; // 1.0 = Strengthening, 2.0 = Weakening

   if(usd_curr != EMPTY_VALUE && usd_prev != EMPTY_VALUE && usd_prev > 1.0e-12)
     {
      // Exact single-bar equal-weighted USD log-return (for Alpha / Beta / Correlation)
      double usd_bar_log_return = MathLog(usd_curr / usd_prev);

      if(usd_dir == 1.0 && usd_bar_log_return > 0.0)
        {
         // Broad USD strength confirmed across the 7-pair G8 basket
        }
     }
  }
```
