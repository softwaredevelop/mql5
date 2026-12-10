# Beta & Alpha Dashboard Pro (v2.00)

## Institutional 4-Corner Multi-Asset Cross-Asset Beta & Alpha Scanner & Widget

**Enterprise UI Edition — Single-Pass Benchmark, Overlap/Bridge/Hold Sync, Group Title Headers & 1-Row Widget Mode for MetaTrader 5*

---

## 1. Executive Summary & Clean-Slate Architecture

**Beta & Alpha Dashboard Pro (v2.00)** is the unified cross-asset comparative factor scanner and on-chart telemetry HUD of the Professional MQL5 Suite. Built for heterogeneous watchlists mixing US/European equities (`NVDA`, `SAP`), equity indices (`US500`, `USTEC`, `DE40`), volatility gauges (`VIX`), commodities (`XAUUSD`), and 24/7 crypto (`BTCUSD`, `ETHUSD`), it evaluates every symbol simultaneously against any selected benchmark (`InpBenchmarkSym`).

Upgraded in **v2.00** to unify our Dashboard and Widget standards into one maintainable codebase, it preserves the **Single-Pass Benchmark + Per-Row Observation Sync Architecture** (`Overlap`, `Bridge`, `Hold`) while introducing **4-corner anchoring**, an optional **Group Title Header Bar** (`InpShowTitleHeader`) for separating asset groups across independent panels, full **column/row sizing controls**, seamless border-matched flat buttons (`OBJPROP_BORDER_COLOR = bg_color`) shielded against DirectX bleed, and **Single-Row Active Chart Widget Mode** when `InpMaxSymbols = 1` with empty `InpSymbols`:

```text
┌────────────────────────────────────────────────────────────────────────┐
│            BETA & ALPHA DASHBOARD PRO ARCHITECTURAL OVERVIEW           │
├────────────────────────────────────────────────────────────────────────┤
│ 1. Dual Mode (Dash / Widget)  • InpMaxSymbols > 1: Multi-Asset Scanner │
│                               • InpMaxSymbols = 1 & Empty CSV: Active  │
│                                 Chart Symbol Widget (_Symbol lock)     │
├────────────────────────────────────────────────────────────────────────┤
│ 2. Single-Pass Benchmark      • Fetches InpBenchmarkSym once per cycle │
│    & 3-Mode Session Sync        + Overlap / Bridge / Hold per-row sync │
├────────────────────────────────────────────────────────────────────────┤
│ 3. Optional Group Title Bar   • Full-width TitleHeader above Column    │
│    & Multi-Instance ID          Headers; isolated via CAD_<Chart>_<ID> │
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
   SINGLE-PASS SHARED BENCHMARK (Fetched 1x per Cycle)
   ──> g_bench_rates[0 .. g_bench_count - 1]
                  │
                  ▼ (For each Row Symbol r = 0 .. M-1)
   CopyRates(sym[r]) ──> Two-Pointer Sweep + bench_active Gate
   ──> Build Paired Stream (g_obs_x[], g_obs_y[]) per InpSyncMode
                  │
                  ▼
   2-Pass Centered Moments over Latest InpBetaPeriod / InpAlphaPeriod
   ├── Beta  = (Sxy / Sxx) * (InpInvertBench ? -1.0 : +1.0)
   └── Alpha = FormatAlpha(mean_Y - beta_raw * mean_X) [Cum% / bps / tStat]
```

### 2.1. Shared Benchmark, Active Session Gate & Two-Pass Metrics

In each render cycle, `PrepareBenchmarkHistory()` pulls up to `MathMax(max_p * 6 + 100, 600)` candles for `InpBenchmarkSym` once. Each target row fetches `MathMax(max_p * 3 + 60, 250)` bars, evaluates up to `eval_end` (`LIVE` or `CLOSED`), and gates timestamps via $\text{bench\_active} = (t \ge b_{\text{time}} \;\land\; (t - b_{\text{time}}) < \text{tf\_sec})$:

