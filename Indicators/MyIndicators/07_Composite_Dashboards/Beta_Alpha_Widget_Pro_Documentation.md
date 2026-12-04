# Beta & Alpha Widget Pro (v1.00)

## Institutional On-Chart Cross-Asset Beta & Alpha Heads-Up Display (HUD)

**Enterprise Ultra Edition — Overlap/Bridge/Hold Sync, Persistent Chan O(1) Engines & DirectX Anti-Bleed Shields for MetaTrader 5*

---

## 1. Executive Summary & Clean-Slate Architecture

**Beta & Alpha Widget Pro (v1.00)** is the universal cross-asset on-chart Heads-Up Display (HUD) anchored to the lower-left chart corner (`CORNER_LEFT_LOWER`). Unifying **Beta Pro (v1.00)** and **Alpha Pro (v1.00)** into a clean 4-column telemetry bar (`Symbol (TF) | Bench (Sync) | Beta (N) | Alpha (Scale)`), it monitors factor sensitivity and idiosyncratic excess return simultaneously for any symbol (`NVDA`, `SAP`, `DE40`, `BTCUSD`) against any benchmark (`US500`, `USTEC`, `VIX`, `BTCUSD`).

Built for extreme multi-chart concurrency, it maintains persistent `CBetaCalculator` and `CAlphaCalculator` instances in RAM (Chan’s $O(1)$ live-tick math), decouples mathematical updates from a **250 ms DirectX rendering throttle**, and protects every flat button behind a solid `OBJ_RECTANGLE_LABEL` raster shield:

```text
┌────────────────────────────────────────────────────────────────────────┐
│           BETA & ALPHA WIDGET PRO ARCHITECTURAL OVERVIEW               │
├────────────────────────────────────────────────────────────────────────┤
│ 1. Persistent Chan O(1)       • Maintains live CBetaCalculator and     │
│    Engines (Zero Re-Alloc)      CAlphaCalculator instances in memory   │
├────────────────────────────────────────────────────────────────────────┤
│ 2. 3-Mode Session Sync        • Shared InpSyncMode across both engines │
│    (Async Market Hours)       • Overlap / Bridge / Time-Hold           │
├────────────────────────────────────────────────────────────────────────┤
│ 3. Decoupled Render Throttle  • Math updates in O(1) per tick; GUI     │
│    (250 ms DirectX Guard)       object updates & ChartRedraw >= 250 ms │
├────────────────────────────────────────────────────────────────────────┤
│ 4. DirectX Anti-Bleed Shields • OBJ_RECTANGLE_LABEL (Z-Order 99) behind│
│                                 every BORDER_FLAT OBJ_BUTTON (Z=100)   │
├────────────────────────────────────────────────────────────────────────┤
│ 5. Multi-Benchmark Isolation  • Deterministic CAW_<ChartID>_<Bench>    │
│                                 namespace allows stacking US500 + VIX  │
└────────────────────────────────────────────────────────────────────────┘
```

---

## 2. Mathematical Foundations: Synchronized Cross-Asset Telemetry

```text
           BENCHMARK SYMBOL (InpBenchmarkSym) + ACTIVE CHART (_Symbol)
                                       │
         ┌─────────────────────────────┴─────────────────────────────┐
         ▼                                                           ▼
  CBetaCalculator (v1.00)                                  CAlphaCalculator (v1.00)
  Sync: Overlap / Bridge / Hold                            Sync: Mapped from InpSyncMode
  β = Cov(X,Y)/Var(X) (* -1 if Inv)                        Cum% / bps / Residual t-Stat
         │                                                           │
         └─────────────────────────────┬─────────────────────────────┘
                                       ▼
          Target Index = Live (count - 1) or Closed (count - 2)
          ──> 5-Zone Thermal HUD Cell Rendering (Throttled >= 250 ms)
```

### 2.1. Active Session Gate & Dual Metrics

For chart bar timestamp $t = \text{ref\_time}[i]$ and latest benchmark bar timestamp $b_{\text{time}} \le t$:

