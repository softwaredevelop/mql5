# Correlation Dashboard Pro (v2.00)

## Institutional 4-Corner Multi-Asset Cross-Asset Correlation Scanner & Widget

**Enterprise UI Edition — Single-Pass Benchmark, Overlap/Bridge/Hold Sync, Group Title Headers & 1-Row Widget Mode for MetaTrader 5*

---

## 1. Executive Summary & Clean-Slate Architecture

**Correlation Dashboard Pro (v2.00)** is the unified multi-asset rolling Pearson correlation ($r \in [-1.0, +1.0]$) scanner and on-chart telemetry HUD of the Professional MQL5 Suite. Presenting a clean 3-column layout (`Symbol (TF)`, `Bench (Sync)`, `Corr (Period Data)`), it monitors heterogeneous watchlists (`US500`, `USTEC`, `DE40`, `JP225`, `NVDA`, `SAP`, `XAUUSD`, `USOUSD`/`XTIUSD`, `VIX`, `BTCUSD`, FX pairs) simultaneously against any selected benchmark (`InpBenchmarkSym`).

Upgraded in **v2.00** to unify our Dashboard and Widget standards into one maintainable codebase, it preserves the **Single-Pass Benchmark + Per-Row Observation Sync Architecture** (`Overlap`, `Bridge`, `Hold`) while introducing **4-corner anchoring**, an optional **Group Title Header Bar** (`InpShowTitleHeader`) for separating asset groups across independent panels, full **column/row sizing controls**, seamless border-matched flat buttons (`OBJPROP_BORDER_COLOR = bg_color`) shielded against DirectX bleed, and **Single-Row Active Chart Widget Mode** when `InpMaxSymbols = 1` with empty `InpSymbols`:

```text
┌────────────────────────────────────────────────────────────────────────┐
│            CORRELATION DASHBOARD PRO ARCHITECTURAL OVERVIEW            │
├────────────────────────────────────────────────────────────────────────┤
│ 1. Dual Mode (Dash / Widget)  • InpMaxSymbols > 1: Multi-Asset Scanner │
│                               • InpMaxSymbols = 1 & Empty CSV: Active  │
│                                 Chart Symbol Widget (_Symbol lock)     │
├────────────────────────────────────────────────────────────────────────┤
│ 2. Single-Pass Benchmark      • Fetches InpBenchmarkSym once per cycle │
│    & 3-Mode Session Sync        + Overlap / Bridge / Hold per-row sync │
├────────────────────────────────────────────────────────────────────────┤
│ 3. Optional Group Title Bar   • Full-width TitleHeader above Column    │
│    & Multi-Instance ID          Headers; isolated via CDW_<Chart>_<ID> │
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
   ──> Build Paired Stream (g_obs_x[], g_obs_y[]) per SyncMode & DataMode
                  │
                  ▼
   2-Pass Centered Pearson r over Latest InpCorrPeriod Observations
   r = Clamp( Sxy / sqrt(Sxx * Syy), -1.0, +1.0 )
```

### 2.1. Shared Benchmark, Active Session Gate & Clamped Pearson $r$

In each render cycle, `PrepareBenchmarkHistory()` pulls up to `MathMax(InpCorrPeriod * 6 + 100, 600)` candles for `InpBenchmarkSym` once. Each row symbol fetches `MathMax(InpCorrPeriod * 3 + 60, 250)` bars, evaluates up to `eval_end` (`LIVE` or `CLOSED`), and gates timestamps via $\text{bench\_active} = (t \ge b_{\text{time}} \;\land\; (t - b_{\text{time}}) < \text{tf\_sec})$:

- **`CORR_SYNC_ACTIVE_OVERLAP`:** Pure overlapping bars excluding overnight gaps; closed equities cleanly retain their last active reading.
- **`CORR_SYNC_COMMON_BRIDGE`:** Equal-span bridge returns across closed hours.
- **`CORR_SYNC_TIME_HOLD`:** Standard hold for `D1` charts and 24/7 or 23/5 watchlists.

From the resulting valid paired observations (`CA_CORR_LOG_RETURNS` or `CA_CORR_RAW_PRICE`, multiplied by `-1.0` on $X$ when `InpInvertBench = true`):

$$r_s = \max\left(-1.0,\; \min\left(+1.0,\; \frac{S_{xy, s}}{\sqrt{S_{xx, s} \cdot S_{yy, s}}}\right)\right)$$

emitting `EMPTY_VALUE` (`"Sync..."`) whenever $S_{xx, s} \le 1.0 \times 10^{-16}$ or $S_{yy, s} \le 1.0 \times 10^{-16}$.

