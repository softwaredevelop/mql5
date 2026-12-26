# FX Beta/Alpha Dashboard Pro (v3.00)

## Institutional Multi-Asset FX Beta & FX Alpha Comparative Scanner Against Custom/Synthetic Benchmarks or EW7 USD Index

**Enterprise Apex Edition — Single-Pass Benchmark Engine, 4-Corner UI Geometry, DirectX Anti-Bleed Shields & 1-Row Widget Mode*

---

## 1. Executive Summary & Architecture Overview

**FX Beta/Alpha Dashboard Pro (v3.00)** is a real-time multi-symbol quantitative scanner for MetaTrader 5 that evaluates rolling **FX Beta** and **FX Alpha** side-by-side across your FX watchlist in a single chart-anchored table.

Rather than instantiating redundant per-row benchmark calculators, the dashboard computes the benchmark return series **once per render cycle** (`PrepareBenchmark()`), then aligns every target pair onto the shared chronological time grid via a Two-Pointer sweep and evaluates exact two-pass centered Beta and OLS Alpha (`ComputeSymbolBetaAlpha()`). It supports both **Custom/Synthetic benchmark symbols** (`USD_EW5`, `USD_EW7`, `USD_BBDXY`, `DXY`, `USDOLLAR`) and the built-in 7-pair **Equal-Weighted G8 USD Index** (`CUSDIndexCalculator`).

```text
┌───────────────────────────────────────────────────────────────────────────────┐
│              FX BETA/ALPHA DASHBOARD PRO (v3.00) ARCHITECTURE                 │
├───────────────────────────────────────────────────────────────────────────────┤
│ 1. Dual Benchmark Source    • FX_BENCH_CUSTOM_SYMBOL (e.g. USD_EW5, BBDXY)    │
│    (Single-Pass Shared Grid)• FX_BENCH_EW7_INTERNAL (7-Pair G8 USD Basket)    │
├───────────────────────────────────────────────────────────────────────────────┤
│ 2. Parallel Row Scanner     • Two-Pointer Timestamp Alignment per Symbol      │
│                             • Exact 2-Pass Centered Beta & Alpha (Cum/bps/t)  │
├───────────────────────────────────────────────────────────────────────────────┤
│ 3. 4-Corner UI & Widget     • 4-Corner Anchoring + Optional Group TitleHeader │
│                             • Auto 1-Row Active Chart Widget (Max=1, CSV="")  │
├───────────────────────────────────────────────────────────────────────────────┤
│ 4. DirectX Anti-Bleed Grid  • Z-Order 99 Solid Shield + Z-Order 100 Flat Btn  │
│                             • Dual-Layer 1-Click Chart Switching (_SymBtn_)   │
├───────────────────────────────────────────────────────────────────────────────┤
│ 5. Throttled Sync Engine    • >= 250 ms Live Tick Throttle + OnTimer Fallback │
│                             • D1 Custom Symbol Depth Guard (g_min_req_bars)   │
└───────────────────────────────────────────────────────────────────────────────┘
```

---

## 2. Mathematical Foundations: Shared Benchmark & Parallel Row Math

```text
   SHARED BENCHMARK SERIES (Custom Symbol or EW7 USD)
   g_bench_time[0..M-1], g_bench_ret[1..M-1] = ln(B[t] / B[t-1])
                                 │
        ┌────────────────────────┴────────────────────────┐
        ▼ (For Each Target Symbol Row r = 0..R-1)         ▼
   CopyRates(sym, TF) ──> Two-Pointer Carry-Forward onto g_bench_time[]
                                 │
                                 ▼
   Target Log-Return: g_sym_ret[i] = ln(Close[i] / Close[i-1])
                                 │
        ┌────────────────────────┴────────────────────────┐
        ▼                                                 ▼
   FX Beta (Over InpBetaPeriod)                     FX Alpha (Over InpAlphaPeriod)
   (Sxy / Sxx) * ResolveBetaSign(sym)               (mean_Y - β*mean_X) * ResolveAlphaSign(sym)
                                                    Scaled to Cum%, bps/bar, or t-Stat
```

### 2.1. Evaluation Bar Selection (`DASH_BAR_LIVE` vs. `DASH_BAR_CLOSED`)

- **`DASH_BAR_LIVE` (`eval_idx = g_bench_count - 1`):** Evaluates the currently forming live bar in real time for intraday monitoring.
- **`DASH_BAR_CLOSED` (`eval_idx = g_bench_count - 2`):** Evaluates strictly the latest finalized closed bar (`[C]` header tag) for non-repainting signal confirmation.