$$\text{bench\_active} = \left(b_{\text{time}} > 0 \;\land\; t \ge b_{\text{time}} \;\land\; (t - b_{\text{time}}) < \text{tf\_sec}\right)$$

Over valid synchronized observation streams $(X_m, Y_m)$ constructed per `InpSyncMode`:

1. **Cross-Asset Beta ($\beta_m$):**
   $$\beta_m = \frac{S_{xy, m}}{S_{xx, m}} \quad \text{(benchmark negated when } \text{InpInvertBench} = \text{true)}$$
2. **Cross-Asset Alpha ($\alpha_m$):**
   $$\alpha_{\text{obs}, m} = \bar{Y}_m - \beta_{\text{raw}, m} \bar{X}_m$$
   Formatted as `Cum%` ($100 \cdot N_\alpha \cdot \alpha_{\text{obs}}$), `bps/bar` ($10000 \cdot \alpha_{\text{obs}}$), or noise-normalized `t-Stat` ($\alpha_{\text{obs}}\sqrt{N_\alpha} / \sigma_\varepsilon$).

Both engines update active intra-bar ticks in $O(1)$ time via Chan’s parallel moments identity and preserve the last valid reading during closed-market gaps.

### 2.2. Live vs. Closed Bar Evaluation (`InpEvalBar`)

- **`CA_WIDGET_BAR_LIVE` (Default):** Reads index `count - 1`, displaying real-time forming Beta and Alpha (`Symbol (TF)`).
- **`CA_WIDGET_BAR_CLOSED`:** Reads index `count - 2`, displaying the last finalized closed candle (`Symbol (TF) [C]`). Values remain immutable until bar close.

---

## 3. HUD Color Polarity & Configuration Matrices

### 3.1. Unified 5-Zone Thermal HUD Cell Palette

Both `RenderBetaCell()` and `RenderAlphaCell()` map values into a symmetric 5-zone color matrix using their respective thresholds (`InpLowBetaLvl / InpHighBetaLvl` and `InpLowAlphaLvl / InpHighAlphaLvl`):

| Zone | Beta Condition | Alpha Condition | Background Color | Text Color | Interpretation |
| :---: | :--- | :--- | :---: | :---: | :--- |
| **Strong Positive** | $\beta \ge +L_{\text{high}}$ | $\alpha \ge +A_{\text{high}}$ | `clrDodgerBlue` | `clrWhite` | High-Beta Leader / Strong Positive Alpha |
| **Moderate Positive** | $+L_{\text{low}} \le \beta < +L_{\text{high}}$ | $+A_{\text{low}} \le \alpha < +A_{\text{high}}$ | `clrMediumSeaGreen` | `clrWhite` | Defensive Beta / Moderate Positive Alpha |
| **Neutral / Noise** | $-L_{\text{low}} < \beta < +L_{\text{low}}$ | $-A_{\text{low}} < \alpha < +A_{\text{low}}$ | `clrWhite` | `clrDarkGray` | Decoupled Beta / Benchmark-Pure Noise |
| **Moderate Negative** | $-L_{\text{high}} < \beta \le -L_{\text{low}}$ | $-A_{\text{high}} < \alpha \le -A_{\text{low}}$ | `clrCoral` | `clrWhite` | Moderate Inverse Beta / Moderate Negative Alpha |
| **Strong Negative** | $\beta \le -L_{\text{high}}$ | $\alpha \le -A_{\text{high}}$ | `clrCrimson` | `clrWhite` | Strong Inverse Beta / Strong Negative Alpha |
| **Synchronizing** | `EMPTY_VALUE` | `EMPTY_VALUE` | `clrWhite` | `clrSilver` | Displays `"Sync..."` during initial history load |

*(Note: Alpha cells prepend `▲` for `val > 0`, `▼` for `val < 0`, and `■` for `val == 0`.)*

### 3.2. Synchronization & Evaluation Modes

