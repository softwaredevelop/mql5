# FX Correlation Dashboard Pro (v1.00)

## Institutional Multi-Asset FX Rolling Pearson Correlation Scanner Against Custom/Synthetic Benchmarks or EW7 USD Index

**Enterprise Apex Edition — 2-Column Single-Pass Scanner, 4-Corner UI Geometry, DirectX Anti-Bleed Shields & 1-Row Widget Mode*

---

## 1. Executive Summary & Architecture Overview

**FX Correlation Dashboard Pro (v1.00)** is a real-time multi-symbol quantitative scanner for MetaTrader 5 that monitors rolling **Pearson Correlation ($r \in [-1.0, +1.0]$)** across your Forex watchlist inside a compact 2-column chart-anchored table (**Symbol** and **FX Corr**).

Built along the exact same enterprise UI and single-pass synchronization architecture as **FX Beta/Alpha Dashboard Pro**, it computes the benchmark observation series **once per render cycle** (`PrepareBenchmark()`), aligns each target currency pair onto the shared chronological time grid via a Two-Pointer carry-forward sweep, and evaluates exact two-pass centered Pearson correlation (`ComputeSymbolCorrelation()`). It supports both **Custom/Synthetic benchmark symbols** (`USD_EW5`, `USD_EW7`, `USD_BBDXY`, `DXY`, `USDOLLAR`) and the built-in 7-pair **Equal-Weighted G8 USD Index** (`CUSDIndexCalculator`).

```text
┌───────────────────────────────────────────────────────────────────────────────┐
│              FX CORRELATION DASHBOARD PRO (v1.00) ARCHITECTURE                │
├───────────────────────────────────────────────────────────────────────────────┤
│ 1. Dual Benchmark Source    • FX_BENCH_CUSTOM_SYMBOL (e.g. USD_EW5, BBDXY)    │
│    (Single-Pass Shared Grid)• FX_BENCH_EW7_INTERNAL (7-Pair G8 USD Basket)    │
├───────────────────────────────────────────────────────────────────────────────┤
│ 2. 2-Column Parallel Scanner• Two-Pointer Timestamp Alignment per Symbol      │
│                             • Exact 2-Pass Centered Pearson r in [-1.0, +1.0] │
├───────────────────────────────────────────────────────────────────────────────┤
│ 3. 4-Corner UI & Widget     • 4-Corner Anchoring + Optional Group TitleHeader │
│                             • Auto 1-Row Active Chart Widget (Max=1, CSV="")  │
├───────────────────────────────────────────────────────────────────────────────┤
│ 4. DirectX Anti-Bleed Grid  • Z-Order 99 Solid Shield + Z-Order 100 Flat Btn  │
│                             • Dual-Layer 1-Click Chart Switching (_SymBtn_)   │
├───────────────────────────────────────────────────────────────────────────────┤
│ 5. Isolated FCD_ Namespace  • Coexists cleanly alongside FX Beta/Alpha Dash   │
│                             • D1 Custom Symbol Depth Guard (g_min_req_bars)   │
└───────────────────────────────────────────────────────────────────────────────┘
```

---

## 2. Mathematical Foundations: Shared Benchmark & Rolling Pearson $r$

```text
   SHARED BENCHMARK SERIES (Custom Symbol or EW7 USD)
   g_bench_time[0..M-1], g_bench_obs = ln(B[t]/B[t-1]) or B[t]
                                 │
        ┌────────────────────────┴────────────────────────┐
        ▼ (For Each Target Symbol Row r = 0..R-1)         ▼
   CopyRates(sym, TF) ──> Two-Pointer Carry-Forward onto g_bench_time[]
                                 │
                                 ▼
   Target Series: g_sym_obs = sign * (ln(C[t]/C[t-1]) or C[t])
                                 │
                                 ▼
     Exact 2-Pass Centered Pearson r = clamp(Sxy / sqrt(Sxx * Syy), -1.0, +1.0)
```

### 2.1. Evaluation Bar Selection (`DASH_BAR_LIVE` vs. `DASH_BAR_CLOSED`)

- **`DASH_BAR_LIVE` (`eval_idx = g_bench_count - 1`):** Evaluates the currently forming live bar in real time for continuous intraday tracking.
- **`DASH_BAR_CLOSED` (`eval_idx = g_bench_count - 2`):** Evaluates strictly the latest finalized closed bar (`[C]` header tag) for non-repainting regime checks.