- **`BETA_SYNC_ACTIVE_OVERLAP`:** Pure overlapping bars excluding overnight gaps; closed equities cleanly retain their last active reading.
- **`BETA_SYNC_COMMON_BRIDGE`:** Equal-span bridge returns across closed hours.
- **`BETA_SYNC_TIME_HOLD`:** Standard hold for `D1` charts and 24/7 or 23/5 watchlists.

From the resulting paired observations (`g_obs_x[]`, `g_obs_y[]`), exact 2-pass Beta ($\beta_s$) and Alpha ($\alpha_s$ in `Cum%`, `bps`, or `t-Stat`) are computed per row.

### 2.2. Exact 4-Corner Coordinate Equations

Let $W_{\text{sym}} = \text{InpColSymWidth}$, $W_\beta = \text{InpColBetaWidth}$, $W_\alpha = \text{InpColAlphaWidth}$, $H = \text{InpRowHeight}$, $G = \text{InpGap}$, $\text{step}_y = H + G$, and $\text{total\_w} = W_{\text{sym}} + W_\beta + W_\alpha + 2 G$:

- **Horizontal Column Offsets ($x_{\text{sym}}, x_\beta, x_\alpha$):**
  - **Left Corners (`CAD_TOP_LEFT`, `CAD_BOTTOM_LEFT`):**
    $$x_{\text{sym}} = X, \qquad x_\beta = X + W_{\text{sym}} + G, \qquad x_\alpha = X + W_{\text{sym}} + W_\beta + 2G$$
  - **Right Corners (`CAD_TOP_RIGHT`, `CAD_BOTTOM_RIGHT`):**
    $$x_{\text{sym}} = X + \text{total\_w}, \qquad x_\beta = X + W_\alpha + G + W_\beta, \qquad x_\alpha = X + W_\alpha$$

- **Vertical Row Offsets ($y$):**
  - **Top Corners (`CAD_TOP_LEFT`, `CAD_TOP_RIGHT`):**
    `title_y = Y`, `col_hdr_y = InpShowTitleHeader ? (Y + step_y) : Y`, `row_y(r) = col_hdr_y + (r + 1) * step_y`.
  - **Bottom Corners (`CAD_BOTTOM_LEFT`, `CAD_BOTTOM_RIGHT`):**
    `row_y(r) = Y + (N - 1 - r) * step_y`, `col_hdr_y = Y + N * step_y`, `title_y = Y + (N + 1) * step_y`.

---

## 3. Thermal Palette & Configuration Matrices

### 3.1. 5-Zone Thermal Dashboard Cell Matrix

| Zone | Beta Condition | Alpha Condition | Background Color | Text Color | Interpretation |
| :---: | :--- | :--- | :---: | :---: | :--- |
| **Strong Positive** | $\beta \ge +L_{\text{high}}$ | $\alpha \ge +A_{\text{high}}$ | `clrDodgerBlue` | `clrWhite` | High-Beta Leader / Strong Positive Alpha |
| **Moderate Positive** | $+L_{\text{low}} \le \beta < +L_{\text{high}}$ | $+A_{\text{low}} \le \alpha < +A_{\text{high}}$ | `clrMediumSeaGreen` | `clrWhite` | Defensive Beta / Moderate Positive Alpha |
| **Neutral / Noise** | $-L_{\text{low}} < \beta < +L_{\text{low}}$ | $-A_{\text{low}} < \alpha < +A_{\text{low}}$ | `clrWhite` | `clrDarkGray` | Decoupled Beta / Benchmark-Pure Noise |
| **Moderate Negative** | $-L_{\text{high}} < \beta \le -L_{\text{low}}$ | $-A_{\text{high}} < \alpha \le -A_{\text{low}}$ | `clrCoral` | `clrWhite` | Moderate Inverse Beta / Moderate Negative Alpha |
| **Strong Negative** | $\beta \le -L_{\text{high}}$ | $\alpha \le -A_{\text{high}}$ | `clrCrimson` | `clrWhite` | Strong Inverse Beta / Strong Negative Alpha |
| **Synchronizing** | `EMPTY_VALUE` | `EMPTY_VALUE` | `clrWhite` | `clrSilver` | Displays `"Sync..."` while symbol history loads |

### 3.2. Watchlist, Widget & Anchor Modes