| Setting | Mode | Visual & Analytical Behavior |
| :--- | :--- | :--- |
| `InpSyncMode` | `BETA_SYNC_ACTIVE_OVERLAP` | Header shows `Bench (Overlap)`; pure intraday overlapping bars excluding gaps. |
| `InpSyncMode` | `BETA_SYNC_COMMON_BRIDGE` | Header shows `Bench (Bridge)`; bridges overnight closures identically across assets. |
| `InpSyncMode` | `BETA_SYNC_TIME_HOLD` | Header shows `Bench (Hold)`; optimal for `D1` charts and 24/7 or 23/5 instruments. |
| `InpScaleMode` | `CA_ALPHA_CUM_PCT` / `BPS` / `TSTAT` | Header dynamically adapts to `Alpha (%)`, `Alpha (bps)`, or `Alpha (tStat)`. |
| `InpEvalBar` | `CA_WIDGET_BAR_LIVE` / `CLOSED` | Evaluates live forming bar vs last finalized closed bar (`[C]` tag). |

---

## 4. Synchronization, Throttling & Multi-Instance Protocol

1. **Non-Blocking Startup & Background Sync:** `OnInit()` validates thresholds, builds the unique `CAW_*` namespace, initializes both `CBetaCalculator` and `CAlphaCalculator`, renders the `"Sync..."` placeholder immediately, and starts `EventSetTimer(InpRefreshSeconds)`.
2. **Direct vs. MTF Timer Guard (`g_direct_primed`):** When `InpTimeframe == PERIOD_CURRENT` (`!g_is_mtf_mode`), `OnCalculate()` feeds chart `time[]`/`close[]` directly in $O(1)$ time and sets `g_direct_primed = true`, causing `OnTimer()` to yield to `OnCalculate()` and preventing buffer-length mismatch resyncs. When `InpTimeframe > Period()`, both handlers share `UpdateTargetTimeframeMetrics()`.
3. **250 ms DirectX Render Throttle:** Graphic object updates (`RenderWidget()` + `ChartRedraw(0)`) execute strictly at most once every `250 ms` via `GetTickCount64()`.
4. **Clean Multi-Instance Exit:** `OnDeinit()` kills the timer and runs `ObjectsDeleteAll(0, g_prefix); ChartRedraw(0);`, removing strictly the objects owned by that widget instance.

---

## 5. Parameters Reference

### === Heads-Up Display & Timeframe Settings ===

- **`InpTimeframe`** (*default: `PERIOD_CURRENT`*): Calculation timeframe (`PERIOD_CURRENT` or higher HTF).
- **`InpEvalBar`** (*default: `CA_WIDGET_BAR_LIVE`*): Selects `CA_WIDGET_BAR_LIVE` or `CA_WIDGET_BAR_CLOSED`.
- **`InpMaxBars`** (*default: `1000`*): Synchronization horizon depth (minimum enforced: `200`).
- **`InpRefreshSeconds`** (*default: `2`*): Background `OnTimer` sync interval in seconds (minimum: `1`).
- **`InpInstanceID`** (*default: `1`*): Unique integer identifier allowing multiple widgets on the same chart.

### === Benchmark & Session Sync Settings ===

- **`InpBenchmarkSym`** (*default: `"US500"`*): Any valid broker symbol used as benchmark (e.g., `"US500"`, `"USTEC"`, `"VIX"`, `"BTCUSD"`).
- **`InpSyncMode`** (*default: `BETA_SYNC_ACTIVE_OVERLAP`*): Shared synchronization mode mapped identically to both Beta and Alpha engines.
- **`InpInvertBench`** (*default: `false`*): Multiplies benchmark series by `-1.0` for Beta (`(Inv)` tag appended in Benchmark cell; Alpha remains invariant).

### === Cross-Asset Beta Settings ===

- **`InpBetaPeriod`** (*default: `20`*): Rolling Beta observation window (minimum: `3`).
- **`InpHighBetaLvl`** (*default: `1.00`*) / **`InpLowBetaLvl`** (*default: `0.25`*): Beta sensitivity thresholds (`0.0 <= Low < High`).

