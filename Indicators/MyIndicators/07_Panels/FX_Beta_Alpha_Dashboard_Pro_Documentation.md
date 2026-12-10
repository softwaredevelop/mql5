# FX Beta & Alpha Dashboard Pro (v2.00)

## Institutional 4-Corner Multi-Asset FX Beta & Alpha Comparative Scanner & Widget

**Enterprise UI Edition — Single-Pass EW-USD Benchmark, Group Title Headers, 1-Row Widget Mode & DirectX Shields for MetaTrader 5*

---

## 1. Executive Summary & Clean-Slate Architecture

**FX Beta & Alpha Dashboard Pro (v2.00)** is the unified multi-asset comparative scanner and on-chart telemetry HUD for Forex pairs evaluated against the **Equal-Weighted 7-Pair G8 USD Index**.

Upgraded in **v2.00** to unify our Dashboard and Widget standards into a single maintainable codebase, it preserves the **Single-Pass EW-USD Benchmark Architecture** (computing the 7-pair USD basket strictly once per cycle) while adding **4-corner anchoring**, an optional **Group Title Header Bar** (`InpShowTitleHeader`) for separating asset groups across independent panels, full **column/row sizing controls**, seamless border-matched flat buttons (`OBJPROP_BORDER_COLOR = bg_color`) shielded against DirectX bleed, and **Single-Row Active Chart Widget Mode** when `InpMaxSymbols = 1` with an empty `InpSymbols` field:

```text
┌────────────────────────────────────────────────────────────────────────┐
│           FX BETA & ALPHA DASHBOARD PRO ARCHITECTURAL OVERVIEW         │
├────────────────────────────────────────────────────────────────────────┤
│ 1. Dual Mode (Dash / Widget)  • InpMaxSymbols > 1: Multi-Asset Scanner │
│                               • InpMaxSymbols = 1 & Empty CSV: Active  │
│                                 Chart Symbol Widget (_Symbol lock)     │
├────────────────────────────────────────────────────────────────────────┤
│ 2. Single-Pass EW-USD Engine  • Computes CUSDIndexCalculator once per  │
│    (Zero Basket Redundancy)     cycle across all M dashboard rows      │
├────────────────────────────────────────────────────────────────────────┤
│ 3. Optional Group Title Bar   • Full-width TitleHeader above Column    │
│    & Multi-Instance ID          Headers; isolated via FAD_<Chart>_<TF> │
├────────────────────────────────────────────────────────────────────────┤
│ 4. 4-Corner Exact Geometry    • Supports Top-Left, Bottom-Left,        │
│    & Full Sizing Controls       Top-Right & Bottom-Right + Width/Height│
├────────────────────────────────────────────────────────────────────────┤
│ 5. Seamless DirectX Shields   • OBJ_RECTANGLE_LABEL (Z=99) behind      │
│    & 1-Click Chart Switching    BORDER_FLAT OBJ_BUTTON (Z=100)         │
└────────────────────────────────────────────────────────────────────────┘
```

---

## 2. Mathematical Foundations & 4-Corner Coordinate Geometry

```text
   SINGLE-PASS SHARED EW-USD BENCHMARK (Computed 1x per Cycle)
   ──> g_bench_time[], g_bench_ret[]
                  │
                  ▼ (For each Row Symbol r = 0 .. M-1)
   CopyRates(sym[r]) ──> Two-Pointer Timestamp Sweep ──> g_sym_ret[]
                  │
                  ▼
   2-Pass Centered Moments over [eval_idx - N + 1 .. eval_idx]
   ├── Beta  = (Sxy / Sxx) * ResolveBetaSign(sym[r])
   └── Alpha = FormatAlpha(mean_Y - beta_raw * mean_X) * ResolveAlphaSign(sym[r])
```

### 2.1. Shared Time Axis, Timestamp Alignment & Dual Metrics

In each render cycle, `PrepareUSDBenchmark()` validates readiness across all 7 USD basket pairs, acquires `g_lookback_bars` timestamps on `g_calc_timeframe`, executes `CUSDIndexCalculator` once, and extracts stationary benchmark log-returns $X_t = \ln(I_t / I_{t-1})$.