### 2.2. Pair Orientation & Perspective Signs

- **Beta Sign (`ResolveBetaSign`):**
  - `FX_ORIENT_ALIGNED`: Multiplies raw Beta by `-1.0` when Quote Currency is `USD` (`EURUSD`, `GBPUSD`, `AUDUSD`, `NZDUSD`, `XAUUSD`) and `+1.0` when Base Currency is `USD` or non-USD cross (`USDJPY`, `USDCHF`, `USDCAD`, `EURJPY`). Positive Beta uniformly represents normal directional coupling to a USD-strength benchmark.
  - `FX_ORIENT_RAW`: `+1.0` unconditionally (raw chart sensitivity).
- **Alpha Sign (`ResolveAlphaSign`):**
  - `ALPHA_DIR_CHART`: `+1.0` unconditionally (`+Alpha` = chart-upward outperformance).
  - `ALPHA_DIR_VS_USD`: `-1.0` for USD-Base pairs (`USDJPY`, `USDCHF`, `USDCAD`), `+1.0` for USD-Quote pairs (`EURUSD`, `GBPUSD`, etc.), so `+Alpha` uniformly highlights strength of the non-USD currency leg against USD.

### 2.3. Two-Pass Centered Regression & Output Scales

- **FX Beta (Lookback $N_B = \text{InpBetaPeriod} \ge 3$):**
  $$\beta = \frac{S_{xy}}{S_{xx}} \cdot \text{BetaSign} \quad (\text{skipped if } S_{xx} \le 1.0 \times 10^{-16})$$
- **FX Alpha (Lookback $N_A = \text{InpAlphaPeriod} \ge 4$):**
  Let $\alpha_{\text{bar}} = (\bar{Y} - \beta_{\text{raw}} \bar{X}) \cdot \text{AlphaSign}$:
  - **`ALPHA_SCALE_CUM_PCT`:** $100.0 \cdot N_A \cdot \alpha_{\text{bar}}$ (displayed to 3 decimal places).
  - **`ALPHA_SCALE_BPS_BAR`:** $10000.0 \cdot \alpha_{\text{bar}}$ (displayed to 3 decimal places).
  - **`ALPHA_SCALE_TSTAT_IR`:** $\dfrac{\alpha_{\text{bar}} \cdot \sqrt{N_A}}{\sqrt{\max(0,\; S_{yy} - \beta_{\text{raw}} S_{xy}) / (N_A - 2)}}$ (displayed to 2 decimal places; skipped if $\sigma_\varepsilon \le 1.0 \times 10^{-12}$).

---

## 3. Regime Classification & Mode Matrices

### 3.1. 5-Zone Cell Color Classification

Both Beta and Alpha cells use symmetrical 5-zone regime coloring controlled by their respective `High` and `Low` thresholds:

| Zone | Beta / Alpha Condition | Background Color | Text Color | Meaning |
| :--- | :--- | :---: | :---: | :--- |
| **Neutral / Noise** | `-Low < val < +Low` | `InpColorNeutralBG` (`clrWhite`) | `InpColorNeutralTx` (`clrDarkGray`) | Decoupled / benchmark-noise dead zone |
| **Positive Normal** | `+Low <= val < +High` | `InpColorPosNorm` (`clrMediumSeaGreen`) | `clrWhite` | Moderate positive sensitivity / outperformance |
| **Positive Strong** | `val >= +High` | `InpColorPosHigh` (`clrDodgerBlue`) | `clrWhite` | High-Beta leader / strong positive Alpha breakout |
| **Negative Normal** | `-High < val <= -Low` | `InpColorNegNorm` (`clrCoral`) | `clrWhite` | Moderate inverse Beta / negative Alpha |
| **Negative Strong** | `val <= -High` | `InpColorNegHigh` (`clrCrimson`) | `clrWhite` | Strong inverse Beta / negative Alpha breakdown |

*Cells awaiting historical synchronization display `"Sync..."` in light gray.*

### 3.2. Asset Population & Layout Modes

| Mode | Condition | Behavior |
| :--- | :--- | :--- |
| **Custom CSV Watchlist** | `InpSymbols != ""` | Splits comma-separated list, applies `InpSymbolPrefix` / `InpSymbolSuffix`, caps at `InpMaxSymbols`. |
| **1-Row Active Chart Widget** | `InpSymbols == ""` and `InpMaxSymbols == 1` | Locks dynamically onto `_Symbol` and updates automatically upon chart symbol switching. |
| **Market Watch Auto-Scan** | `InpSymbols == ""` and `InpMaxSymbols > 1` | Reads up to `InpMaxSymbols` visible Market Watch symbols and re-syncs if `SymbolsTotal(true)` changes. |

