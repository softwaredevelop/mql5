# Beta & Alpha Dashboard Pro (v1.00)

## Institutional Multi-Asset Cross-Asset Beta & Alpha Comparative Scanner

**Enterprise Ultra Edition — Single-Pass Benchmark, Overlap/Bridge/Hold Sync & 1-Click Chart Switcher for MetaTrader 5*

---

## 1. Executive Summary & Clean-Slate Architecture

**Beta & Alpha Dashboard Pro (v1.00)** is the multi-asset comparative factor scanner of the Professional MQL5 Suite, anchored to the top-left chart corner (`CORNER_LEFT_UPPER`). Built for heterogeneous portfolios combining US/European equities (`NVDA`, `SAP`), equity indices (`US500`, `USTEC`, `DE40`), volatility gauges (`VIX`), commodities (`XAUUSD`), and 24/7 crypto (`BTCUSD`, `ETHUSD`), it evaluates an entire watchlist simultaneously against any user-selected benchmark (`InpBenchmarkSym`).

To maintain sub-millisecond performance without cross-session bias, the scanner implements a **Single-Pass Benchmark + Per-Row Observation Sync Architecture**: `PrepareBenchmarkHistory()` acquires the shared benchmark history strictly once per render cycle, and `ComputeSymbolBetaAlpha()` aligns each watchlist row individually using `Overlap`, `Bridge`, or `Time-Hold` session gating:

```text
┌────────────────────────────────────────────────────────────────────────┐
│            BETA & ALPHA DASHBOARD PRO ARCHITECTURAL OVERVIEW           │
├────────────────────────────────────────────────────────────────────────┤
│ 1. Single-Pass Benchmark      • Fetches InpBenchmarkSym once per cycle │
│    (Extended 6x Lookback)       covering 24h vs 6.5h cash equities     │
├────────────────────────────────────────────────────────────────────────┤
│ 2. 3-Mode Session Sync        • BETA_SYNC_ACTIVE_OVERLAP (No-Gap Pure) │
│    (Per-Row Alignment)        • BETA_SYNC_COMMON_BRIDGE / TIME_HOLD    │
├────────────────────────────────────────────────────────────────────────┤
│ 3. 1-Click Chart Switcher     • _SymBtn_<sym> triggers instant         │
│    (OnChartEvent)               ChartSetSymbolPeriod(0, sym, _Period)  │
├────────────────────────────────────────────────────────────────────────┤
│ 4. DirectX Anti-Bleed Shields • OBJ_RECTANGLE_LABEL (Z-Order 99) behind│
│                                 every BORDER_FLAT OBJ_BUTTON (Z=100)   │
├────────────────────────────────────────────────────────────────────────┤
│ 5. 250 ms Throttle & Isolation• Multi-instance CAD_<ChartID>_<Bench>   │
│                               • Safe 250 ms DirectX redraw throttling  │
└────────────────────────────────────────────────────────────────────────┘
```

---

## 2. Mathematical Foundations: Single-Pass Benchmark & Async Row Alignment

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

### 2.1. Shared Benchmark & Active Session Gate

In each render cycle, `PrepareBenchmarkHistory()` verifies benchmark readiness and pulls up to `MathMax(max_p * 6 + 100, 600)` candles for `InpBenchmarkSym`. For each target row symbol $s$, `ComputeSymbolBetaAlpha()` fetches `MathMax(max_p * 3 + 60, 250)` target bars, evaluates up to `eval_end` (`sym_copied - 1` for `LIVE`, `sym_copied - 2` for `CLOSED`), and gates each timestamp $t$ via:

$$\text{bench\_active} = \left(t \ge b_{\text{time}} \;\land\; (t - b_{\text{time}}) < \text{tf\_sec}\right)$$