### === Cross-Asset Alpha Settings ===

- **`InpAlphaPeriod`** (*default: `20`*): Rolling Alpha observation window (minimum: `4`).
- **`InpScaleMode`** (*default: `CA_ALPHA_CUM_PCT`*): Selects `CA_ALPHA_CUM_PCT`, `CA_ALPHA_BPS_BAR`, or `CA_ALPHA_TSTAT_IR`.
- **`InpHighAlphaLvl`** (*default: `1.00`*) / **`InpLowAlphaLvl`** (*default: `0.20`*): Alpha thresholds (use `2.00 / 0.50` for `tStat`).

### === Widget Placement & Visuals (Pixels) ===

- **`InpTableX`** (*default: `20`*) / **`InpTableY`** (*default: `30`*): Bottom-left pixel offset (`CORNER_LEFT_LOWER`, header sits at `InpTableY + 24`).
- **`InpFontSize`** (*default: `9`*): `Trebuchet MS` font size.
- **`InpHeaderBG`**, **`InpHeaderText`**, **`InpSymBG`**, **`InpSymText`**, **`InpColorNeutralBG`**, **`InpColorNeutralTx`**, **`InpColorPosNorm`**, **`InpColorPosHigh`**, **`InpColorNegNorm`**, **`InpColorNegHigh`**: Full cell background and text color customization.

---

## 6. Quantitative Trading Playbooks

```text
┌────────────────────────────────────────────────────────────────────────┐
│                 BETA & ALPHA WIDGET PRO PLAYBOOKS                      │
├────────────────────────────────────────────────────────────────────────┤
│ 1. High-Beta + Alpha Filter:  Long NVDA when Beta >= 1.0 (Blue) and    │
│                               Alpha t-Stat >= +2.0 (Blue) vs US500.    │
│ 2. Stacked Benchmarks:        Run Instance 1 (vs US500, Y=30) +        │
│                               Instance 2 (vs USTEC, Y=85) on chart.    │
│ 3. Subwindow-Free Workspace:  Keep chart free for price/channels while │
│                               monitoring factor exposure in HUD.       │
│ 4. D1 Macro Factor Radar:     Attach D1 Closed-Bar HUD for stable      │
│                               overnight beta & alpha context.          │
└────────────────────────────────────────────────────────────────────────┘
```

### 6.1. Playbook 1: Subwindow-Free Factor Alignment (`NVDA` / `SAP` vs `US500`)

- **Setup:** Attach on `NVDA` (`M15`) with `InpBenchmarkSym = "US500"`, `InpSyncMode = BETA_SYNC_ACTIVE_OVERLAP`, `InpScaleMode = CA_ALPHA_TSTAT_IR`, `InpHighAlphaLvl = 2.0`, `InpLowAlphaLvl = 0.5`.
- **Logic:** When `Beta` reads Blue (`>= 1.00`) and `Alpha` reads Blue (`▲ >= +2.00`), the stock exhibits both strong index amplification and statistically significant upward idiosyncratic flow—the ideal profile for trend continuation entries.

### 6.2. Playbook 2: Dual-Benchmark Stacked HUD (`US500` + `VIX`)

- **Setup:**
  - Instance 1: `InpBenchmarkSym = "US500"`, `InpTableY = 30`, `InpInstanceID = 1`.
  - Instance 2: `InpBenchmarkSym = "VIX"`, `InpInvertBench = true`, `InpHighBetaLvl = 0.25`, `InpLowBetaLvl = 0.05`, `InpTableY = 85`, `InpInstanceID = 2`.
- **Logic:** Simultaneously displays broad equity beta/alpha and volatility-stress beta/alpha without adding subwindow panes.

### 6.3. Playbook 3: Daily (`D1`) Non-Repainting Macro HUD

- **Setup:** `InpTimeframe = PERIOD_D1`, `InpEvalBar = CA_WIDGET_BAR_CLOSED`, `InpSyncMode = BETA_SYNC_TIME_HOLD`.
- **Logic:** Provides an immutable `[C]` daily factor summary in the chart corner.