---

## 4. Synchronization, Throttling & 4-Corner UI Architecture

### 4.1. Short-History Custom Symbol Compatibility (`D1` Guard)

Custom symbols constructed from `100,000–200,000` M1 bars typically hold `~70–140` `D1` bars—fewer than the standard `250`-bar multi-timeframe window. To prevent `D1` dashboards from stalling on `"Sync..."`, `OnInit()` separates:

- **`g_min_req_bars = MathMax(InpBetaPeriod, InpAlphaPeriod) + 5`:** Exact minimum bar threshold checked by `CDataSync::EnsureHTFDataReady()` and `iBars()`.
- **`g_lookback_bars = MathMax(g_min_req_bars + 40, 250)`:** Desired upper cap (`g_bench_count = MathMin(avail, g_lookback_bars)`).

### 4.2. Render Throttling & DirectX Anti-Bleed Shields

1. **Zero-Freeze Throttling:** `OnCalculate()` throttles dashboard recalculation and `ChartRedraw(0)` to at most once every `250 ms` via `GetTickCount64()`, backed by `OnTimer()` (`InpRefreshSeconds`, default `2` s) for off-hours and cold-startup synchronization.
2. **4-Corner Coordinate Geometry:** Supports `FXD_TOP_LEFT`, `FXD_BOTTOM_LEFT`, `FXD_TOP_RIGHT`, and `FXD_BOTTOM_RIGHT`. Bottom anchors grow upward cleanly (`data -> col_hdr -> TitleHeader`); right anchors align column offsets leftward cleanly from `InpTableX`.
3. **DirectX Shielding & Dual-Layer Clicks:** Every cell pairs a solid `OBJ_RECTANGLE_LABEL` raster shield (`Z-Order = 99`) directly beneath a border-matched flat `OBJ_BUTTON` (`Z-Order = 100`) to prevent MT5 DirectX transparency bleed. `OnChartEvent()` intercepts clicks on both `S__SymBtn_*` and `B__SymBtn_*` layers to switch the active chart via `ChartSetSymbolPeriod(0, target_symbol, _Period)`.

---

## 5. Parameters Reference

### === Asset Selection & Timeframe Settings ===

- **`InpSymbols`** (*default: `"EURUSD,GBPUSD,AUDUSD,NZDUSD,USDJPY,USDCHF,USDCAD"`*): Comma-separated target symbol list. Leave empty with `InpMaxSymbols = 1` for Active Chart Widget mode, or empty with `InpMaxSymbols > 1` for Market Watch mode.
- **`InpMaxSymbols`** (*default: `15`*, *min: `1`*): Maximum number of asset rows displayed.
- **`InpTimeframe`** (*default: `PERIOD_CURRENT`*): Calculation timeframe (`PERIOD_CURRENT` or any timeframe).
- **`InpEvalBar`** (*default: `DASH_BAR_LIVE`*): `DASH_BAR_LIVE` (real-time forming bar) or `DASH_BAR_CLOSED` (last finalized bar).
- **`InpRefreshSeconds`** (*default: `2`*, *min: `1`*): Background `OnTimer()` refresh interval in seconds.
- **`InpInstanceID`** (*default: `1`*): Unique integer identifier allowing multiple dashboards on the same chart without object collisions.

### === Benchmark Source Settings ===

- **`InpBenchSource`** (*default: `FX_BENCH_CUSTOM_SYMBOL`*): `FX_BENCH_CUSTOM_SYMBOL` (typed symbol) or `FX_BENCH_EW7_INTERNAL` (built-in 7-pair basket).
- **`InpBenchmarkSymbol`** (*default: `"USD_EW5"`*): Custom/Synthetic or broker benchmark symbol name (used when `InpBenchSource = FX_BENCH_CUSTOM_SYMBOL`; affixes are NOT applied to this field).

### === FX Beta Settings ===

- **`InpBetaPeriod`** (*default: `20`*, *min: `3`*): Rolling Beta lookback window.
- **`InpOrientMode`** (*default: `FX_ORIENT_ALIGNED`*): `FX_ORIENT_ALIGNED` or `FX_ORIENT_RAW`.
- **`InpHighBetaLvl`** (*default: `1.00`*): High-Beta threshold (`>= 1.00`).
- **`InpLowBetaLvl`** (*default: `0.25`*): Neutral / decoupled threshold (`0.0 <= Low < High`).

### === FX Alpha Settings ===