- **`BETA_SYNC_ACTIVE_OVERLAP` (Default):** Records log-return pairs strictly when `bench_active == true` and $\Delta t \le \text{max\_gap\_sec}$ (`1.5 * tf_sec` intraday; unconstrained on `D1+`). If a European stock (`SAP`) is already closed at night, its row cleanly retains its final active session Beta and Alpha rather than resetting to `0.0`.
- **`BETA_SYNC_COMMON_BRIDGE`:** Records equal-span bridge returns from the previous common active point across overnight closures.
- **`BETA_SYNC_TIME_HOLD`:** Records every chart bar, holding the prior benchmark price during closed gaps (`D1` charts and 24/7 or 23/5 instruments).

### 2.2. Exact Two-Pass Row Metrics

From the resulting valid observation stream (`g_obs_x[]`, `g_obs_y[]`):

1. **Cross-Asset Beta (over latest $N_b = \text{InpBetaPeriod}$):**
   $$\beta_s = \left(\frac{\sum (X_j - \bar{X})(Y_j - \bar{Y})}{\sum (X_j - \bar{X})^2}\right) \cdot (\text{InpInvertBench} \;?\; -1.0 : +1.0)$$
2. **Cross-Asset Alpha (over latest $N_a = \text{InpAlphaPeriod} \ge 4$):**
   $$\alpha_{\text{obs}, s} = \bar{Y} - \beta_{\text{raw}, s} \bar{X}$$
   Formatted as `CA_ALPHA_CUM_PCT` ($100 \cdot N_a \cdot \alpha_{\text{obs}, s}$), `CA_ALPHA_BPS_BAR` ($10000 \cdot \alpha_{\text{obs}, s}$), or `CA_ALPHA_TSTAT_IR` ($\alpha_{\text{obs}, s}\sqrt{N_a} / \sigma_{\varepsilon, s}$).

---

## 3. Thermal Palette & Configuration Matrices

### 3.1. 5-Zone Thermal Dashboard Cell Matrix

Both `RenderBetaCell()` and `RenderAlphaCell()` map values into a symmetric 5-zone color palette:

| Zone | Beta Condition | Alpha Condition | Background Color | Text Color | Interpretation |
| :---: | :--- | :--- | :---: | :---: | :--- |
| **Strong Positive** | $\beta \ge +L_{\text{high}}$ | $\alpha \ge +A_{\text{high}}$ | `clrDodgerBlue` | `clrWhite` | High-Beta Leader / Strong Positive Alpha |
| **Moderate Positive** | $+L_{\text{low}} \le \beta < +L_{\text{high}}$ | $+A_{\text{low}} \le \alpha < +A_{\text{high}}$ | `clrMediumSeaGreen` | `clrWhite` | Defensive Beta / Moderate Positive Alpha |
| **Neutral / Noise** | $-L_{\text{low}} < \beta < +L_{\text{low}}$ | $-A_{\text{low}} < \alpha < +A_{\text{low}}$ | `clrWhite` | `clrDarkGray` | Decoupled Beta / Benchmark-Pure Noise |
| **Moderate Negative** | $-L_{\text{high}} < \beta \le -L_{\text{low}}$ | $-A_{\text{high}} < \alpha \le -A_{\text{low}}$ | `clrCoral` | `clrWhite` | Moderate Inverse Beta / Moderate Negative Alpha |
| **Strong Negative** | $\beta \le -L_{\text{high}}$ | $\alpha \le -A_{\text{high}}$ | `clrCrimson` | `clrWhite` | Strong Inverse Beta / Strong Negative Alpha |
| **Synchronizing** | `EMPTY_VALUE` | `EMPTY_VALUE` | `clrWhite` | `clrSilver` | Displays `"Sync..."` while symbol history loads |

*(Active chart symbol buttons are highlighted using `InpActiveSymBG` (`clrSteelBlue`) and `InpActiveSymText` (`clrWhite`); inactive rows use `InpSymBG` (`clrLightGray`) and `InpSymText` (`clrBlack`).)*

### 3.2. Watchlist, Sync & Evaluation Modes