### 2.2. Exact 4-Corner Coordinate Equations

Let $W_{\text{sym}} = \text{InpColSymWidth}$, $W_b = \text{InpColBenchWidth}$, $W_c = \text{InpColCorrWidth}$, $H = \text{InpRowHeight}$, $G = \text{InpGap}$, $\text{step}_y = H + G$, and $\text{total\_w} = W_{\text{sym}} + W_b + W_c + 2 G$:

- **Horizontal Column Offsets ($x_{\text{sym}}, x_b, x_c$):**
  - **Left Corners (`CDW_TOP_LEFT`, `CDW_BOTTOM_LEFT`):**
    $$x_{\text{sym}} = X, \qquad x_b = X + W_{\text{sym}} + G, \qquad x_c = X + W_{\text{sym}} + W_b + 2G$$
  - **Right Corners (`CDW_TOP_RIGHT`, `CDW_BOTTOM_RIGHT`):**
    $$x_{\text{sym}} = X + \text{total\_w}, \qquad x_b = X + W_c + G + W_b, \qquad x_c = X + W_c$$

- **Vertical Row Offsets ($y$):**
  - **Top Corners (`CDW_TOP_LEFT`, `CDW_TOP_RIGHT`):**
    `title_y = Y`, `col_hdr_y = InpShowTitleHeader ? (Y + step_y) : Y`, `row_y(r) = col_hdr_y + (r + 1) * step_y`.
  - **Bottom Corners (`CDW_BOTTOM_LEFT`, `CDW_BOTTOM_RIGHT`):**
    `row_y(r) = Y + (N - 1 - r) * step_y`, `col_hdr_y = Y + N * step_y`, `title_y = Y + (N + 1) * step_y`.

---

## 3. Thermal Palette & Configuration Matrices

### 3.1. 5-Zone Correlation Dashboard Cell Matrix

Let $L_{\text{strong}} = \text{InpStrongLevel}$ (default `0.70`) and $L_{\text{weak}} = \text{InpWeakLevel}$ (default `0.30`):

| Zone | Condition | Background Color | Text Color | Interpretation |
| :---: | :--- | :---: | :---: | :--- |
| **Strong Positive** | $r \ge +L_{\text{strong}}$ | `clrDodgerBlue` | `clrWhite` | Strong positive synchronization |
| **Moderate Positive** | $+L_{\text{weak}} \le r < +L_{\text{strong}}$ | `clrMediumSeaGreen` | `clrWhite` | Moderate positive co-movement |
| **Uncorrelated** | $-L_{\text{weak}} < r < +L_{\text{weak}}$ | `clrWhite` | `clrDarkGray` | Independent / Uncorrelated regime |
| **Moderate Negative** | $-L_{\text{strong}} < r \le -L_{\text{weak}}$ | `clrCoral` | `clrWhite` | Moderate negative / inverse co-movement |
| **Strong Negative** | $r \le -L_{\text{strong}}$ | `clrCrimson` | `clrWhite` | Strong negative / mirror inversion |
| **Synchronizing** | `EMPTY_VALUE` | `clrWhite` | `clrSilver` | Displays `"Sync..."` while symbol history loads |

### 3.2. Watchlist, Widget & Anchor Modes

| Setting | Condition / Option | Operational Behavior |
| :--- | :--- | :--- |
| `InpSymbols` | Non-empty CSV (`"USTEC,DE40,..."`) | Validates `SYMBOL_EXIST`, enables via `SymbolSelect()`, displays up to `InpMaxSymbols`. |
| `InpSymbols` | Empty (`""`) and `InpMaxSymbols == 1` | **Widget Mode:** Automatically locks to `_Symbol` and updates dynamically upon chart switches. |
| `InpSymbols` | Empty (`""`) and `InpMaxSymbols > 1` | **Market Watch Mode:** Displays active Market Watch symbols and auto-syncs additions/removals. |
| `InpShowTitleHeader` | `true` / `false` | Renders optional full-width `InpTitleText` group header bar above column headers. |
| `InpAnchorCorner` | `CDW_TOP_LEFT`, `BOTTOM_LEFT`, `TOP_RIGHT`, `BOTTOM_RIGHT` | Anchors panel cleanly to any chart corner with consistent left-to-right columns. |

---

## 4. Synchronization, Throttling & 1-Click Switching Protocol

