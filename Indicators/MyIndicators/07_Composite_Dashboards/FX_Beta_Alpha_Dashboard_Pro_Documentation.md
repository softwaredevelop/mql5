# FX Beta & Alpha Dashboard Pro (v1.00)

## Institutional Multi-Asset FX Beta & FX Alpha Comparative Scanner

**Enterprise Ultra Edition — Single-Pass EW-USD Benchmark, DirectX Anti-Bleed Shields & 1-Click Chart Switcher for MetaTrader 5*

---

## 1. Executive Summary & Clean-Slate Architecture

**FX Beta & Alpha Dashboard Pro (v1.00)** is a multi-asset comparative FX scanner anchored to the top-left chart corner (`CORNER_LEFT_UPPER`). Building on the visual architecture of **FX Beta & Alpha Widget Pro**, it evaluates an entire watchlist of Forex pairs (defaulting to the 7 majors: `EURUSD`, `GBPUSD`, `AUDUSD`, `NZDUSD`, `USDJPY`, `USDCHF`, `USDCAD`, or any custom/Market Watch symbol list) simultaneously against the **Equal-Weighted 7-Pair G8 USD Index**.

To sustain sub-millisecond scanning performance across 14+ simultaneous chart windows, the dashboard implements a **Single-Pass Benchmark Architecture**: instead of recalculating the 7-pair USD basket separately for every table row, `PrepareUSDBenchmark()` computes the shared USD Index return series **strictly once per render cycle**, and `ComputeSymbolBetaAlpha()` aligns each row symbol via a Two-Pointer timestamp sweep:

```text
┌────────────────────────────────────────────────────────────────────────┐
│           FX BETA & ALPHA DASHBOARD PRO ARCHITECTURAL OVERVIEW         │
├────────────────────────────────────────────────────────────────────────┤
│ 1. Single-Pass EW-USD Engine  • Computes CUSDIndexCalculator once per  │
│    (Zero Basket Redundancy)     cycle across all M dashboard rows      │
├────────────────────────────────────────────────────────────────────────┤
│ 2. Timestamp-Aligned Rows     • Two-Pointer sweep per symbol handles   │
│                                 1-2 min Friday close offsets cleanly   │
├────────────────────────────────────────────────────────────────────────┤
│ 3. 1-Click Chart Switcher     • _SymBtn_<sym> triggers instant         │
│    (OnChartEvent)               ChartSetSymbolPeriod(0, sym, _Period)  │
├────────────────────────────────────────────────────────────────────────┤
│ 4. DirectX Anti-Bleed Shields • OBJ_RECTANGLE_LABEL (Z-Order 99) behind│
│                                 every BORDER_FLAT OBJ_BUTTON (Z=100)   │
├────────────────────────────────────────────────────────────────────────┤
│ 5. 250 ms Throttle & Isolation• Multi-instance FAD_<ChartID> namespace │
│                               • Safe 250 ms DirectX redraw throttling  │
└────────────────────────────────────────────────────────────────────────┘
```

---

## 2. Mathematical Foundations: Single-Pass Benchmark & Multi-Symbol Alignment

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

### 2.1. Shared Time Axis & Exact Timestamp Alignment

In each render cycle, `PrepareUSDBenchmark()` verifies readiness across all 7 USD basket pairs, acquires `g_lookback_bars` timestamps on `g_calc_timeframe`, runs `CUSDIndexCalculator` once, and extracts the stationary benchmark log-returns:

$$X_t = \ln\left(\frac{I_t}{I_{t-1}}\right)$$

For each dashboard symbol $s$, `ComputeSymbolBetaAlpha()` fetches `g_bench_count + 40` bars via a single `CopyRates()`, maps closes onto `g_bench_time[]` using a monotonic Two-Pointer sweep, and computes raw symbol log-returns $Y_t = \ln(P_{s,t} / P_{s,t-1})$.

### 2.2. Dual-Metric Evaluation at `eval_idx`

Depending on `InpEvalBar`, evaluation occurs at `eval_idx = g_bench_count - 1` (`DASH_BAR_LIVE`) or `g_bench_count - 2` (`DASH_BAR_CLOSED`):

1. **FX Beta (`InpBetaPeriod = N_b`):**
   $$\beta_{s} = \left(\frac{\sum (X_j - \bar{X})(Y_j - \bar{Y})}{\sum (X_j - \bar{X})^2}\right) \cdot \text{BetaSign}_s$$
   where `FX_ORIENT_ALIGNED` flips USD-Quote pairs (`-1.0`) so normal USD linkage reads positive across all rows, while `FX_ORIENT_RAW` uses `+1.0`.