| Setting | Condition / Option | Operational Behavior |
| :--- | :--- | :--- |
| `InpSymbols` | Non-empty CSV (`"NVDA,SAP,..."`) | Validates `SYMBOL_EXIST`, enables via `SymbolSelect()`, displays up to `InpMaxSymbols`. |
| `InpSymbols` | Empty (`""`) and `InpMaxSymbols == 1` | **Widget Mode:** Automatically locks to `_Symbol` and updates dynamically upon chart switches. |
| `InpSymbols` | Empty (`""`) and `InpMaxSymbols > 1` | **Market Watch Mode:** Displays active Market Watch symbols and auto-syncs additions/removals. |
| `InpShowTitleHeader` | `true` / `false` | Renders optional full-width `InpTitleText` group header bar above column headers. |
| `InpAnchorCorner` | `CAD_TOP_LEFT`, `BOTTOM_LEFT`, `TOP_RIGHT`, `BOTTOM_RIGHT` | Anchors panel cleanly to any chart corner with consistent left-to-right columns. |

---

## 4. Synchronization, Throttling & 1-Click Switching Protocol

1. **Dynamic Watchlist & Widget Auto-Sync:** `ParseSymbols()` handles CSV lists, Market Watch scanning, and Single-Row Active Chart locking seamlessly, while `OnCalculate()` detects Market Watch count shifts and active-symbol widget switches in real time.
2. **250 ms DirectX Throttling & Reentrancy Guard:** `OnCalculate()` throttles `RenderDashboard()` to at most once every `250 ms` via `GetTickCount64()`, while `g_updating` prevents overlapping redraws. `OnTimer()` ensures continuous synchronization across off-hours and initial downloads.
3. **Dual-Layer 1-Click Chart Switching (`OnChartEvent`):** Clicking either `B__SymBtn_<sym>` (`Z = 100`) or `S__SymBtn_<sym>` (`Z = 99`) resets `OBJPROP_STATE = false` immediately and invokes `ChartSetSymbolPeriod(0, target_symbol, _Period)`. Clicking non-switcher cells resets button state cleanly without altering the chart.
4. **Clean Exit & Multi-Instance Isolation:** Every object sets `OBJPROP_HIDDEN = true` and `OBJPROP_SELECTABLE = false`. `OnDeinit()` kills the timer and deletes strictly objects prefixed by `CAD_<ChartID>_<EnumToString(CalcTimeframe)>_<BenchmarkSym>_<InstanceID>_`.

---

## 5. Parameters Reference

### === Asset Selection & Timeframe Settings ===

- **`InpSymbols`** (*default: `""`*): Comma-separated target symbols; leave empty to scan Market Watch (or lock to `_Symbol` when `InpMaxSymbols == 1`).
- **`InpMaxSymbols`** (*default: `15`*): Maximum displayed rows (`1` activates Widget mode when `InpSymbols` is empty).
- **`InpTimeframe`** (*default: `PERIOD_CURRENT`*): Evaluation timeframe (`PERIOD_CURRENT` or higher HTF).
- **`InpEvalBar`** (*default: `CA_DASH_BAR_LIVE`*): Selects `CA_DASH_BAR_LIVE` or `CA_DASH_BAR_CLOSED`.
- **`InpRefreshSeconds`** (*default: `2`*): Background `OnTimer` refresh interval in seconds (minimum: `1`).
- **`InpInstanceID`** (*default: `1`*): Unique integer identifier allowing multiple categorized panels on the same chart.

### === Benchmark & Session Sync Settings ===

- **`InpBenchmarkSym`** (*default: `"US500"`*): Any valid broker benchmark symbol (`"US500"`, `"USTEC"`, `"VIX"`, `"BTCUSD"`).
- **`InpSyncMode`** (*default: `BETA_SYNC_ACTIVE_OVERLAP`*): Selects `BETA_SYNC_ACTIVE_OVERLAP`, `BETA_SYNC_COMMON_BRIDGE`, or `BETA_SYNC_TIME_HOLD`.
- **`InpInvertBench`** (*default: `false`*): Multiplies benchmark returns by `-1.0` for Beta.

### === Cross-Asset Beta & Alpha Settings ===