For each row symbol $s$, `ComputeSymbolBetaAlpha()` fetches `g_bench_count + 40` bars, aligns closes onto `g_bench_time[]` via a Two-Pointer sweep (handling 1–2 minute Friday close offsets seamlessly), and computes exact 2-pass Beta and Alpha at `eval_idx` (`DASH_BAR_LIVE` or `DASH_BAR_CLOSED`):

- **FX Beta:** $\beta_s = (\text{Cov}/\text{Var}_x) \cdot \text{BetaSign}_s$ (`FX_ORIENT_ALIGNED` flips USD-Quote pairs by `-1.0`; `FX_ORIENT_RAW` uses `+1.0`).
- **FX Alpha:** $\alpha_{\text{bar}, s} = (\bar{Y} - \beta_{\text{raw}, s} \bar{X}) \cdot \text{AlphaSign}_s$ (`ALPHA_DIR_CHART` uses `+1.0`; `ALPHA_DIR_VS_USD` flips USD-Base pairs by `-1.0`), scaled as `Cum%`, `bps/bar`, or noise-normalized `t-Stat`.

### 2.2. Exact 4-Corner Coordinate Equations

Let $W_{\text{sym}} = \text{InpColSymWidth}$, $W_\beta = \text{InpColBetaWidth}$, $W_\alpha = \text{InpColAlphaWidth}$, $H = \text{InpRowHeight}$, $G = \text{InpGap}$, $\text{step}_y = H + G$, and $\text{total\_w} = W_{\text{sym}} + W_\beta + W_\alpha + 2 G$:

- **Horizontal Column Offsets ($x_{\text{sym}}, x_\beta, x_\alpha$):**
  - **Left Corners (`FXD_TOP_LEFT`, `FXD_BOTTOM_LEFT`):**
    $$x_{\text{sym}} = X, \qquad x_\beta = X + W_{\text{sym}} + G, \qquad x_\alpha = X + W_{\text{sym}} + W_\beta + 2G$$
  - **Right Corners (`FXD_TOP_RIGHT`, `FXD_BOTTOM_RIGHT`):**
    $$x_{\text{sym}} = X + \text{total\_w}, \qquad x_\beta = X + W_\alpha + G + W_\beta, \qquad x_\alpha = X + W_\alpha$$

- **Vertical Row Offsets ($y$):**
  - **Top Corners (`FXD_TOP_LEFT`, `FXD_TOP_RIGHT`):**
    `title_y = Y`, `col_hdr_y = InpShowTitleHeader ? (Y + step_y) : Y`, `row_y(r) = col_hdr_y + (r + 1) * step_y`.
  - **Bottom Corners (`FXD_BOTTOM_LEFT`, `FXD_BOTTOM_RIGHT`):**
    `row_y(r) = Y + (N - 1 - r) * step_y`, `col_hdr_y = Y + N * step_y`, `title_y = Y + (N + 1) * step_y`.

---

## 3. Thermal Palette & Configuration Matrices

### 3.1. 5-Zone Thermal Dashboard Cell Matrix

| Zone | Beta Condition | Alpha Condition | Background Color | Text Color | Interpretation |
| :---: | :--- | :--- | :---: | :---: | :--- |
| **Strong Positive** | $\beta \ge +L_{\text{high}}$ | $\alpha \ge +A_{\text{high}}$ | `clrDodgerBlue` | `clrWhite` | High-Beta Leader / Strong Positive Alpha |
| **Moderate Positive** | $+L_{\text{low}} \le \beta < +L_{\text{high}}$ | $+A_{\text{low}} \le \alpha < +A_{\text{high}}$ | `clrMediumSeaGreen` | `clrWhite` | Normal Positive Beta / Moderate Positive Alpha |
| **Neutral / Noise** | $-L_{\text{low}} < \beta < +L_{\text{low}}$ | $-A_{\text{low}} < \alpha < +A_{\text{low}}$ | `clrWhite` | `clrDarkGray` | Decoupled Beta / Benchmark-Pure Noise |
| **Moderate Negative** | $-L_{\text{high}} < \beta \le -L_{\text{low}}$ | $-A_{\text{high}} < \alpha \le -A_{\text{low}}$ | `clrCoral` | `clrWhite` | Moderate Inverse Beta / Moderate Negative Alpha |
| **Strong Negative** | $\beta \le -L_{\text{high}}$ | $\alpha \le -A_{\text{high}}$ | `clrCrimson` | `clrWhite` | Strong Inverse Beta / Strong Negative Alpha |
| **Synchronizing** | `EMPTY_VALUE` | `EMPTY_VALUE` | `clrWhite` | `clrSilver` | Displays `"Sync..."` while symbol history loads |

