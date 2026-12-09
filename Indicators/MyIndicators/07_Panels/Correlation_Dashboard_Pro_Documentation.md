# Correlation Dashboard Pro (v1.10)

## Institutional Multi-Asset Cross-Asset Pearson Correlation Scanner

**Enterprise Ultra Edition — Single-Pass Benchmark, Overlap/Bridge/Hold Sync & 1-Click Chart Switcher for MetaTrader 5*

---

## 1. Executive Summary & Clean-Slate Architecture

**Correlation Dashboard Pro (v1.10)** is the multi-asset tabularized companion to **Correlation Widget Pro**, anchored to the top-left chart corner (`CORNER_LEFT_UPPER`). Presenting a clean 3-column layout (`Symbol (TF) | Bench (Sync) | Corr (Period Data)`), it scans an entire watchlist of heterogeneous instruments (`US500`, `USTEC`, `DE40`, `NVDA`, `SAP`, `XAUUSD`, `VIX`, `BTCUSD`, FX pairs) simultaneously against any user-selected benchmark (`InpBenchmarkSym`).

To guarantee fast, lag-free scanning across asynchronous trading schedules without zero-padding bias, `PrepareBenchmarkHistory()` acquires the shared benchmark history **strictly once per render cycle**, and `ComputeSymbolCorrelation()` aligns each target symbol individually using `Overlap`, `Bridge`, or `Time-Hold` session gating:

```text
┌────────────────────────────────────────────────────────────────────────┐
│            CORRELATION DASHBOARD PRO ARCHITECTURAL OVERVIEW            │
├────────────────────────────────────────────────────────────────────────┤
│ 1. Single-Pass Benchmark      • Fetches InpBenchmarkSym once per cycle │
│    (Extended 6x Lookback)       covering 24h vs 6.5h cash equities     │
├────────────────────────────────────────────────────────────────────────┤
│ 2. 3-Mode Session Sync        • CORR_SYNC_ACTIVE_OVERLAP (No-Gap Pure) │
│    (Per-Row Alignment)        • CORR_SYNC_COMMON_BRIDGE / TIME_HOLD    │
├────────────────────────────────────────────────────────────────────────┤
│ 3. 1-Click Chart Switcher     • _SymBtn_<sym> triggers instant         │
│    (OnChartEvent)               ChartSetSymbolPeriod(0, sym, _Period)  │
├────────────────────────────────────────────────────────────────────────┤
│ 4. DirectX Anti-Bleed Shields • OBJ_RECTANGLE_LABEL (Z-Order 99) behind│
│                                 every BORDER_FLAT OBJ_BUTTON (Z=100)   │
├────────────────────────────────────────────────────────────────────────┤
│ 5. 250 ms Throttle & Isolation• Multi-instance CDW_<ChartID>_<TF>_     │
│                                 <Bench>_<InstanceID>_ namespace        │
└────────────────────────────────────────────────────────────────────────┘
```

---

## 2. Mathematical Foundations: Single-Pass Benchmark & Async Row Correlation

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

### 2.1. Shared Benchmark & Active Session Gate

In each render cycle, `PrepareBenchmarkHistory()` verifies benchmark readiness and pulls up to `MathMax(InpCorrPeriod * 6 + 100, 600)` candles for `InpBenchmarkSym`. For each target row symbol $s$, `ComputeSymbolCorrelation()` fetches `MathMax(InpCorrPeriod * 3 + 60, 250)` target bars, evaluates up to `eval_end` (`sym_copied - 1` for `LIVE`, `sym_copied - 2` for `CLOSED`), and gates each timestamp $t$ via:

$$\text{bench\_active} = \left(t \ge b_{\text{time}} \;\land\; (t - b_{\text{time}}) < \text{tf\_sec}\right)$$

- **`CORR_SYNC_ACTIVE_OVERLAP` (Default):** In `CA_CORR_LOG_RETURNS` mode, records return pairs strictly when `bench_active == true` and $\Delta t \le \text{max\_gap\_sec}$ (`1.5 * tf_sec` intraday; unconstrained on `D1+`). In `CA_CORR_RAW_PRICE` mode, records prices strictly on active bars. Closed-market stocks retain their final active session reading cleanly.
- **`CORR_SYNC_COMMON_BRIDGE`:** Records equal-span bridge returns from the previous common active point across overnight closures.
- **`CORR_SYNC_TIME_HOLD`:** Records every chart bar, holding the prior benchmark price during closed gaps (`D1` charts and 24/7 or 23/5 watchlists).