### 2.2. Data Transformation & Pair Orientation Sign

- **Series Mode (`InpDataMode`):**
  - `FX_CORR_LOG_RETURNS` (default): Stationary bar-to-bar logarithmic returns $X_t = \ln(B_t / B_{t-1})$ and $Y_t = \text{sign} \cdot \ln(P_t / P_{t-1})$.
  - `FX_CORR_RAW_PRICE`: Raw closing prices $X_t = B_t$ and $Y_t = \text{sign} \cdot P_t$, centered around their respective rolling window means.
- **Orientation Sign (`ResolveCorrSign`):**
  - `FX_ORIENT_ALIGNED`: Multiplies target observations by `-1.0` when Quote Currency is `USD` (`EURUSD`, `GBPUSD`, `AUDUSD`, `NZDUSD`, `XAUUSD`) and `+1.0` when Base Currency is `USD` or non-USD cross (`USDJPY`, `USDCHF`, `USDCAD`, `EURJPY`). Positive correlation uniformly indicates normal synchronization with a USD-strength benchmark.
  - `FX_ORIENT_RAW`: `+1.0` unconditionally (raw chart correlation; also recommended when evaluating non-USD benchmarks).

### 2.3. Two-Pass Centered Pearson Correlation & Numerical Guards

Over lookback $N = \text{InpCorrPeriod} \ge 3$ observations $[t - N + 1, t]$:

$$S_{xx} = \sum_{j=0}^{N-1} (X_{t-j} - \bar{X})^2, \qquad S_{yy} = \sum_{j=0}^{N-1} (Y_{t-j} - \bar{Y})^2, \qquad S_{xy} = \sum_{j=0}^{N-1} (X_{t-j} - \bar{X})(Y_{t-j} - \bar{Y})$$

$$r = \text{clamp}\left(\frac{S_{xy}}{\sqrt{S_{xx} \cdot S_{yy}}},\; -1.0,\; +1.0\right)$$

Whenever $S_{xx} \le 1.0 \times 10^{-16}$, $S_{yy} \le 1.0 \times 10^{-16}$, or $\sqrt{S_{xx} S_{yy}} \le 1.0 \times 10^{-16}$ (flat window or missing data), the cell safely displays `"Sync..."` instead of dividing by zero.

---

## 3. Regime Classification & Mode Matrices

### 3.1. 5-Zone Correlation Strength Classification

Let $L_{\text{strong}} = \text{InpStrongLevel}$ (default `0.70`) and $L_{\text{weak}} = \text{InpWeakLevel}$ (default `0.30`):

| Zone | Condition | Background Color | Text Color | Quantitative Meaning |
| :--- | :--- | :---: | :---: | :--- |
| **Uncorrelated** | `-L_weak < r < +L_weak` | `InpColorNeutralBG` (`clrWhite`) | `InpColorNeutralTx` (`clrDarkGray`) | Idiosyncratic / Decoupled from benchmark |
| **Positive Moderate** | `+L_weak <= r < +L_strong` | `InpColorPosNorm` (`clrMediumSeaGreen`) | `clrWhite` | Moderate positive benchmark synchronization |
| **Positive Strong** | `r >= +L_strong` | `InpColorPosStrong` (`clrDodgerBlue`) | `clrWhite` | Tight positive lock-step tracking |
| **Negative Moderate** | `-L_strong < r <= -L_weak` | `InpColorNegNorm` (`clrCoral`) | `clrWhite` | Moderate inverse correlation |
| **Negative Strong** | `r <= -L_strong` | `InpColorNegStrong` (`clrCrimson`) | `clrWhite` | Strong inverse decoupling / haven flip |

### 3.2. Asset Population & Layout Modes

| Mode | Condition | Behavior |
| :--- | :--- | :--- |
| **Custom CSV Watchlist** | `InpSymbols != ""` | Splits comma-separated list, applies `InpSymbolPrefix` / `InpSymbolSuffix`, caps at `InpMaxSymbols`. |
| **1-Row Active Chart Widget** | `InpSymbols == ""` and `InpMaxSymbols == 1` | Locks dynamically onto `_Symbol` and updates automatically upon chart symbol switching. |
| **Market Watch Auto-Scan** | `InpSymbols == ""` and `InpMaxSymbols > 1` | Reads up to `InpMaxSymbols` visible Market Watch symbols and re-syncs if `SymbolsTotal(true)` changes. |