### 3.2. Watchlist, Widget & Anchor Modes

| Setting | Condition / Option | Operational Behavior |
| :--- | :--- | :--- |
| `InpSymbols` | Non-empty CSV (`"EURUSD,GBPUSD,..."`) | Applies broker `Prefix`/`Suffix`, validates `SYMBOL_EXIST`, displays up to `InpMaxSymbols`. |
| `InpSymbols` | Empty (`""`) and `InpMaxSymbols == 1` | **Widget Mode:** Automatically locks to `_Symbol` and updates dynamically upon chart switches. |
| `InpSymbols` | Empty (`""`) and `InpMaxSymbols > 1` | **Market Watch Mode:** Displays active Market Watch symbols and auto-syncs additions/removals. |
| `InpShowTitleHeader` | `true` / `false` | Renders optional full-width `InpTitleText` group header bar above column headers. |
| `InpAnchorCorner` | `FXD_TOP_LEFT`, `BOTTOM_LEFT`, `TOP_RIGHT`, `BOTTOM_RIGHT` | Anchors panel cleanly to any chart corner with consistent left-to-right columns. |

---

## 4. Synchronization, Throttling & 1-Click Switching Protocol

1. **Affix-Safe Resolution & Auto-Sync:** `ApplyAffixes()` avoids double-affixing, `ParseSymbols()` enables valid symbols via `SymbolSelect()`, and `OnCalculate()` detects both Market Watch count shifts and active-symbol widget switches in real time.
2. **250 ms DirectX Throttling & Reentrancy Guard:** `OnCalculate()` throttles `RenderDashboard()` to at most once every `250 ms` via `GetTickCount64()`, while `g_updating` prevents overlapping redraws. `OnTimer()` ensures continuous synchronization across off-hours and initial downloads.
3. **Dual-Layer 1-Click Chart Switching (`OnChartEvent`):** Clicking either `B__SymBtn_<sym>` (`Z = 100`) or `S__SymBtn_<sym>` (`Z = 99`) resets `OBJPROP_STATE = false` immediately and invokes `ChartSetSymbolPeriod(0, target_symbol, _Period)`. Clicking non-switcher cells resets button state cleanly without modifying the chart.
4. **Clean Exit & Multi-Instance Isolation:** Every object sets `OBJPROP_HIDDEN = true` and `OBJPROP_SELECTABLE = false`. `OnDeinit()` kills the timer and deletes strictly objects prefixed by `FAD_<ChartID>_<EnumToString(CalcTimeframe)>_<InstanceID>_`.

---

## 5. Parameters Reference

### === Asset Selection & Timeframe Settings ===

- **`InpSymbols`** (*default: `"EURUSD,GBPUSD,AUDUSD,NZDUSD,USDJPY,USDCHF,USDCAD"`*): Comma-separated target symbols; set empty (`""`) for Market Watch or set `InpMaxSymbols = 1` for Single-Row Active Chart Widget mode.
- **`InpMaxSymbols`** (*default: `15`*): Maximum displayed rows (`1` activates Widget mode when `InpSymbols` is empty).
- **`InpTimeframe`** (*default: `PERIOD_CURRENT`*): Evaluation timeframe (`PERIOD_CURRENT` or higher HTF).
- **`InpEvalBar`** (*default: `DASH_BAR_LIVE`*): Selects `DASH_BAR_LIVE` or `DASH_BAR_CLOSED`.
- **`InpRefreshSeconds`** (*default: `2`*): Background `OnTimer` refresh interval in seconds (minimum: `1`).
- **`InpInstanceID`** (*default: `1`*): Unique integer identifier allowing multiple categorized panels on the same chart.

### === FX Beta Settings ===