### 2.2. Clamped Two-Pass Pearson Correlation

From the latest $N = \text{InpCorrPeriod}$ paired observations (`g_obs_x[]`, `g_obs_y[]`), multiplied by `-1.0` on $X$ when `InpInvertBench = true`:

$$r_s = \max\left(-1.0,\; \min\left(+1.0,\; \frac{S_{xy, s}}{\sqrt{S_{xx, s} \cdot S_{yy, s}}}\right)\right)$$

Whenever $S_{xx, s} \le 1.0 \times 10^{-16}$ or $S_{yy, s} \le 1.0 \times 10^{-16}$, division is skipped and `EMPTY_VALUE` (`"Sync..."`) is displayed cleanly.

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

*(Active chart symbol buttons are highlighted using `InpActiveSymBG` (`clrSteelBlue`) and `InpActiveSymText` (`clrWhite`); inactive symbol and benchmark cells use `InpSymBG` (`clrLightGray`) and `InpSymText` (`clrBlack`).)*

### 3.2. Watchlist, Sync & Data Modes

| Setting | Mode | Operational Behavior |
| :--- | :--- | :--- |
| `InpSymbols` | Empty string (`""`) | Automatically populates rows from active MT5 Market Watch symbols up to `InpMaxSymbols`. |
| `InpSymbols` | Non-empty CSV list | Scans the specified comma-separated symbols (`"USTEC,DE40,NVDA,SAP,BTCUSD,VIX"`). |
| `InpSyncMode` | `CORR_SYNC_ACTIVE_OVERLAP` | Intraday pure overlap excluding overnight gaps (header shows `Bench (Overlap)`). |
| `InpSyncMode` | `CORR_SYNC_COMMON_BRIDGE` | Equal-span bridge returns across closed hours (header shows `Bench (Bridge)`). |
| `InpSyncMode` | `CORR_SYNC_TIME_HOLD` | Standard hold for `D1` charts and 24/7 or 23/5 watchlists (header shows `Bench (Hold)`). |
| `InpDataMode` | `CA_CORR_LOG_RETURNS` / `RAW_PRICE` | Computes correlation on log-returns (`Ret`) or active closing prices (`Price`). |
| `InpEvalBar` | `CORR_DASH_BAR_LIVE` / `CLOSED` | Evaluates live forming candle vs last finalized closed candle (`[C]` tag). |

---

## 4. Synchronization, Throttling & 1-Click Switching Protocol

1. **Dynamic Watchlist Discovery (`ParseSymbols`):** When `InpSymbols` is left empty, reads `SymbolsTotal(true)` directly so broker-specific suffixes require zero manual configuration. When a CSV list is supplied, missing symbols are skipped gracefully with a Journal notice.
2. **250 ms DirectX Throttling & Reentrancy Guard:** `OnCalculate()` throttles `RenderDashboard()` to at most once every `250 ms` via `GetTickCount64()`, while `g_updating` prevents reentrant overlap. `OnTimer()` ensures continuous synchronization across off-hours and asynchronous broker downloads.
3. **1-Click Chart Switching (`OnChartEvent`):** Clicking any symbol button (`_SymBtn_<sym>`) resets button state immediately and calls `ChartSetSymbolPeriod(0, symbol, _Period)`, switching the chart while preserving the active timeframe.
4. **Clean Exit & Multi-Instance Isolation:** `OnDeinit()` kills the timer and runs `ObjectsDeleteAll(0, g_prefix); ChartRedraw(0);`, removing strictly the objects belonging to that `ChartID / Timeframe / Benchmark / InstanceID` dashboard.

---

## 5. Parameters Reference

### === Asset Selection & Timeframe Settings ===