| Setting | Mode | Operational Behavior |
| :--- | :--- | :--- |
| `InpSymbols` | Empty string (`""`) | Automatically populates rows from active MT5 Market Watch symbols up to `InpMaxSymbols` (handles broker-specific equity/CFD naming cleanly). |
| `InpSymbols` | Non-empty CSV list | Scans the specified comma-separated symbols (`"USTEC,DE40,NVDA,SAP,BTCUSD"`). |
| `InpSyncMode` | `BETA_SYNC_ACTIVE_OVERLAP` | Intraday pure overlap excluding overnight gaps (header shows `Overlap`). |
| `InpSyncMode` | `BETA_SYNC_COMMON_BRIDGE` | Equal-span bridge returns across closed hours (header shows `Bridge`). |
| `InpSyncMode` | `BETA_SYNC_TIME_HOLD` | Standard hold for `D1` charts and 24/7 or 23/5 watchlists (header shows `Hold`). |
| `InpEvalBar` | `CA_DASH_BAR_LIVE` / `CLOSED` | Evaluates live forming candle vs last finalized closed candle (`[C]` tag). |

---

## 4. Synchronization, Throttling & 1-Click Switching Protocol

1. **Dynamic Watchlist Discovery (`ParseSymbols`):** When `InpSymbols` is left empty, scans `SymbolsTotal(true)` directly so broker-specific suffixes (`.cash`, `.US`, `m`) require zero manual configuration. When a CSV list is supplied, missing symbols are skipped gracefully with a Journal warning.
2. **250 ms DirectX Throttling & Reentrancy Guard:** `OnCalculate()` throttles `RenderDashboard()` to at most once every `250 ms` via `GetTickCount64()`, while `g_updating` prevents reentrant overlap. `OnTimer()` ensures continuous synchronization across off-hours and asynchronous broker downloads.
3. **1-Click Chart Switching (`OnChartEvent`):** Clicking any symbol button (`_SymBtn_<sym>`) resets button state immediately and calls `ChartSetSymbolPeriod(0, symbol, _Period)`, switching the chart while preserving the active timeframe.
4. **Clean Exit & Multi-Instance Isolation:** `OnDeinit()` kills the timer and runs `ObjectsDeleteAll(0, g_prefix); ChartRedraw(0);`, deleting strictly the objects owned by that `ChartID / Timeframe / Benchmark / InstanceID` dashboard.

---

## 5. Parameters Reference

### === Asset Selection & Timeframe Settings ===

- **`InpSymbols`** (*default: `""`*): Comma-separated target symbols; leave empty to scan MT5 Market Watch automatically.
- **`InpMaxSymbols`** (*default: `15`*): Maximum number of asset rows rendered (minimum: `1`).
- **`InpTimeframe`** (*default: `PERIOD_CURRENT`*): Evaluation timeframe (`PERIOD_CURRENT` or any specific timeframe `PERIOD_M1` through `PERIOD_MN1`).
- **`InpEvalBar`** (*default: `CA_DASH_BAR_LIVE`*): Selects `CA_DASH_BAR_LIVE` or `CA_DASH_BAR_CLOSED`.
- **`InpRefreshSeconds`** (*default: `2`*): Background `OnTimer` refresh interval in seconds (minimum: `1`).
- **`InpInstanceID`** (*default: `1`*): Unique integer identifier allowing multiple dashboards (e.g., `US500` vs `VIX`, or `M15` vs `D1`) on the same chart.

### === Benchmark & Session Sync Settings ===

- **`InpBenchmarkSym`** (*default: `"US500"`*): Any valid broker symbol used as benchmark (e.g., `"US500"`, `"USTEC"`, `"VIX"`, `"BTCUSD"`).
- **`InpSyncMode`** (*default: `BETA_SYNC_ACTIVE_OVERLAP`*): Selects `BETA_SYNC_ACTIVE_OVERLAP`, `BETA_SYNC_COMMON_BRIDGE`, or `BETA_SYNC_TIME_HOLD`.
- **`InpInvertBench`** (*default: `false`*): Multiplies benchmark series by `-1.0` for Beta (useful when aligning inverse benchmarks like `VIX`).