- **`InpBetaPeriod`** (`20`, min `3`), **`InpOrientMode`** (`FX_ORIENT_ALIGNED` / `FX_ORIENT_RAW`), **`InpHighBetaLvl`** (`1.00`), **`InpLowBetaLvl`** (`0.25`).

### === FX Alpha Settings ===

- **`InpAlphaPeriod`** (`20`, min `4`), **`InpDirMode`** (`ALPHA_DIR_CHART` / `ALPHA_DIR_VS_USD`), **`InpScaleMode`** (`ALPHA_SCALE_CUM_PCT` / `BPS_BAR` / `TSTAT_IR`), **`InpHighAlphaLvl`** (`0.25`), **`InpLowAlphaLvl`** (`0.05`).

### === Forex Basket Symbols (7-Pair Equal-Weighted USD) ===

- **`InpSymbolPrefix`** / **`InpSymbolSuffix`**, **`InpSymEURUSD` .. `InpSymUSDCAD`**.

### === Placement, Group Header & Sizing (Pixels) ===

- **`InpAnchorCorner`** (*default: `FXD_TOP_LEFT`*): Selects `FXD_TOP_LEFT`, `FXD_BOTTOM_LEFT`, `FXD_TOP_RIGHT`, or `FXD_BOTTOM_RIGHT`.
- **`InpTableX`** (`20`) / **`InpTableY`** (`50`), **`InpColSymWidth`** (`110`), **`InpColBetaWidth`** (`90`), **`InpColAlphaWidth`** (`110`), **`InpRowHeight`** (`22`), **`InpGap`** (`2`), **`InpFontSize`** (`9`).
- **`InpShowTitleHeader`** (*default: `false`*) / **`InpTitleText`** (*default: `"FX Majors"`*): Enables and titles the optional group header bar above the column headers.

### === Visual Theme Colors ===

- **`InpTitleBG`** (`clrMidnightBlue`), **`InpTitleTextCol`** (`clrWhite`), **`InpHeaderBG`** (`clrDarkSlateGray`), **`InpHeaderText`** (`clrWhite`), **`InpActiveSymBG`** (`clrSteelBlue`), **`InpActiveSymText`** (`clrWhite`), **`InpSymBG`** (`clrLightGray`), **`InpSymText`** (`clrBlack`), **`InpColorNeutralBG`**, **`InpColorNeutralTx`**, **`InpColorPosNorm`**, **`InpColorPosHigh`**, **`InpColorNegNorm`**, **`InpColorNegHigh`**.

---

## 6. Quantitative Trading Playbooks

```text
┌────────────────────────────────────────────────────────────────────────┐
│                FX BETA & ALPHA DASHBOARD PLAYBOOKS                     │
├────────────────────────────────────────────────────────────────────────┤
│ 1. Best-in-Class Pair Selection: Scan all 7 majors simultaneously;     │
│                                  click Blue Beta + Strong Alpha leader.│
│ 2. Asymmetric Cross Synthesis:   Use ALPHA_DIR_VS_USD; pair strongest  │
│                                  +Alpha leg against weakest -Alpha leg.│
│ 3. Categorized Multi-Panels:     Run Instance 1 ("FX Majors", Top-Left)│
│                                  + Instance 2 ("JPY Crosses", Top-Right│
│ 4. 1-Row Chart Widget Mode:      Set InpSymbols="", InpMaxSymbols=1,   │
│                                  FXD_BOTTOM_LEFT for single-chart HUD. │
└────────────────────────────────────────────────────────────────────────┘
```

### 6.1. Playbook 1: Categorized FX Group Dashboards (`InpShowTitleHeader = true`)

- **Setup:**
  - Instance 1: `InpSymbols = "EURUSD,GBPUSD,AUDUSD,NZDUSD,USDJPY,USDCHF,USDCAD"`, `InpShowTitleHeader = true`, `InpTitleText = "FX Majors"`, `InpAnchorCorner = FXD_TOP_LEFT`, `InpInstanceID = 1`.
  - Instance 2: `InpSymbols = "EURJPY,GBPJPY,AUDJPY,EURGBP,XAUUSD"`, `InpShowTitleHeader = true`, `InpTitleText = "Crosses & Metals"`, `InpAnchorCorner = FXD_TOP_RIGHT`, `InpInstanceID = 2`.