---

## 4. Synchronization, Throttling & 4-Corner UI Architecture

### 4.1. Short-History Custom Symbol Compatibility (`D1` Guard)

Custom symbols constructed from `100,000–200,000` M1 bars typically hold `~70–140` `D1` bars. To ensure immediate calculation on `D1` charts without stalling on `"Sync..."`, `OnInit()` separates:

- **`g_min_req_bars = InpCorrPeriod + 5`:** Exact minimum bar threshold checked by `CDataSync::EnsureHTFDataReady()` and `iBars()`.
- **`g_lookback_bars = MathMax(g_min_req_bars + 40, 250)`:** Upper cap (`g_bench_count = MathMin(avail, g_lookback_bars)`).

### 4.2. Render Throttling, DirectX Anti-Bleed Shields & Coexistence

1. **Zero-Freeze Throttling:** `OnCalculate()` throttles dashboard recalculation and `ChartRedraw(0)` to at most once every `250 ms` via `GetTickCount64()`, backed by `OnTimer()` (`InpRefreshSeconds`, default `2` s) for off-hours and cold-startup synchronization.
2. **4-Corner Coordinate Geometry:** Supports `FXD_TOP_LEFT`, `FXD_BOTTOM_LEFT`, `FXD_TOP_RIGHT`, and `FXD_BOTTOM_RIGHT`. Right-anchored layouts compute `x_sym = InpTableX + total_w` and `x_corr = InpTableX + col_w_corr` (`total_w = col_w_sym + gap + col_w_corr`), keeping both columns pixel-aligned with the optional `TitleHeader`.
3. **DirectX Shielding & Dual-Layer Clicks:** Every cell pairs a solid `OBJ_RECTANGLE_LABEL` raster shield (`Z-Order = 99`) directly beneath a border-matched flat `OBJ_BUTTON` (`Z-Order = 100`). Clicking either layer on `_SymBtn_*` executes `ChartSetSymbolPeriod(0, target_symbol, _Period)`.
4. **Coexistence Namespace (`FCD_`):** Uses an isolated `FCD_` prefix distinct from `FX_Beta_Alpha_Dashboard_Pro` (`FAD_`), enabling side-by-side placement on the same chart even with identical `InpInstanceID = 1`.

---

## 5. Parameters Reference

### === Asset Selection & Timeframe Settings ===

- **`InpSymbols`** (*default: `"EURUSD,GBPUSD,AUDUSD,NZDUSD,USDJPY,USDCHF,USDCAD"`*): Comma-separated target symbol list. Leave empty with `InpMaxSymbols = 1` for Active Chart Widget mode, or empty with `InpMaxSymbols > 1` for Market Watch mode.
- **`InpMaxSymbols`** (*default: `15`*, *min: `1`*): Maximum number of asset rows displayed.
- **`InpTimeframe`** (*default: `PERIOD_CURRENT`*): Calculation timeframe (`PERIOD_CURRENT` or any timeframe).
- **`InpEvalBar`** (*default: `DASH_BAR_LIVE`*): `DASH_BAR_LIVE` (real-time forming bar) or `DASH_BAR_CLOSED` (last finalized bar).
- **`InpRefreshSeconds`** (*default: `2`*, *min: `1`*): Background `OnTimer()` refresh interval in seconds.
- **`InpInstanceID`** (*default: `1`*): Unique integer identifier allowing multiple correlation dashboards on the same chart without object collisions.

### === Benchmark Source Settings ===

- **`InpBenchSource`** (*default: `FX_BENCH_CUSTOM_SYMBOL`*): `FX_BENCH_CUSTOM_SYMBOL` (typed symbol) or `FX_BENCH_EW7_INTERNAL` (built-in 7-pair basket).
- **`InpBenchmarkSymbol`** (*default: `"USD_EW5"`*): Custom/Synthetic or broker benchmark symbol name (used when `InpBenchSource = FX_BENCH_CUSTOM_SYMBOL`; affixes are NOT applied to this field).