> **Risk & Testing Disclaimer:** This HUD widget presents statistical regression metrics strictly for analytical and research purposes. It does not guarantee profitability or risk-free trading. All trading decisions and strategies guided by these metrics require thorough out-of-sample validation and forward testing; historical backtest results do not guarantee future performance.

---

## 7. Graphical Object Map & Programmatic Control

Because **Beta & Alpha Widget Pro** is a pure chart HUD (`#property indicator_buffers 0`, `#property indicator_plots 0`), telemetry is rendered via 8 raster shields and 8 flat buttons rather than `iCustom()` data buffers.

### Deterministic Object Namespace & Z-Order Map

All objects share the instance-isolated prefix:
`CAW_<ChartID>_<EnumToString(CalcTimeframe)>_<BenchmarkSym>_<BetaPeriod>_<AlphaPeriod>_<InstanceID>_`

| Cell Role | Raster Shield (`Z=99`, `OBJ_RECTANGLE_LABEL`) | Foreground Button (`Z=100`, `OBJ_BUTTON`) | Coordinates `(X, Y, W, H)` |
| :--- | :--- | :--- | :--- |
| **Header: Symbol** | `<prefix>S_H_Sym` | `<prefix>B_H_Sym` | `(X, Y + 24, 105, 22)` |
| **Header: Bench** | `<prefix>S_H_Bench` | `<prefix>B_H_Bench` | `(X + 107, Y + 24, 115, 22)` |
| **Header: Beta** | `<prefix>S_H_Beta` | `<prefix>B_H_Beta` | `(X + 224, Y + 24, 85, 22)` |
| **Header: Alpha** | `<prefix>S_H_Alpha` | `<prefix>B_H_Alpha` | `(X + 311, Y + 24, 105, 22)` |
| **Data: Symbol** | `<prefix>S_SymLbl` | `<prefix>B_SymLbl` | `(X, Y, 105, 22)` |
| **Data: Bench** | `<prefix>S_BenchLbl` | `<prefix>B_BenchLbl` | `(X + 107, Y, 115, 22)` |
| **Data: Beta** | `<prefix>S_Beta` | `<prefix>B_Beta` | `(X + 224, Y, 85, 22)` |
| **Data: Alpha** | `<prefix>S_Alpha` | `<prefix>B_Alpha` | `(X + 311, Y, 105, 22)` |

### Programmatic Attachment & Cell Inspection Snippet (MQL5)

```mql5
//--- Example: Programmatically attach Beta & Alpha Widget Pro to the active chart
int hud_handle = iCustom(_Symbol, _Period, "Beta_Alpha_Widget_Pro",
                         PERIOD_CURRENT,             // InpTimeframe
                         CA_WIDGET_BAR_LIVE,         // InpEvalBar
                         1000,                       // InpMaxBars
                         2,                          // InpRefreshSeconds
                         1,                          // InpInstanceID
                         "US500",                    // InpBenchmarkSym
                         BETA_SYNC_ACTIVE_OVERLAP,   // InpSyncMode
                         false,                      // InpInvertBench
                         20,                         // InpBetaPeriod
                         1.00,                       // InpHighBetaLvl
                         0.25,                       // InpLowBetaLvl
                         20,                         // InpAlphaPeriod
                         CA_ALPHA_CUM_PCT            // InpScaleMode
                         // ... visual parameters fall back to defaults
                        );

if(hud_handle != INVALID_HANDLE)
   ChartIndicatorAdd(0, 0, hud_handle);

//--- Optional: Read rendered Beta text from HUD foreground cell
string beta_obj = StringFormat("CAW_%I64d_%s_%s_%d_%d_%d_B_Beta",
                               ChartID(), EnumToString(_Period), "US500", 20, 20, 1);
if(ObjectFind(0, beta_obj) >= 0)
  {
   string beta_txt = ObjectGetString(0, beta_obj, OBJPROP_TEXT);
   // Returns formatted Beta string or "Sync..."
  }
```