- **`InpAlphaPeriod`** (*default: `20`*, *min: `4`*): Rolling Alpha regression window.
- **`InpDirMode`** (*default: `ALPHA_DIR_CHART`*): `ALPHA_DIR_CHART` or `ALPHA_DIR_VS_USD`.
- **`InpScaleMode`** (*default: `ALPHA_SCALE_CUM_PCT`*): `ALPHA_SCALE_CUM_PCT`, `ALPHA_SCALE_BPS_BAR`, or `ALPHA_SCALE_TSTAT_IR`.
- **`InpHighAlphaLvl`** (*default: `0.25`*): Strong Alpha threshold (e.g., `0.25` for `Cum%`, `2.00` for `t-Stat`).
- **`InpLowAlphaLvl`** (*default: `0.05`*): Noise dead-zone threshold (`0.0 <= Low < High`; e.g., `0.50` for `t-Stat`).

### === Built-In EW7 & Target Symbol Affix Settings ===

- **`InpSymbolPrefix`** / **`InpSymbolSuffix`** (*default: `""`*): Broker affixes applied to `InpSymbols` CSV entries and built-in `EW7` basket legs.
- **`InpSymEURUSD` .. `InpSymUSDCAD`**: Base names for the 7 major USD basket pairs when `InpBenchSource = FX_BENCH_EW7_INTERNAL`.

### === Placement, Group Header & Sizing (Pixels) ===

- **`InpAnchorCorner`** (*default: `FXD_TOP_LEFT`*): Dashboard anchor corner (`FXD_TOP_LEFT`, `FXD_BOTTOM_LEFT`, `FXD_TOP_RIGHT`, `FXD_BOTTOM_RIGHT`).
- **`InpTableX`** / **`InpTableY`** (*default: `20` / `50`*): Horizontal and vertical offsets from the selected anchor corner.
- **`InpColSymWidth`** / **`InpColBetaWidth`** / **`InpColAlphaWidth`** (*default: `110` / `90` / `110`*, *min: `40`*): Column widths in pixels.
- **`InpRowHeight`** / **`InpGap`** / **`InpFontSize`** (*default: `22` / `2` / `9`*): Row height (min `14`), cell gap, and UI font size (`Trebuchet MS`).
- **`InpShowTitleHeader`** / **`InpTitleText`** (*default: `false` / `"FX Majors"`*): Toggles and labels the full-width header bar above column headers.

### === Visual Theme Colors ===

- **`InpTitleBG`**, **`InpTitleTextCol`**, **`InpHeaderBG`**, **`InpHeaderText`**, **`InpActiveSymBG`**, **`InpActiveSymText`**, **`InpSymBG`**, **`InpSymText`**, **`InpColorNeutralBG`**, **`InpColorNeutralTx`**, **`InpColorPosNorm`**, **`InpColorPosHigh`**, **`InpColorNegNorm`**, **`InpColorNegHigh`**.

---

## 6. Quantitative Trading Workflows & Risk Disclaimer

### 6.1. Workflow 1: Simultaneous Portfolio Leader Scan Against `USD_EW5`

- **Setup:** `InpBenchSource = FX_BENCH_CUSTOM_SYMBOL`, `InpBenchmarkSymbol = "USD_EW5"`, `InpSymbols = "EURUSD,GBPUSD,AUDUSD,USDJPY,USDCHF"`, `InpOrientMode = FX_ORIENT_ALIGNED`, `InpScaleMode = ALPHA_SCALE_TSTAT_IR` (`High = 2.0`, `Low = 0.5`).
- **Action:** Identify rows showing **Blue Beta (`>= 1.0`)** paired with **Blue/Green Alpha (`>= +2.0 t-Stat`)** when USD weakens, or click the symbol row directly to inspect chart structure immediately.

### 6.2. Workflow 2: Asymmetric Cross-Pair Discovery (`ALPHA_DIR_VS_USD`)

- **Setup:** Switch `InpDirMode = ALPHA_DIR_VS_USD`.
- **Action:** Sort mentally for the strongest positive-Alpha currency (e.g., `EURUSD` at `▲ +2.45`) and the weakest negative-Alpha currency (e.g., `USDJPY` at `▼ -2.10`) to isolate high-momentum non-USD crosses (`EURJPY` Long).

### 6.3. Workflow 3: Multi-Timeframe Dashboard Stacking

- Attach two instances onto one master workspace chart using distinct `InpInstanceID` values (`1` and `2`), placing an `H1` scanner at `FXD_TOP_LEFT` and an `H4` or `D1` scanner at `FXD_BOTTOM_LEFT` (with `InpShowTitleHeader = true` and `InpTitleText = "H1 vs USD_EW5"` / `"H4 vs USD_EW5"`).