- **`InpSymbols`** (*default: `""`*): Comma-separated target symbols; leave empty to scan MT5 Market Watch automatically.
- **`InpMaxSymbols`** (*default: `15`*): Maximum number of asset rows rendered (minimum: `1`).
- **`InpTimeframe`** (*default: `PERIOD_CURRENT`*): Evaluation timeframe (`PERIOD_CURRENT` or higher HTF `PERIOD_M1` through `PERIOD_MN1`).
- **`InpEvalBar`** (*default: `CORR_DASH_BAR_LIVE`*): Selects `CORR_DASH_BAR_LIVE` or `CORR_DASH_BAR_CLOSED`.
- **`InpRefreshSeconds`** (*default: `2`*): Background `OnTimer` refresh interval in seconds (minimum: `1`).
- **`InpInstanceID`** (*default: `1`*): Unique integer identifier allowing multiple dashboards (e.g., `M15` and `D1`, or `US500` and `BTCUSD`) side-by-side.

### === Benchmark & Correlation Settings ===

- **`InpBenchmarkSym`** (*default: `"US500"`*): Any valid broker symbol used as benchmark (e.g., `"US500"`, `"USTEC"`, `"VIX"`, `"BTCUSD"`).
- **`InpCorrPeriod`** (*default: `20`*): Rolling observation window (minimum: `3`).
- **`InpSyncMode`** (*default: `CORR_SYNC_ACTIVE_OVERLAP`*): Selects `CORR_SYNC_ACTIVE_OVERLAP`, `CORR_SYNC_COMMON_BRIDGE`, or `CORR_SYNC_TIME_HOLD`.
- **`InpDataMode`** (*default: `CA_CORR_LOG_RETURNS`*): Selects `CA_CORR_LOG_RETURNS` or `CA_CORR_RAW_PRICE`.
- **`InpInvertBench`** (*default: `false`*): Multiplies benchmark series by `-1.0` (`(Inv)` label appended in Bench column).

### === Thresholds, Placement & Visuals (Pixels) ===

- **`InpStrongLevel`** (*default: `0.70`*) / **`InpWeakLevel`** (*default: `0.30`*): Correlation zone thresholds (`0.0 <= Weak <= Strong <= 1.0`).
- **`InpTableX`** (*default: `20`*) / **`InpTableY`** (*default: `50`*): Top-left pixel offset (`CORNER_LEFT_UPPER`, rows expand downward).
- **`InpFontSize`** (*default: `9`*): `Trebuchet MS` font size.
- **`InpHeaderBG`**, **`InpHeaderText`**, **`InpActiveSymBG`**, **`InpActiveSymText`**, **`InpSymBG`**, **`InpSymText`**, **`InpColorNeutralBG`**, **`InpColorNeutralTx`**, **`InpColorPosNorm`**, **`InpColorPosStrong`**, **`InpColorNegNorm`**, **`InpColorNegHigh`**: Complete color customization for headers, active/inactive symbol buttons, benchmark cells, and 5-zone correlation cells.

---

## 6. Quantitative Trading Playbooks

```text
┌────────────────────────────────────────────────────────────────────────┐
│                  CORRELATION DASHBOARD PRO PLAYBOOKS                   │
├────────────────────────────────────────────────────────────────────────┤
│ 1. Risk-On / Risk-Off Radar: Scan indices, AUDUSD, XAUUSD & VIX vs     │
│                              US500 to verify unified macro regime.     │
│ 2. Concentration Avoidance:  Avoid stacking positions across Blue rows │
│                              (|r| >= 0.70) carrying identical risk.    │
│ 3. Uncorrelated Hunting:     Click White/Gray rows (-0.30 < r < +0.30) │
│                              to find independent diversification plays.│
│ 4. Side-by-Side Timeframes:  Attach M15 (X=20, ID=1) beside D1 (X=380, │
│                              ID=2) to compare intraday vs daily sync.  │
└────────────────────────────────────────────────────────────────────────┘
```

### 6.1. Playbook 1: Macro Risk-On / Risk-Off Regime Scanner

- **Setup:** Attach on `USTEC` or `US500` with Market Watch symbols (`US500, USTEC, DE40, AUDUSD, USDJPY, XAUUSD, VIX, BTCUSD`), `InpBenchmarkSym = "US500"`, `InpSyncMode = CORR_SYNC_ACTIVE_OVERLAP`.
- **Logic:** Instantly inspect whether risk assets (`USTEC`, `DE40`, `AUDUSD`, `ETHUSD`) are moving in tight positive lockstep (`clrDodgerBlue` `>= +0.70`) while `VIX` prints strong negative mirror correlation (`clrCrimson` `<= -0.70`).