### === FX Correlation Settings ===

- **`InpCorrPeriod`** (*default: `20`*, *min: `3`*): Rolling Pearson correlation lookback window.
- **`InpDataMode`** (*default: `FX_CORR_LOG_RETURNS`*): `FX_CORR_LOG_RETURNS` or `FX_CORR_RAW_PRICE` (adds `" P"` tag to the `FX Corr` column header).
- **`InpOrientMode`** (*default: `FX_ORIENT_ALIGNED`*): `FX_ORIENT_ALIGNED` or `FX_ORIENT_RAW`.
- **`InpStrongLevel`** (*default: `0.70`*): Strong correlation threshold (`0.10 <= Strong <= 1.00`).
- **`InpWeakLevel`** (*default: `0.30`*): Uncorrelated dead-zone threshold (`0.00 <= Weak <= Strong`).

### === Built-In EW7 & Target Symbol Affix Settings ===

- **`InpSymbolPrefix`** / **`InpSymbolSuffix`** (*default: `""`*): Broker affixes applied to `InpSymbols` CSV entries and built-in `EW7` basket legs.
- **`InpSymEURUSD` .. `InpSymUSDCAD`**: Base names for the 7 major USD basket pairs when `InpBenchSource = FX_BENCH_EW7_INTERNAL`.

### === Placement, Group Header & Sizing (Pixels) ===

- **`InpAnchorCorner`** (*default: `FXD_TOP_LEFT`*): Dashboard anchor corner (`FXD_TOP_LEFT`, `FXD_BOTTOM_LEFT`, `FXD_TOP_RIGHT`, `FXD_BOTTOM_RIGHT`).
- **`InpTableX`** / **`InpTableY`** (*default: `20` / `50`*): Horizontal and vertical offsets from the selected anchor corner.
- **`InpColSymWidth`** / **`InpColCorrWidth`** (*default: `110` / `100`*, *min: `40`*): Column widths in pixels.
- **`InpRowHeight`** / **`InpGap`** / **`InpFontSize`** (*default: `22` / `2` / `9`*): Row height (min `14`), cell gap, and UI font size (`Trebuchet MS`).
- **`InpShowTitleHeader`** / **`InpTitleText`** (*default: `false` / `"FX Correlation"`*): Toggles and labels the full-width header bar above column headers.

### === Visual Theme Colors ===

- **`InpTitleBG`**, **`InpTitleTextCol`**, **`InpHeaderBG`**, **`InpHeaderText`**, **`InpActiveSymBG`**, **`InpActiveSymText`**, **`InpSymBG`**, **`InpSymText`**, **`InpColorNeutralBG`**, **`InpColorNeutralTx`**, **`InpColorPosNorm`**, **`InpColorPosStrong`**, **`InpColorNegNorm`**, **`InpColorNegStrong`**.

---

## 6. Quantitative Trading Workflows & Risk Disclaimer

### 6.1. Workflow 1: Portfolio Concentration Check Against `USD_EW5`

- **Setup:** `InpBenchSource = FX_BENCH_CUSTOM_SYMBOL`, `InpBenchmarkSymbol = "USD_EW5"`, `InpSymbols = "EURUSD,GBPUSD,AUDUSD,USDJPY,USDCHF"`.
- **Action:** When 4–5 rows simultaneously light up **Blue (`r >= 0.70`)**, all those pairs are moving in lock-step with the USD basket—reduce simultaneous trade count or size down to avoid hidden single-factor USD over-leverage.

### 6.2. Workflow 2: Combined Beta / Alpha / Correlation Command Center

- Place **`FX_Beta_Alpha_Dashboard_Pro`** at `FXD_TOP_LEFT` (`InpTableX = 20`) and **`FX_Correlation_Dashboard_Pro`** right beside it (`InpTableX = 338`, `InpTimeframe = PERIOD_H1`) against `USD_EW5`.
- Because they use distinct namespaces (`FAD_` vs. `FCD_`), both grids run smoothly together, letting you verify high-correlation (`r >= 0.70`) before trusting Beta/Alpha readings.

### 6.3. Workflow 3: Catalyst Decoupling & Haven-Flow Screening