1. **Dynamic Watchlist & Widget Auto-Sync:** `ParseSymbols()` handles CSV lists, Market Watch scanning, and Single-Row Active Chart locking seamlessly, while `OnCalculate()` detects Market Watch count shifts and active-symbol widget switches in real time.
2. **250 ms DirectX Throttling & Reentrancy Guard:** `OnCalculate()` throttles `RenderDashboard()` to at most once every `250 ms` via `GetTickCount64()`, while `g_updating` prevents overlapping redraws. `OnTimer()` ensures continuous synchronization across off-hours and initial downloads.
3. **Dual-Layer 1-Click Chart Switching (`OnChartEvent`):** Clicking either `B__SymBtn_<sym>` (`Z = 100`) or `S__SymBtn_<sym>` (`Z = 99`) resets `OBJPROP_STATE = false` immediately and invokes `ChartSetSymbolPeriod(0, target_symbol, _Period)`. Clicking non-switcher cells resets button state cleanly without altering the chart.
4. **Clean Exit & Multi-Instance Isolation:** Every object sets `OBJPROP_HIDDEN = true` and `OBJPROP_SELECTABLE = false`. `OnDeinit()` kills the timer and deletes strictly objects prefixed by `CDW_<ChartID>_<EnumToString(CalcTimeframe)>_<BenchmarkSym>_<InstanceID>_`.

---

## 5. Parameters Reference

### === Asset Selection & Timeframe Settings ===

- **`InpSymbols`** (*default: `""`*): Comma-separated target symbols; leave empty to scan Market Watch (or lock to `_Symbol` when `InpMaxSymbols == 1`).
- **`InpMaxSymbols`** (*default: `15`*): Maximum displayed rows (`1` activates Widget mode when `InpSymbols` is empty).
- **`InpTimeframe`** (*default: `PERIOD_CURRENT`*): Evaluation timeframe (`PERIOD_CURRENT` or higher HTF).
- **`InpEvalBar`** (*default: `CORR_DASH_BAR_LIVE`*): Selects `CORR_DASH_BAR_LIVE` or `CORR_DASH_BAR_CLOSED`.
- **`InpRefreshSeconds`** (*default: `2`*): Background `OnTimer` refresh interval in seconds (minimum: `1`).
- **`InpInstanceID`** (*default: `1`*): Unique integer identifier allowing multiple categorized panels on the same chart.

### === Benchmark & Correlation Settings ===

- **`InpBenchmarkSym`** (*default: `"US500"`*): Any valid broker benchmark symbol (`"US500"`, `"USTEC"`, `"VIX"`, `"BTCUSD"`, `"USD_EW5"`, `"Brent"`).
- **`InpCorrPeriod`** (*default: `20`*): Rolling observation window (minimum: `3`).
- **`InpSyncMode`** (*default: `CORR_SYNC_ACTIVE_OVERLAP`*): Selects `CORR_SYNC_ACTIVE_OVERLAP`, `CORR_SYNC_COMMON_BRIDGE`, or `CORR_SYNC_TIME_HOLD`.
- **`InpDataMode`** (*default: `CA_CORR_LOG_RETURNS`*): Selects `CA_CORR_LOG_RETURNS` or `CA_CORR_RAW_PRICE`.
- **`InpInvertBench`** (*default: `false`*): Multiplies benchmark series by `-1.0` (`(Inv)` tag appended in Bench column).

### === Thresholds, Placement & Sizing (Pixels) ===

- **`InpStrongLevel`** (`0.70`), **`InpWeakLevel`** (`0.30`).
- **`InpAnchorCorner`** (*default: `CDW_TOP_LEFT`*): Selects `CDW_TOP_LEFT`, `CDW_BOTTOM_LEFT`, `CDW_TOP_RIGHT`, or `CDW_BOTTOM_RIGHT`.
- **`InpTableX`** (`20`) / **`InpTableY`** (`50`), **`InpColSymWidth`** (`110`), **`InpColBenchWidth`** (`120`), **`InpColCorrWidth`** (`105`), **`InpRowHeight`** (`22`), **`InpGap`** (`2`), **`InpFontSize`** (`9`).
- **`InpShowTitleHeader`** (*default: `false`*) / **`InpTitleText`** (*default: `"Correlation Group"`*): Enables and titles the optional group header bar above the column headers.

### === Visual Theme Colors ===

- **`InpTitleBG`** (`clrMidnightBlue`), **`InpTitleTextCol`** (`clrWhite`), **`InpHeaderBG`** (`clrDarkSlateGray`), **`InpHeaderText`** (`clrWhite`), **`InpActiveSymBG`** (`clrSteelBlue`), **`InpActiveSymText`** (`clrWhite`), **`InpSymBG`** (`clrLightGray`), **`InpSymText`** (`clrBlack`), **`InpColorNeutralBG`**, **`InpColorNeutralTx`**, **`InpColorPosNorm`**, **`InpColorPosStrong`**, **`InpColorNegNorm`**, **`InpColorNegHigh`**.