### 6.4. Workflow 4: Compact 1-Row Active Chart Widget

- Set `InpSymbols = ""`, `InpMaxSymbols = 1`, `InpAnchorCorner = FXD_BOTTOM_RIGHT`, `InpEvalBar = DASH_BAR_CLOSED` to display a single non-repainting status bar for whichever symbol chart you switch to.

### 6.5. Unified 4-Metric Decision Stack (`Correlation` -> `Beta` -> `Alpha` vs. `Lead–Lag`)

To combine **FX Beta/Alpha Dashboard Pro** cleanly with **FX Correlation Dashboard Pro**, apply the metrics sequentially:

1. **Quality Gate (`Correlation`):** Verify strong co-movement (`r >= 0.70`, or at least `>= 0.50`) before trusting Beta/Alpha slopes.
2. **Risk Sizing (`Beta`):** Use $\beta = r \cdot (\sigma_Y / \sigma_X)$ to normalize lot sizing inversely across low-Beta (`USDCHF`) and high-Beta (`AUDUSD`) pairs.
3. **Leader Selection (`Alpha`):** Choose the pair printing the strongest positive or negative `Alpha t-Stat` to capture idiosyncratic flow beyond the USD basket.

| Metric | Mathematical Form | Time Alignment | Analytical Role |
| :--- | :--- | :--- | :--- |
| **Correlation ($r$)** | $\dfrac{\text{Cov}(X, Y)}{\sigma_X \sigma_Y}$ | Simultaneous ($t$ vs $t$) | Scale-free coupling tightness (`-1` to `+1`); $r^2$ measures variance explained |
| **Beta ($\beta$)** | $\dfrac{\text{Cov}(X, Y)}{\text{Var}(X)} = r \cdot \dfrac{\sigma_Y}{\sigma_X}$ | Simultaneous ($t$ vs $t$) | Volatility-scaled directional sensitivity for risk/lot balancing |
| **Alpha ($\alpha$)** | $\bar{Y} - \beta \cdot \bar{X}$ | Simultaneous ($t$ vs $t$) | Excess return beyond benchmark Beta (`t-Stat` adjusts for residual noise) |
| **Lead–Lag** | $\text{Corr}(X_{t-k}, Y_t)$ vs $\text{Corr}(X_t, Y_{t-k})$ | Time-shifted ($k >= 1$) | Temporal precedence ($X$ moving $k$ bars ahead of $Y$), distinct from 0-lag `Beta`/`Alpha` |

> **Risk & Testing Disclaimer:** This dashboard is an analytical visualization and symbol-scanning tool implementing rolling regression mathematics. It does **not** guarantee profitability or risk-free trading. Any trading decisions or automated rules built around Beta/Alpha regimes require rigorous historical backtesting, walk-forward / out-of-sample validation, and strict stop-loss and position-sizing risk controls.

---

## 7. Chart Object Map & Integration Guide

### Buffer & Object Architecture

Because **FX Beta/Alpha Dashboard Pro** is a pure chart-window GUI scanner (`indicator_buffers = 0`, `indicator_plots = 0`), it exposes zero `iCustom()` data buffers. All graphical elements live strictly within an isolated per-instance namespace:

- **Namespace Prefix (`g_prefix`):** `FAD_<ChartID>_<CalcTimeframe>_<InpInstanceID>_`
- **Raster Shield Layer (`Z-Order = 99`):** `<g_prefix>S_<Suffix>` (`OBJ_RECTANGLE_LABEL`)
- **Flat Button Layer (`Z-Order = 100`):** `<g_prefix>B_<Suffix>` (`OBJ_BUTTON`)
- **Cell Suffixes:** `TitleHeader`, `H_Sym`, `H_Beta`, `H_Alpha`, `_SymBtn_<Symbol>`, `Beta_<Symbol>`, `Alpha_<Symbol>`
- **Clean Cleanup:** `OnDeinit()` calls `EventKillTimer(); ObjectsDeleteAll(0, g_prefix); ChartRedraw(0);`, leaving all user drawings and concurrent dashboards untouched.

### Automated EA Integration Note

To read numeric FX Beta and FX Alpha values programmatically inside an Expert Advisor via `iCustom()` + `CopyBuffer()`, query **`FX_Beta_Pro` (v3.00)** and **`FX_Alpha_Pro` (v3.00)** directly using the identical `FX_BENCH_CUSTOM_SYMBOL` and `InpBenchmarkSymbol` inputs.