- **Logic:** Separates primary USD majors from secondary crosses cleanly with labeled panels and instant 1-click navigation.

### 6.2. Playbook 2: Single-Row Active Chart Widget (`InpMaxSymbols = 1`)

- **Setup:** Set `InpSymbols = ""`, `InpMaxSymbols = 1`, `InpAnchorCorner = FXD_BOTTOM_LEFT`, `InpTableY = 30`.
- **Logic:** Automatically locks to `_Symbol` and updates whenever you switch charts—replacing a standalone widget indicator without maintaining separate codebases.

### 6.3. Playbook 3: Cross-Currency Pair Discovery (`ALPHA_DIR_VS_USD`)

- **Setup:** Set `InpDirMode = ALPHA_DIR_VS_USD`, `InpScaleMode = ALPHA_SCALE_CUM_PCT`.
- **Logic:** Ranks non-USD currency strength uniformly across all majors; pair the strongest `+Alpha` row against the weakest `-Alpha` row to isolate asymmetric cross opportunities.

> **Risk & Testing Disclaimer:** This dashboard scanner renders statistical regression metrics strictly for analytical and research purposes. It does not guarantee profitability or risk-free trading. All trading decisions, pair selections, and automated systems guided by these metrics require thorough out-of-sample validation and forward testing; historical backtest results do not guarantee future performance.

---

## 7. Graphical Object Map & Programmatic Control

Because **FX Beta & Alpha Dashboard Pro** is a pure chart interface (`#property indicator_buffers 0`, `#property indicator_plots 0`), telemetry is rendered via raster-shielded flat buttons.

### Deterministic Object Namespace & Z-Order Map

All objects share the instance-isolated prefix:
`FAD_<ChartID>_<EnumToString(CalcTimeframe)>_<InstanceID>_`

| Cell Role | Raster Shield (`Z=99`, `OBJ_RECTANGLE_LABEL`) | Foreground Button (`Z=100`, `OBJ_BUTTON`) | Width |
| :--- | :--- | :--- | :---: |
| **Optional Group Title** | `<prefix>S_TitleHeader` | `<prefix>B_TitleHeader` | `total_w` |
| **Header: Symbol** | `<prefix>S_H_Sym` | `<prefix>B_H_Sym` | `InpColSymWidth` |
| **Header: FX Beta** | `<prefix>S_H_Beta` | `<prefix>B_H_Beta` | `InpColBetaWidth` |
| **Header: FX Alpha** | `<prefix>S_H_Alpha` | `<prefix>B_H_Alpha` | `InpColAlphaWidth` |
| **Row `r`: Switcher** | `<prefix>S__SymBtn_<sym>` | `<prefix>B__SymBtn_<sym>` | `InpColSymWidth` |
| **Row `r`: FX Beta** | `<prefix>S_Beta_<sym>` | `<prefix>B_Beta_<sym>` | `InpColBetaWidth` |
| **Row `r`: FX Alpha** | `<prefix>S_Alpha_<sym>` | `<prefix>B_Alpha_<sym>` | `InpColAlphaWidth` |

### Programmatic Attachment Snippet (MQL5)

```mql5
//--- Example: Attach a Bottom-Left 1-Row Active Chart FX Beta/Alpha Widget
int dash_handle = iCustom(_Symbol, _Period, "FX_Beta_Alpha_Dashboard_Pro",
                          "",                       // InpSymbols (Empty + Max=1 -> Active Chart)
                          1,                        // InpMaxSymbols
                          PERIOD_CURRENT,           // InpTimeframe
                          DASH_BAR_LIVE,            // InpEvalBar
                          2,                        // InpRefreshSeconds
                          1,                        // InpInstanceID
                          20,                       // InpBetaPeriod
                          FX_ORIENT_ALIGNED,        // InpOrientMode
                          1.00,                     // InpHighBetaLvl
                          0.25,                     // InpLowBetaLvl
                          20,                       // InpAlphaPeriod
                          ALPHA_DIR_CHART,          // InpDirMode
                          ALPHA_SCALE_CUM_PCT       // InpScaleMode
                          // ... basket, sizing & visual parameters fall back to defaults
                         );

if(dash_handle != INVALID_HANDLE)
   ChartIndicatorAdd(0, 0, dash_handle);
```