- **`InpBetaPeriod`** (`20`, min `3`), **`InpHighBetaLvl`** (`1.00`), **`InpLowBetaLvl`** (`0.25`).
- **`InpAlphaPeriod`** (`20`, min `4`), **`InpScaleMode`** (`CA_ALPHA_CUM_PCT` / `BPS_BAR` / `TSTAT_IR`), **`InpHighAlphaLvl`** (`1.00`), **`InpLowAlphaLvl`** (`0.20`).

### === Placement, Group Header & Sizing (Pixels) ===

- **`InpAnchorCorner`** (*default: `CAD_TOP_LEFT`*): Selects `CAD_TOP_LEFT`, `CAD_BOTTOM_LEFT`, `CAD_TOP_RIGHT`, or `CAD_BOTTOM_RIGHT`.
- **`InpTableX`** (`20`) / **`InpTableY`** (`50`), **`InpColSymWidth`** (`115`), **`InpColBetaWidth`** (`115`), **`InpColAlphaWidth`** (`120`), **`InpRowHeight`** (`22`), **`InpGap`** (`2`), **`InpFontSize`** (`9`).
- **`InpShowTitleHeader`** (*default: `false`*) / **`InpTitleText`** (*default: `"Cross-Asset Group"`*): Enables and titles the optional group header bar above the column headers.

### === Visual Theme Colors ===

- **`InpTitleBG`** (`clrMidnightBlue`), **`InpTitleTextCol`** (`clrWhite`), **`InpHeaderBG`** (`clrDarkSlateGray`), **`InpHeaderText`** (`clrWhite`), **`InpActiveSymBG`** (`clrSteelBlue`), **`InpActiveSymText`** (`clrWhite`), **`InpSymBG`** (`clrLightGray`), **`InpSymText`** (`clrBlack`), **`InpColorNeutralBG`**, **`InpColorNeutralTx`**, **`InpColorPosNorm`**, **`InpColorPosHigh`**, **`InpColorNegNorm`**, **`InpColorNegHigh`**.

---

## 6. Quantitative Trading Playbooks

```text
┌────────────────────────────────────────────────────────────────────────┐
│               BETA & ALPHA DASHBOARD PRO PLAYBOOKS                     │
├────────────────────────────────────────────────────────────────────────┤
│ 1. Categorized Multi-Panels:  Run Instance 1 ("US Equities", Top-Left) │
│                               + Instance 2 ("Crypto", Top-Right).      │
│ 2. 1-Row Chart Widget Mode:   Set InpSymbols="", InpMaxSymbols=1,      │
│                               CAD_BOTTOM_LEFT for single-chart HUD.    │
│ 3. Equity Sector Leadership:  Scan NVDA/AAPL/SAP vs US500; click Blue  │
│                               Beta + Blue Alpha tStat >= +2.0 leader.  │
│ 4. Market-Neutral Pairing:    Pair highest +Alpha stock (Long) against │
│                               weakest -Alpha stock (Short), Beta-sized.│
└────────────────────────────────────────────────────────────────────────┘
```

### 6.1. Playbook 1: Categorized Multi-Asset Group Dashboards (`InpShowTitleHeader = true`)

- **Setup:**
  - Instance 1: `InpSymbols = "NVDA,AAPL,MSFT,SAP"`, `InpBenchmarkSym = "US500"`, `InpShowTitleHeader = true`, `InpTitleText = "Equities vs US500"`, `InpAnchorCorner = CAD_TOP_LEFT`, `InpInstanceID = 1`.
  - Instance 2: `InpSymbols = "ETHUSD,SOLUSD,ADAUSD,SUIUSD"`, `InpBenchmarkSym = "BTCUSD"`, `InpSyncMode = BETA_SYNC_TIME_HOLD`, `InpShowTitleHeader = true`, `InpTitleText = "Altcoins vs BTC"`, `InpAnchorCorner = CAD_TOP_RIGHT`, `InpInstanceID = 2`.
- **Logic:** Separates completely different asset classes and benchmarks onto titled panels on the same chart with 1-click symbol navigation.

### 6.2. Playbook 2: Single-Row Active Chart Widget (`InpMaxSymbols = 1`)