- Watch for individual rows turning **Gray (`-0.30 < r < +0.30`)** ahead of central-bank meetings (idiosyncratic noise) or **Red (`r <= -0.70`)** on `USDJPY`/`USDCHF` (acute risk-off safe-haven reversal). Click the symbol cell directly to open its chart.

### 6.4. Workflow 4: Compact 1-Row Active Chart Widget

- Set `InpSymbols = ""`, `InpMaxSymbols = 1`, `InpAnchorCorner = FXD_BOTTOM_RIGHT`, `InpEvalBar = DASH_BAR_CLOSED` to display a single non-repainting correlation status row for whichever chart you inspect.

### 6.5. Role of Correlation in the 4-Metric Stack (`Correlation` vs. `Beta` vs. `Alpha` vs. `Lead–Lag`)

Correlation acts as the foundational **quality gate** for regression-based indicators (`Beta` and `Alpha`), because $\beta = r \cdot (\sigma_Y / \sigma_X)$ and $r^2$ measures the exact fraction of target variance explained by the benchmark. When $r$ falls toward zero, Beta and Alpha estimates become noisy. Furthermore, all three metrics evaluate **simultaneous (0-lag)** bar alignment, whereas **Lead–Lag** tests time-shifted cross-correlation ($X_{t-k}$ vs $Y_t$):

| Metric | What It Measures | Time Alignment | Role in FX Portfolio Analysis |
| :--- | :--- | :--- | :--- |
| **Correlation ($r$)** | Linear co-movement tightness (`-1` to `+1`) | Simultaneous ($t$ vs $t$) | **Quality & Diversification Gate:** Measures coupling strength ($r^2$) and concentration risk |
| **Beta ($\beta$)** | Sensitivity / volatility-scaled slope ($r \cdot \sigma_Y / \sigma_X$) | Simultaneous ($t$ vs $t$) | **Position Sizing:** Translates correlation + relative volatility into lot scaling |
| **Alpha ($\alpha$)** | Excess return beyond Beta ($\bar{Y} - \beta\bar{X}$) | Simultaneous ($t$ vs $t$) | **Leader Selection:** Isolates currency strength independent of USD basket beta |
| **Lead–Lag** | Time-shifted cross-correlation ($\text{Corr}(X_{t-k}, Y_t)$) | Time-shifted ($k >= 1$) | **Temporal Precedence:** Tests whether one market moves $k$ bars before another |

> **Risk & Testing Disclaimer:** This dashboard is an analytical visualization and symbol-scanning tool implementing rolling Pearson correlation mathematics. It does **not** guarantee profitability or risk-free trading. Correlation regimes can break down abruptly during macroeconomic shocks. Any trading decisions or automated rules built around correlation thresholds require rigorous historical backtesting, walk-forward / out-of-sample validation, and strict stop-loss and position-sizing risk controls.

---

## 7. Chart Object Map & Integration Guide

### Buffer & Object Architecture

Because **FX Correlation Dashboard Pro** is a pure chart-window GUI scanner (`indicator_buffers = 0`, `indicator_plots = 0`), it exposes zero `iCustom()` data buffers. All graphical elements live strictly within an isolated per-instance namespace:

- **Namespace Prefix (`g_prefix`):** `FCD_<ChartID>_<CalcTimeframe>_<InpInstanceID>_`
- **Raster Shield Layer (`Z-Order = 99`):** `<g_prefix>S_<Suffix>` (`OBJ_RECTANGLE_LABEL`)
- **Flat Button Layer (`Z-Order = 100`):** `<g_prefix>B_<Suffix>` (`OBJ_BUTTON`)
- **Cell Suffixes:** `TitleHeader`, `H_Sym`, `H_Corr`, `_SymBtn_<Symbol>`, `Corr_<Symbol>`
- **Clean Cleanup:** `OnDeinit()` calls `EventKillTimer(); ObjectsDeleteAll(0, g_prefix); ChartRedraw(0);`, leaving all user drawings and concurrent dashboards (`FAD_...`) untouched.

### Automated EA Integration Note

To query numeric FX Correlation values programmatically inside an Expert Advisor via `iCustom()` + `CopyBuffer()`, invoke **`FX_Correlation_Pro` (v2.00)** directly using the identical `FX_BENCH_CUSTOM_SYMBOL` and `InpBenchmarkSymbol` inputs.