2. **FX Alpha (`InpAlphaPeriod = N_a`):**
   $$\alpha_{\text{bar}, s} = \left(\bar{Y} - \beta_{\text{raw}, s} \bar{X}\right) \cdot \text{AlphaSign}_s$$
   where `ALPHA_DIR_CHART` uses `+1.0` (chart Long/Short edge) and `ALPHA_DIR_VS_USD` flips USD-Base pairs (`-1.0`) to measure uniform non-USD currency strength against USD. Output is formatted according to `InpScaleMode` (`Cum%`, `bps/bar`, or noise-normalized `t-Stat`).

---

## 3. Thermal Palette & Configuration Matrices

### 3.1. 5-Zone Thermal Dashboard Cell Matrix

Both `RenderBetaCell()` and `RenderAlphaCell()` map values into a symmetric 5-zone color palette:

| Zone | Beta Condition | Alpha Condition | Background Color | Text Color | Interpretation |
| :---: | :--- | :--- | :---: | :---: | :--- |
| **Strong Positive** | $\beta \ge +L_{\text{high}}$ | $\alpha \ge +A_{\text{high}}$ | `clrDodgerBlue` | `clrWhite` | High-Beta Leader / Strong Positive Alpha |
| **Moderate Positive** | $+L_{\text{low}} \le \beta < +L_{\text{high}}$ | $+A_{\text{low}} \le \alpha < +A_{\text{high}}$ | `clrMediumSeaGreen` | `clrWhite` | Normal Positive Beta / Moderate Positive Alpha |
| **Neutral / Noise** | $-L_{\text{low}} < \beta < +L_{\text{low}}$ | $-A_{\text{low}} < \alpha < +A_{\text{low}}$ | `clrWhite` | `clrDarkGray` | Decoupled Beta / Benchmark-Pure Noise |
| **Moderate Negative** | $-L_{\text{high}} < \beta \le -L_{\text{low}}$ | $-A_{\text{high}} < \alpha \le -A_{\text{low}}$ | `clrCoral` | `clrWhite` | Moderate Inverse Beta / Moderate Negative Alpha |
| **Strong Negative** | $\beta \le -L_{\text{high}}$ | $\alpha \le -A_{\text{high}}$ | `clrCrimson` | `clrWhite` | Strong Inverse Beta / Strong Negative Alpha |
| **Synchronizing** | `EMPTY_VALUE` | `EMPTY_VALUE` | `clrWhite` | `clrSilver` | Displays `"Sync..."` while symbol history loads |

*(Active chart symbol buttons are highlighted using `InpActiveSymBG` (`clrSteelBlue`) and `InpActiveSymText` (`clrWhite`); inactive rows use `InpSymBG` (`clrLightGray`) and `InpSymText` (`clrBlack`).)*

### 3.2. Dashboard Operation Modes

| Setting | Mode | Behavior & Operational Role |
| :--- | :--- | :--- |
| `InpSymbols` | Non-empty CSV list | Scans the specified comma-separated symbols with automatic `Prefix`/`Suffix` affixing. |
| `InpSymbols` | Empty string (`""`) | Automatically populates rows from active MT5 Market Watch symbols up to `InpMaxSymbols`. |
| `InpEvalBar` | `DASH_BAR_LIVE` | Displays real-time forming candle metrics across all rows (header: `Symbol (TF)`). |
| `InpEvalBar` | `DASH_BAR_CLOSED` | Displays last finalized closed candle metrics across all rows (header: `Symbol (TF) [C]`). |

---

## 4. Synchronization, Throttling & 1-Click Switching Protocol

1. **Affix-Safe Symbol Resolution (`ApplyAffixes` & `ParseSymbols`):** Automatically prepends `InpSymbolPrefix` and appends `InpSymbolSuffix` only if not already present, verifies `SYMBOL_EXIST`, enables Market Watch selection via `SymbolSelect(sym, true)`, and gracefully skips missing broker symbols with a Journal notice.
2. **250 ms DirectX Throttling & Reentrancy Guard:** `OnCalculate()` throttles `RenderDashboard()` to at most once every `250 ms` using `GetTickCount64()`, while `g_updating` prevents reentrant redraw overlap. `OnTimer()` ensures continuous background synchronization during broker downloads or off-hours.
3. **1-Click Chart Switching (`OnChartEvent`):** Clicking any symbol button (`_SymBtn_<sym>`) resets the button pressed state immediately and invokes `ChartSetSymbolPeriod(0, symbol, _Period)`, transferring the chart to the chosen pair while preserving the current timeframe.
4. **Clean Exit & Multi-Instance Isolation:** `OnDeinit()` kills the timer and runs `ObjectsDeleteAll(0, g_prefix); ChartRedraw(0);`, removing strictly the objects belonging to that `ChartID / Timeframe / InstanceID` dashboard.