### 6.2. Playbook 2: Portfolio Diversification & Uncorrelated Asset Selection

- **Logic:** When seeking an independent trade that won’t be whipsawed by an upcoming US equity index news release, scan vertically for White/Gray rows (`-0.30 < r < +0.30`) and click `_SymBtn_` to jump straight to that chart.

### 6.3. Playbook 3: Side-by-Side Intraday vs. Daily Comparison

- **Setup:** Attach Instance 1 (`InpTimeframe = PERIOD_M15`, `InpTableX = 20`, `InpInstanceID = 1`) and Instance 2 (`InpTimeframe = PERIOD_D1`, `InpSyncMode = CORR_SYNC_TIME_HOLD`, `InpTableX = 375`, `InpInstanceID = 2`) on the same anchor chart.
- **Logic:** Cleanly separates tactical intraday correlation from structural daily correlation without crowding a single table.

> **Risk & Testing Disclaimer:** This dashboard scanner renders statistical Pearson correlation telemetry across asynchronous time series strictly for analytical and research purposes. It does not guarantee profitability or risk-free trading. All trading decisions, portfolio allocations, and automated systems guided by these metrics require thorough out-of-sample validation and forward testing; historical backtest results do not guarantee future performance.

---

## 7. Graphical Object Map & Programmatic Control

Because **Correlation Dashboard Pro** is a pure chart interface (`#property indicator_buffers 0`, `#property indicator_plots 0`), telemetry is rendered via raster-shielded flat buttons.

### Deterministic Object Namespace & Z-Order Map

All objects share the instance-isolated prefix:
`CDW_<ChartID>_<EnumToString(CalcTimeframe)>_<BenchmarkSym>_<InstanceID>_`

| Cell Role | Raster Shield (`Z=99`, `OBJ_RECTANGLE_LABEL`) | Foreground Button (`Z=100`, `OBJ_BUTTON`) | Coordinates `(X, Y, W, H)` |
| :--- | :--- | :--- | :--- |
| **Header: Symbol** | `<prefix>S_H_Sym` | `<prefix>B_H_Sym` | `(X, Y, 110, 22)` |
| **Header: Bench** | `<prefix>S_H_Bench` | `<prefix>B_H_Bench` | `(X + 112, Y, 120, 22)` |
| **Header: Corr** | `<prefix>S_H_Corr` | `<prefix>B_H_Corr` | `(X + 234, Y, 105, 22)` |
| **Row `r`: Switcher** | `<prefix>S__SymBtn_<sym>` | `<prefix>B__SymBtn_<sym>` | `(X, Y + 24 + 24*r, 110, 22)` |
| **Row `r`: Bench** | `<prefix>S_Bench_<sym>` | `<prefix>B_Bench_<sym>` | `(X + 112, Y + 24 + 24*r, 120, 22)` |
| **Row `r`: Corr** | `<prefix>S_Corr_<sym>` | `<prefix>B_Corr_<sym>` | `(X + 234, Y + 24 + 24*r, 105, 22)` |

### Programmatic Attachment Snippet (MQL5)

```mql5
//--- Example: Attach Correlation Dashboard Pro to the active chart window
int dash_handle = iCustom(_Symbol, _Period, "Correlation_Dashboard_Pro",
                          "",                        // InpSymbols (Empty = Market Watch)
                          15,                        // InpMaxSymbols
                          PERIOD_CURRENT,            // InpTimeframe
                          CORR_DASH_BAR_LIVE,        // InpEvalBar
                          2,                         // InpRefreshSeconds
                          1,                         // InpInstanceID
                          "US500",                   // InpBenchmarkSym
                          20,                        // InpCorrPeriod
                          CORR_SYNC_ACTIVE_OVERLAP,  // InpSyncMode
                          CA_CORR_LOG_RETURNS,       // InpDataMode
                          false                      // InpInvertBench
                          // ... visual parameters fall back to defaults
                         );

if(dash_handle != INVALID_HANDLE)
   ChartIndicatorAdd(0, 0, dash_handle);
```