- **Setup:** Set `InpSymbols = ""`, `InpMaxSymbols = 1`, `InpAnchorCorner = CAD_BOTTOM_LEFT`, `InpTableY = 30`.
- **Logic:** Automatically locks to `_Symbol` and updates whenever you switch charts—eliminating the need to maintain a separate widget indicator.

### 6.3. Playbook 3: Market-Neutral Long/Short Equity Pairing

- **Logic:** Under `InpSyncMode = BETA_SYNC_ACTIVE_OVERLAP`, pair the highest positive-Alpha symbol (`▲ +tStat >= 2.0`) Long against the weakest negative-Alpha symbol (`▼ -tStat <= -2.0`) Short, sizing legs inversely by their displayed Beta values to neutralize broad market (`US500`) exposure.

> **Risk & Testing Disclaimer:** This dashboard scanner renders statistical regression metrics across asynchronous time series strictly for analytical and research purposes. It does not guarantee profitability or risk-free trading. All trading decisions, pair selections, and automated systems guided by these metrics require thorough out-of-sample validation and forward testing; historical backtest results do not guarantee future performance.

---

## 7. Graphical Object Map & Programmatic Control

Because **Beta & Alpha Dashboard Pro** is a pure chart interface (`#property indicator_buffers 0`, `#property indicator_plots 0`), telemetry is rendered via raster-shielded flat buttons.

### Deterministic Object Namespace & Z-Order Map

All objects share the instance-isolated prefix:
`CAD_<ChartID>_<EnumToString(CalcTimeframe)>_<BenchmarkSym>_<InstanceID>_`

| Cell Role | Raster Shield (`Z=99`, `OBJ_RECTANGLE_LABEL`) | Foreground Button (`Z=100`, `OBJ_BUTTON`) | Width |
| :--- | :--- | :--- | :---: |
| **Optional Group Title** | `<prefix>S_TitleHeader` | `<prefix>B_TitleHeader` | `total_w` |
| **Header: Symbol** | `<prefix>S_H_Sym` | `<prefix>B_H_Sym` | `InpColSymWidth` |
| **Header: Beta** | `<prefix>S_H_Beta` | `<prefix>B_H_Beta` | `InpColBetaWidth` |
| **Header: Alpha** | `<prefix>S_H_Alpha` | `<prefix>B_H_Alpha` | `InpColAlphaWidth` |
| **Row `r`: Switcher** | `<prefix>S__SymBtn_<sym>` | `<prefix>B__SymBtn_<sym>` | `InpColSymWidth` |
| **Row `r`: Beta** | `<prefix>S_Beta_<sym>` | `<prefix>B_Beta_<sym>` | `InpColBetaWidth` |
| **Row `r`: Alpha** | `<prefix>S_Alpha_<sym>` | `<prefix>B_Alpha_<sym>` | `InpColAlphaWidth` |

### Programmatic Attachment Snippet (MQL5)

```mql5
//--- Example: Attach a Bottom-Left 1-Row Active Chart Cross-Asset Beta/Alpha Widget
int dash_handle = iCustom(_Symbol, _Period, "Beta_Alpha_Dashboard_Pro",
                          "",                        // InpSymbols (Empty + Max=1 -> Active Chart)
                          1,                         // InpMaxSymbols
                          PERIOD_CURRENT,            // InpTimeframe
                          CA_DASH_BAR_LIVE,          // InpEvalBar
                          2,                         // InpRefreshSeconds
                          1,                         // InpInstanceID
                          "US500",                   // InpBenchmarkSym
                          BETA_SYNC_ACTIVE_OVERLAP,  // InpSyncMode
                          false,                     // InpInvertBench
                          20,                        // InpBetaPeriod
                          1.00,                      // InpHighBetaLvl
                          0.25,                      // InpLowBetaLvl
                          20,                        // InpAlphaPeriod
                          CA_ALPHA_CUM_PCT           // InpScaleMode
                          // ... sizing & visual parameters fall back to defaults
                         );

if(dash_handle != INVALID_HANDLE)
   ChartIndicatorAdd(0, 0, dash_handle);
```