---

## 5. Parameters Reference

### === Asset Selection & Timeframe Settings ===

- **`InpSymbols`** (*default: `"EURUSD,GBPUSD,AUDUSD,NZDUSD,USDJPY,USDCHF,USDCAD"`*): Comma-separated target symbols; leave empty to scan Market Watch.
- **`InpMaxSymbols`** (*default: `15`*): Maximum number of asset rows rendered (minimum: `1`).
- **`InpTimeframe`** (*default: `PERIOD_CURRENT`*): Evaluation timeframe (`PERIOD_CURRENT` or any specific timeframe `PERIOD_M1` through `PERIOD_MN1`).
- **`InpEvalBar`** (*default: `DASH_BAR_LIVE`*): Selects `DASH_BAR_LIVE` or `DASH_BAR_CLOSED`.
- **`InpRefreshSeconds`** (*default: `2`*): Background `OnTimer` refresh interval in seconds (minimum: `1`).
- **`InpInstanceID`** (*default: `1`*): Unique integer identifier allowing multiple dashboards (e.g., `M15` and `H4`) on the same chart.

### === FX Beta Settings ===

- **`InpBetaPeriod`** (*default: `20`*): Rolling Beta lookback window (minimum: `3`).
- **`InpOrientMode`** (*default: `FX_ORIENT_ALIGNED`*): Selects `FX_ORIENT_ALIGNED` or `FX_ORIENT_RAW`.
- **`InpHighBetaLvl`** (*default: `1.00`*): High-Beta threshold.
- **`InpLowBetaLvl`** (*default: `0.25`*): Neutral/decoupled Beta threshold (`0.0 <= Low < High`).

### === FX Alpha Settings ===

- **`InpAlphaPeriod`** (*default: `20`*): Rolling Alpha lookback window (minimum: `4`).
- **`InpDirMode`** (*default: `ALPHA_DIR_CHART`*): Selects `ALPHA_DIR_CHART` or `ALPHA_DIR_VS_USD`.
- **`InpScaleMode`** (*default: `ALPHA_SCALE_CUM_PCT`*): Selects `ALPHA_SCALE_CUM_PCT`, `ALPHA_SCALE_BPS_BAR`, or `ALPHA_SCALE_TSTAT_IR`.
- **`InpHighAlphaLvl`** (*default: `0.25`*): Strong Alpha threshold (use `2.00` for `tStat`).
- **`InpLowAlphaLvl`** (*default: `0.05`*): Noise dead-zone threshold (use `0.50` for `tStat`).

### === Forex Basket Symbols (7-Pair Equal-Weighted USD) ===

- **`InpSymbolPrefix`** / **`InpSymbolSuffix`**: Broker affixes applied cleanly to both basket and target symbols.
- **`InpSymEURUSD` .. `InpSymUSDCAD`**: Base names for the 7 major USD basket pairs.

### === Dashboard Placement & Visuals (Pixels) ===