### === Cross-Asset Beta Settings ===

- **`InpBetaPeriod`** (*default: `20`*): Rolling Beta observation window (minimum: `3`).
- **`InpHighBetaLvl`** (*default: `1.00`*) / **`InpLowBetaLvl`** (*default: `0.25`*): Beta sensitivity thresholds (`0.0 <= Low < High`).

### === Cross-Asset Alpha Settings ===

- **`InpAlphaPeriod`** (*default: `20`*): Rolling Alpha observation window (minimum: `4`).
- **`InpScaleMode`** (*default: `CA_ALPHA_CUM_PCT`*): Selects `CA_ALPHA_CUM_PCT`, `CA_ALPHA_BPS_BAR`, or `CA_ALPHA_TSTAT_IR`.
- **`InpHighAlphaLvl`** (*default: `1.00`*) / **`InpLowAlphaLvl`** (*default: `0.20`*): Alpha thresholds (use `2.00 / 0.50` for `tStat`).

### === Dashboard Placement & Visuals (Pixels) ===

- **`InpTableX`** (*default: `20`*) / **`InpTableY`** (*default: `50`*): Top-left pixel offset (`CORNER_LEFT_UPPER`, rows expand downward).
- **`InpFontSize`** (*default: `9`*): `Trebuchet MS` font size.
- **`InpHeaderBG`**, **`InpHeaderText`**, **`InpActiveSymBG`**, **`InpActiveSymText`**, **`InpSymBG`**, **`InpSymText`**, **`InpColorNeutralBG`**, **`InpColorNeutralTx`**, **`InpColorPosNorm`**, **`InpColorPosHigh`**, **`InpColorNegNorm`**, **`InpColorNegHigh`**: Complete color customization for headers, active/inactive symbol buttons, and 5-zone metric cells.

---

## 6. Quantitative Trading Playbooks

```text
┌────────────────────────────────────────────────────────────────────────┐
│               BETA & ALPHA DASHBOARD PRO PLAYBOOKS                     │
├────────────────────────────────────────────────────────────────────────┤
│ 1. Equity Sector Leadership: Scan NVDA/AAPL/MSFT/SAP vs US500; click   │
│                              highest Beta + Blue tStat >= +2.0 leader. │
│ 2. Crypto Altcoin Rotation:  Set InpBenchmarkSym = "BTCUSD" (Time-Hold)│
│                              to spot high-Beta / +Alpha alt breakouts. │
│ 3. Relative Weakness Hedge:  Pair strongest +Alpha stock (Long) against│
│                              weakest -Alpha stock (Short) vs US500.    │
│ 4. Dual-Horizon Side-by-Side:Attach M15 (X=20) + D1 (X=390) instances  │
│                              for complete tactical + strategic matrix. │
└────────────────────────────────────────────────────────────────────────┘
```

### 6.1. Playbook 1: Equity & Index Leadership Rotation (`US500` Benchmark)

- **Setup:** Set `InpBenchmarkSym = "US500"`, `InpSyncMode = BETA_SYNC_ACTIVE_OVERLAP`, `InpScaleMode = CA_ALPHA_TSTAT_IR`, `InpHighAlphaLvl = 2.0`, `InpLowAlphaLvl = 0.5`.
- **Logic:** When `US500` breaks upward, scan your equity/index Market Watch table. Click the `_SymBtn_` displaying both aggressive High-Beta (`clrDodgerBlue`, `>= 1.00`) and statistically significant positive Alpha (`▲ >= +2.00`) to focus capital on true market leaders rather than lagging laggards.

### 6.2. Playbook 2: 24/7 Crypto Watchlist Scanning (`BTCUSD` Benchmark)