---

## 6. Quantitative Trading Playbooks

```text
┌────────────────────────────────────────────────────────────────────────┐
│                  CORRELATION DASHBOARD PRO PLAYBOOKS                   │
├────────────────────────────────────────────────────────────────────────┤
│ 1. Categorized Multi-Panels:  Run Instance 1 ("Indices", Top-Left) +   │
│                               Instance 2 ("FX Majors", Top-Right).     │
│ 2. 1-Row Chart Widget Mode:   Set InpSymbols="", InpMaxSymbols=1,      │
│                               CDW_BOTTOM_LEFT for single-chart HUD.    │
│ 3. Global Index Rotation:     Track US500, USTEC, DE40, JP225 vs US500 │
│                               to detect synchronous vs regional moves. │
│ 4. Crude Oil Regime Sync:     Monitor WTI vs Brent (spread anomalies)  │
│                               and Oil vs US500 / USD_EW5 macro drivers.│
└────────────────────────────────────────────────────────────────────────┘
```

### 6.1. Playbook 1: Categorized Asset-Group Scanners (`InpShowTitleHeader = true`)

- **Setup:**
  - Instance 1: `InpSymbols = "USTEC,DE40,JP225,NVDA.NAS,XAUUSD"`, `InpBenchmarkSym = "US500"`, `InpShowTitleHeader = true`, `InpTitleText = "Risk Assets vs US500"`, `InpAnchorCorner = CDW_TOP_LEFT`, `InpInstanceID = 1`.
  - Instance 2: `InpSymbols = "ETHUSD,SOLUSD,ADAUSD,SUIUSD"`, `InpBenchmarkSym = "BTCUSD"`, `InpSyncMode = CORR_SYNC_TIME_HOLD`, `InpShowTitleHeader = true`, `InpTitleText = "Altcoins vs BTC"`, `InpAnchorCorner = CDW_TOP_RIGHT`, `InpInstanceID = 2`.
- **Logic:** Separates completely different asset classes and benchmarks onto titled panels on one chart.

### 6.2. Playbook 2: Single-Row Active Chart Widget (`InpMaxSymbols = 1`)

- **Setup:** Set `InpSymbols = ""`, `InpMaxSymbols = 1`, `InpAnchorCorner = CDW_BOTTOM_LEFT`, `InpTableY = 30`.
- **Logic:** Automatically locks to `_Symbol` and updates whenever you switch charts—eliminating the need to maintain a separate correlation widget indicator.

### 6.3. Playbook 3: Portfolio Diversification & Uncorrelated Asset Selection

- **Logic:** When seeking an independent trade that won’t be whipsawed by US equity index macro news, scan vertically for White/Gray rows (`-0.30 < r < +0.30`) and click `_SymBtn_` to jump straight to that chart.

### 6.4. Playbook 4: Global Equity Index Rotation & Decoupling Gate (`US500`, `USTEC`, `DE40`, `JP225`)

- **Setup:** `InpSymbols = "US500,USTEC,DE40,JP225"`, `InpBenchmarkSym = "US500"`, `InpSyncMode = CORR_SYNC_ACTIVE_OVERLAP` (or `CORR_SYNC_COMMON_BRIDGE`).
- **Interpretation:**
  - **High Correlation (`r >= 0.70`, Blue):** `USTEC` (`NDX100`) is moving in tight lock-step with `US500`; pair with `Beta_Alpha_Dashboard_Pro` to check whether `USTEC` offers high-Beta leadership (`Beta >= 1.25` and strong Alpha) before choosing between them.
  - **Regional Decoupling (`-0.30 < r < 0.50`, White/Green):** When `DE40` or `JP225` breaks below `0.50` correlation against `US500` during its local cash session, regional drivers (ECB policy, European PMI, or `USDJPY` / BoJ moves) are dominating—signaling an independent regional setup rather than a passive US-beta copy.

### 6.5. Playbook 5: Crude Oil (`WTI` / `Brent`) Co-Movement & Driver Detection

- **`WTI` (`USOUSD`/`XTIUSD`) vs. `Brent`:** Normally prints `r >= 0.90–0.98` (deep Blue). A sudden drop below `0.80` flags inventory shocks (EIA), regional supply/geopolitical bottlenecks, or **broker monthly CFD rollover date mismatches** between the two contracts.
- **Macro Driver Identification:** Compare `USOUSD`/`XTIUSD` correlation against `US500` vs. `USD_EW5` to identify whether crude oil is currently trading as a global growth/risk-on asset (`r > +0.50` vs `US500`) or as a USD-denominated currency inverse (`r < -0.50` vs `USD_EW5`).