- **`InpTableX`** (*default: `20`*) / **`InpTableY`** (*default: `50`*): Top-left pixel offset (`CORNER_LEFT_UPPER`, rows expand downward).
- **`InpFontSize`** (*default: `9`*): `Trebuchet MS` font size.
- **`InpHeaderBG`**, **`InpHeaderText`**, **`InpActiveSymBG`**, **`InpActiveSymText`**, **`InpSymBG`**, **`InpSymText`**, **`InpColorNeutralBG`**, **`InpColorNeutralTx`**, **`InpColorPosNorm`**, **`InpColorPosHigh`**, **`InpColorNegNorm`**, **`InpColorNegHigh`**: Complete color customization for headers, active/inactive symbol buttons, and 5-zone metric cells.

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
│ 3. Safe-Haven Radar:             Spot USDJPY/USDCHF flipping negative  │
│                                  Beta while commodity FX stays positive.│
│ 4. Multi-Horizon Side-by-Side:   Run Instance 1 (M15, X=20) beside     │
│                                  Instance 2 (H4, X=350) for MTF matrix.│
└────────────────────────────────────────────────────────────────────────┘
```

### 6.1. Playbook 1: Instant USD-Factor Leader Selection

- **Setup:** `InpOrientMode = FX_ORIENT_ALIGNED`, `InpDirMode = ALPHA_DIR_CHART`, `InpScaleMode = ALPHA_SCALE_TSTAT_IR` (`High = 2.0`, `Low = 0.5`).
- **Logic:** When the US Dollar enters a directional session trend, scan the dashboard vertically. Click the `_SymBtn_` displaying the highest Beta (`clrDodgerBlue`, `>= 1.00`) paired with aligned positive/negative Alpha (`>= +2.0` or `<= -2.0` confirming supportive non-USD flow) to immediately jump to the highest-conviction chart.

### 6.2. Playbook 2: Cross-Currency Pair Discovery (`ALPHA_DIR_VS_USD`)

- **Setup:** Set `InpDirMode = ALPHA_DIR_VS_USD`, `InpScaleMode = ALPHA_SCALE_CUM_PCT`.
- **Logic:** Because every row now measures the non-USD currency’s excess return against USD, the dashboard ranks `EUR`, `GBP`, `AUD`, `NZD`, `JPY`, `CHF`, and `CAD` simultaneously. Pair the strongest green/blue row (`+Alpha`) against the weakest coral/crimson row (`-Alpha`) to synthesize a high-probability cross trade (e.g., `GBPJPY` or `AUDCAD`).

### 6.3. Playbook 3: Dual-Timeframe Matrix Workspace

- **Setup:** Attach Instance 1 (`InpTimeframe = PERIOD_M15`, `InpTableX = 20`, `InpInstanceID = 1`) and Instance 2 (`InpTimeframe = PERIOD_H4`, `InpTableX = 350`, `InpInstanceID = 2`) on the same anchor chart.
- **Logic:** Provides a simultaneous tactical + strategic FX factor matrix across all 7 majors without cluttering individual trading charts.

> **Risk & Testing Disclaimer:** This dashboard scanner renders statistical regression metrics strictly for analytical and research purposes. It does not guarantee profitability or risk-free trading. All trading decisions, pair selections, and automated systems guided by these metrics require thorough out-of-sample validation and forward testing; historical backtest results do not guarantee future performance.

---

## 7. Graphical Object Map & Programmatic Control

Because **FX Beta & Alpha Dashboard Pro** is a pure chart interface (`#property indicator_buffers 0`, `#property indicator_plots 0`), telemetry is rendered exclusively via raster-shielded flat buttons.

### Deterministic Object Namespace & Z-Order Map

All objects share the instance-isolated prefix:
`FAD_<ChartID>_<EnumToString(CalcTimeframe)>_<InstanceID>_`

| Cell Role | Raster Shield (`Z=99`, `OBJ_RECTANGLE_LABEL`) | Foreground Button (`Z=100`, `OBJ_BUTTON`) | Coordinates `(X, Y, W, H)` |
| :--- | :--- | :--- | :--- |
| **Header: Symbol** | `<prefix>S_H_Sym` | `<prefix>B_H_Sym` | `(X, Y, 110, 22)` |
| **Header: FX Beta** | `<prefix>S_H_Beta` | `<prefix>B_H_Beta` | `(X + 112, Y, 90, 22)` |
| **Header: FX Alpha** | `<prefix>S_H_Alpha` | `<prefix>B_H_Alpha` | `(X + 204, Y, 110, 22)` |
| **Row `r`: Switcher** | `<prefix>S__SymBtn_<sym>` | `<prefix>B__SymBtn_<sym>` | `(X, Y + 24 + 24*r, 110, 22)` |
| **Row `r`: FX Beta** | `<prefix>S_Beta_<sym>` | `<prefix>B_Beta_<sym>` | `(X + 112, Y + 24 + 24*r, 90, 22)` |
| **Row `r`: FX Alpha** | `<prefix>S_Alpha_<sym>` | `<prefix>B_Alpha_<sym>` | `(X + 204, Y + 24 + 24*r, 110, 22)` |

### Programmatic Attachment Snippet (MQL5)

```mql5
//--- Example: Attach FX Beta & Alpha Dashboard Pro to the active chart window
int dash_handle = iCustom(_Symbol, _Period, "FX_Beta_Alpha_Dashboard_Pro",
                          "EURUSD,GBPUSD,AUDUSD,NZDUSD,USDJPY,USDCHF,USDCAD", // InpSymbols
                          15,                       // InpMaxSymbols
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
                          // ... basket & visual parameters fall back to defaults
                         );

if(dash_handle != INVALID_HANDLE)
   ChartIndicatorAdd(0, 0, dash_handle);
```