- **Setup:** Set `InpSymbols = "ETHUSD,SOLUSD,ADAUSD,DOGEUSD,SUIUSD"`, `InpBenchmarkSym = "BTCUSD"`, `InpSyncMode = BETA_SYNC_TIME_HOLD`.
- **Logic:** Instantly ranks which altcoins are amplifying Bitcoin rallies (`Beta > 1.2`) and attracting independent inflows (`+Alpha`).

### 6.3. Playbook 3: Market-Neutral Long/Short Equity Pairing

- **Logic:** Under `InpSyncMode = BETA_SYNC_ACTIVE_OVERLAP`, pair the highest positive-Alpha symbol (`▲ +tStat >= 2.0`) Long against the weakest negative-Alpha symbol (`▼ -tStat <= -2.0`) Short, sizing legs inversely by their displayed Beta values to neutralize broad market (`US500`) exposure.

### 6.4. Playbook 4: Side-by-Side Intraday & Daily Matrix

- **Setup:** Attach Instance 1 (`InpTimeframe = PERIOD_M15`, `InpTableX = 20`, `InpInstanceID = 1`) and Instance 2 (`InpTimeframe = PERIOD_D1`, `InpSyncMode = BETA_SYNC_TIME_HOLD`, `InpTableX = 390`, `InpInstanceID = 2`) on an anchor chart.

> **Risk & Testing Disclaimer:** This dashboard scanner renders statistical regression metrics across asynchronous time series strictly for analytical and research purposes. It does not guarantee profitability or risk-free trading. All trading decisions, pair selections, and automated systems guided by these metrics require thorough out-of-sample validation and forward testing; historical backtest results do not guarantee future performance.

---

## 7. Graphical Object Map & Programmatic Control

Because **Beta & Alpha Dashboard Pro** is a pure chart interface (`#property indicator_buffers 0`, `#property indicator_plots 0`), telemetry is rendered via raster-shielded flat buttons.

### Deterministic Object Namespace & Z-Order Map

All objects share the instance-isolated prefix:
`CAD_<ChartID>_<EnumToString(CalcTimeframe)>_<BenchmarkSym>_<InstanceID>_`

| Cell Role | Raster Shield (`Z=99`, `OBJ_RECTANGLE_LABEL`) | Foreground Button (`Z=100`, `OBJ_BUTTON`) | Coordinates `(X, Y, W, H)` |
| :--- | :--- | :--- | :--- |
| **Header: Symbol** | `<prefix>S_H_Sym` | `<prefix>B_H_Sym` | `(X, Y, 115, 22)` |
| **Header: Beta** | `<prefix>S_H_Beta` | `<prefix>B_H_Beta` | `(X + 117, Y, 115, 22)` |
| **Header: Alpha** | `<prefix>S_H_Alpha` | `<prefix>B_H_Alpha` | `(X + 234, Y, 120, 22)` |
| **Row `r`: Switcher** | `<prefix>S__SymBtn_<sym>` | `<prefix>B__SymBtn_<sym>` | `(X, Y + 24 + 24*r, 115, 22)` |
| **Row `r`: Beta** | `<prefix>S_Beta_<sym>` | `<prefix>B_Beta_<sym>` | `(X + 117, Y + 24 + 24*r, 115, 22)` |
| **Row `r`: Alpha** | `<prefix>S_Alpha_<sym>` | `<prefix>B_Alpha_<sym>` | `(X + 234, Y + 24 + 24*r, 120, 22)` |

### Programmatic Attachment Snippet (MQL5)

```mql5
//--- Example: Attach Beta & Alpha Dashboard Pro to the active chart window
int dash_handle = iCustom(_Symbol, _Period, "Beta_Alpha_Dashboard_Pro",
                          "",                        // InpSymbols (Empty = Market Watch)
                          15,                        // InpMaxSymbols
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
                          // ... visual parameters fall back to defaults
                         );

if(dash_handle != INVALID_HANDLE)
   ChartIndicatorAdd(0, 0, dash_handle);
```