### 6.6. Role of Correlation in the 4-Metric Stack (`Correlation` vs. `Beta` vs. `Alpha` vs. `Lead–Lag`)

| Metric | What It Measures | Time Alignment | Role in Multi-Asset Analysis |
| :--- | :--- | :--- | :--- |
| **Correlation ($r$)** | Linear relationship tightness (`-1` to `+1`) | Simultaneous ($t$ vs $t$) | **Quality gate:** Confirms whether Beta/Alpha regressions reflect genuine coupling ($r^2$) or noise |
| **Beta ($\beta$)** | Sensitivity / volatility-scaled slope ($r \cdot \sigma_Y / \sigma_X$) | Simultaneous ($t$ vs $t$) | **Sizing & leverage:** Quantifies expected `%` move per `1%` move in the benchmark |
| **Alpha ($\alpha$)** | Excess return beyond benchmark Beta ($\bar{Y} - \beta\bar{X}$) | Simultaneous ($t$ vs $t$) | **Leader selection:** Identifies independent strength or weakness |
| **Lead–Lag** | Time-shifted cross-correlation ($\text{Corr}(X_{t-k}, Y_t)$) | Time-shifted ($k >= 1$) | **Temporal precedence:** Tests whether one market moves $k$ bars ahead of another (distinct from 0-lag `r`) |

> **Risk & Testing Disclaimer:** This dashboard scanner renders statistical Pearson correlation telemetry across asynchronous time series strictly for analytical and research purposes. It does not guarantee profitability or risk-free trading. All trading decisions, portfolio allocations, and automated systems guided by these metrics require thorough out-of-sample validation and forward testing; historical backtest results do not guarantee future performance.

---

## 7. Graphical Object Map & Programmatic Control

Because **Correlation Dashboard Pro** is a pure chart interface (`#property indicator_buffers 0`, `#property indicator_plots 0`), telemetry is rendered via raster-shielded flat buttons.

### Deterministic Object Namespace & Z-Order Map

All objects share the instance-isolated prefix:
`CDW_<ChartID>_<EnumToString(CalcTimeframe)>_<BenchmarkSym>_<InstanceID>_`

| Cell Role | Raster Shield (`Z=99`, `OBJ_RECTANGLE_LABEL`) | Foreground Button (`Z=100`, `OBJ_BUTTON`) | Width |
| :--- | :--- | :--- | :---: |
| **Optional Group Title** | `<prefix>S_TitleHeader` | `<prefix>B_TitleHeader` | `total_w` |
| **Header: Symbol** | `<prefix>S_H_Sym` | `<prefix>B_H_Sym` | `InpColSymWidth` |
| **Header: Bench** | `<prefix>S_H_Bench` | `<prefix>B_H_Bench` | `InpColBenchWidth` |
| **Header: Corr** | `<prefix>S_H_Corr` | `<prefix>B_H_Corr` | `InpColCorrWidth` |
| **Row `r`: Switcher** | `<prefix>S__SymBtn_<sym>` | `<prefix>B__SymBtn_<sym>` | `InpColSymWidth` |
| **Row `r`: Bench** | `<prefix>S_Bench_<sym>` | `<prefix>B_Bench_<sym>` | `InpColBenchWidth` |
| **Row `r`: Corr** | `<prefix>S_Corr_<sym>` | `<prefix>B_Corr_<sym>` | `InpColCorrWidth` |

### Programmatic Attachment Snippet (MQL5)

```mql5
//--- Example: Attach a Bottom-Left 1-Row Active Chart Correlation Widget
int dash_handle = iCustom(_Symbol, _Period, "Correlation_Dashboard_Pro",
                          "",                        // InpSymbols (Empty + Max=1 -> Active Chart)
                          1,                         // InpMaxSymbols
                          PERIOD_CURRENT,            // InpTimeframe
                          CORR_DASH_BAR_LIVE,        // InpEvalBar
                          2,                         // InpRefreshSeconds
                          1,                         // InpInstanceID
                          "US500",                   // InpBenchmarkSym
                          20,                        // InpCorrPeriod
                          CORR_SYNC_ACTIVE_OVERLAP,  // InpSyncMode
                          CA_CORR_LOG_RETURNS,       // InpDataMode
                          false                      // InpInvertBench
                          // ... sizing & visual parameters fall back to defaults
                         );

if(dash_handle != INVALID_HANDLE)
   ChartIndicatorAdd(0, 0, dash_handle);
```
