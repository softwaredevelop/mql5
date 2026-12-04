# Correlation Widget Pro (v1.00)

## Institutional On-Chart Cross-Asset Pearson Correlation Heads-Up Display (HUD)

**Enterprise Ultra Edition — Persistent Chan O(1) Engine, Overlap/Bridge/Hold Sync & DirectX Anti-Bleed Shields for MetaTrader 5*

---

## 1. Executive Summary & Clean-Slate Architecture

**Correlation Widget Pro (v1.00)** is a lightweight, zero-buffer (`indicator_buffers 0`) on-chart Heads-Up Display (HUD) anchored to the lower-left chart corner (`CORNER_LEFT_LOWER`). Built directly on **`Correlation_Calculator.mqh` (v2.00)**, it renders a clean 3-column live telemetry bar (`Symbol (TF) | Bench (SyncMode) | Corr (Period Data)`) comparing the active chart instrument (`DE40`, `NVDA`, `SAP`, `BTCUSD`) against any macro benchmark (`US500`, `USTEC`, `VIX`, `BTCUSD`).

Designed for extreme multi-chart concurrency, it embeds a persistent `CCorrelationCalculator` instance running Chan’s $O(1)$ live-tick math, throttles GUI rendering at `250 ms`, shields every flat button behind a solid `OBJ_RECTANGLE_LABEL` raster layer, and isolates instances by `ChartID`, timeframe, benchmark symbol, period, and `InpInstanceID`:

```text
┌────────────────────────────────────────────────────────────────────────┐
│              CORRELATION WIDGET PRO ARCHITECTURAL OVERVIEW             │
├────────────────────────────────────────────────────────────────────────┤
│ 1. Persistent Chan O(1)       • Maintains live CCorrelationCalculator  │
│    Engine (Zero Re-Alloc)       in memory across ticks and bar closes  │
├────────────────────────────────────────────────────────────────────────┤
│ 2. 3-Mode Session Sync        • CORR_SYNC_ACTIVE_OVERLAP (No-Gap Pure) │
│    (Async Market Hours)       • CORR_SYNC_COMMON_BRIDGE / TIME_HOLD    │
├────────────────────────────────────────────────────────────────────────┤
│ 3. Decoupled Render Throttle  • Math updates in O(1) per tick; GUI     │
│    (250 ms DirectX Guard)       object updates & ChartRedraw >= 250 ms │
├────────────────────────────────────────────────────────────────────────┤
│ 4. DirectX Anti-Bleed Shields • OBJ_RECTANGLE_LABEL (Z-Order 99) behind│
│                                 every BORDER_FLAT OBJ_BUTTON (Z=100)   │
├────────────────────────────────────────────────────────────────────────┤
│ 5. Multi-Benchmark Stacking   • Deterministic CRW_<ChartID>_<Bench>    │
│                                 namespace allows stacking US500 + VIX  │
└────────────────────────────────────────────────────────────────────────┘
```

---

## 2. Mathematical Foundations: Synchronized Pearson Correlation HUD

```text
           BENCHMARK SYMBOL (InpBenchmarkSym) + ACTIVE CHART (_Symbol)
                                       │
                                       ▼
                     CCorrelationCalculator (v2.00)
          EvaluatePairStep(t, b_time, tf_sec, max_gap_sec, InpDataMode)
          ├── Inactive / Gap Bar ──> Hold m_closed_corr_val
          └── Valid Active Bar   ──> Chan O(1) Update -> Clamp[-1.0, +1.0]
                                       │
                                       ▼
          Target Index = Live (count - 1) or Closed (count - 2)
          ──> 5-Zone Thermal HUD Cell Rendering (Throttled >= 250 ms)
```

### 2.1. Core Correlation & Session Gate

For a chart bar timestamp $t = \text{ref\_time}[i]$ and latest benchmark timestamp $b_{\text{time}} \le t$:

$$\text{bench\_active} = \left(b_{\text{time}} > 0 \;\land\; t \ge b_{\text{time}} \;\land\; (t - b_{\text{time}}) < \text{tf\_sec}\right)$$

Over the latest $N = \text{InpCorrPeriod}$ paired observations (`CA_CORR_LOG_RETURNS` or `CA_CORR_RAW_PRICE`, multiplied by `-1.0` when `InpInvertBench = true`):

$$r_m = \max\left(-1.0,\; \min\left(+1.0,\; \frac{S_{xy, m}}{\sqrt{S_{xx, m} \cdot S_{yy, m}}}\right)\right)$$

Whenever $S_{xx, m} \le 1.0 \times 10^{-16}$ or $S_{yy, m} \le 1.0 \times 10^{-16}$, `EMPTY_VALUE` is emitted (`"Sync..."` displayed). On live ticks, Chan’s parallel moments identity updates $r_{\text{live}}$ in $O(1)$ time with zero drift.

### 2.2. Live vs. Closed Bar Evaluation (`InpEvalBar`)

- **`CORR_WIDGET_BAR_LIVE` (Default):** Reads index `count - 1`, displaying real-time forming correlation (`Symbol (TF)`).
- **`CORR_WIDGET_BAR_CLOSED`:** Reads index `count - 2`, displaying the last finalized closed bar (`Symbol (TF) [C]`). Values remain strictly immutable until bar close.

---

## 3. HUD Color Polarity & Configuration Matrices

### 3.1. 5-Zone Correlation HUD Cell Palette

Let $L_{\text{strong}} = \text{InpStrongLevel}$ (default `0.70`) and $L_{\text{weak}} = \text{InpWeakLevel}$ (default `0.30`):

| Zone | Condition | Background Color | Text Color | Interpretation |
| :---: | :--- | :---: | :---: | :--- |
| **Strong Positive** | $r \ge +L_{\text{strong}}$ | `clrDodgerBlue` | `clrWhite` | Strong positive synchronization |
| **Moderate Positive** | $+L_{\text{weak}} \le r < +L_{\text{strong}}$ | `clrMediumSeaGreen` | `clrWhite` | Moderate positive co-movement |
| **Uncorrelated** | $-L_{\text{weak}} < r < +L_{\text{weak}}$ | `clrWhite` | `clrDarkGray` | Independent / Uncorrelated regime |
| **Moderate Negative** | $-L_{\text{strong}} < r \le -L_{\text{weak}}$ | `clrCoral` | `clrWhite` | Moderate inverse co-movement |
| **Strong Negative** | $r \le -L_{\text{strong}}$ | `clrCrimson` | `clrWhite` | Strong negative / mirror inversion |
| **Synchronizing** | `EMPTY_VALUE` | `clrWhite` | `clrSilver` | Displays `"Sync..."` during initial history download |

### 3.2. Widget Synchronization & Evaluation Modes

| Setting | Mode | Visual & Analytical Behavior |
| :--- | :--- | :--- |
| `InpSyncMode` | `CORR_SYNC_ACTIVE_OVERLAP` | Header shows `Bench (Overlap)`; excludes overnight gaps and closed-market noise. |
| `InpSyncMode` | `CORR_SYNC_COMMON_BRIDGE` | Header shows `Bench (Bridge)`; bridges overnight closures across matching spans. |
| `InpSyncMode` | `CORR_SYNC_TIME_HOLD` | Header shows `Bench (Hold)`; best for `D1` charts and 24/7 or 23/5 pairs. |
| `InpDataMode` | `CA_CORR_LOG_RETURNS` | Header shows `Corr (N Ret)`; computes correlation on stationary log-returns. |
| `InpDataMode` | `CA_CORR_RAW_PRICE` | Header shows `Corr (N Price)`; computes correlation on active closing prices. |
| `InpEvalBar` | `CORR_WIDGET_BAR_LIVE` / `CLOSED` | Evaluates live forming candle vs last finalized closed candle (`[C]` tag). |

---

## 4. Synchronization, Throttling & Multi-Instance Protocol

1. **Non-Blocking Startup & Background Sync:** `OnInit()` validates thresholds, builds the unique `CRW_*` namespace, initializes `CCorrelationCalculator`, draws the `"Sync..."` placeholder immediately, and starts `EventSetTimer(InpRefreshSeconds)`.
2. **Direct vs. MTF Timer Guard (`g_direct_primed`):** When `InpTimeframe == PERIOD_CURRENT` (`!g_is_mtf_mode`), `OnCalculate()` feeds chart `time[]`/`close[]` directly in $O(1)$ time and sets `g_direct_primed = true`. Once primed, `OnTimer()` yields to `OnCalculate()` so differing buffer lengths never trigger redundant `RunFullSync()` passes. When `InpTimeframe > Period()`, both handlers share `UpdateTargetTimeframeMetrics()`.
3. **250 ms DirectX Render Throttle:** Graphic object updates (`RenderWidget()` + `ChartRedraw(0)`) execute strictly at most once every `250 ms` via `GetTickCount64()`.
4. **Clean Multi-Instance Exit:** `OnDeinit()` kills the timer and runs `ObjectsDeleteAll(0, g_prefix); ChartRedraw(0);`, removing strictly the objects belonging to that widget instance.

---

## 5. Parameters Reference

### === Heads-Up Display & Timeframe Settings ===

- **`InpTimeframe`** (*default: `PERIOD_CURRENT`*): Calculation timeframe (`PERIOD_CURRENT` or higher HTF).
- **`InpEvalBar`** (*default: `CORR_WIDGET_BAR_LIVE`*): Selects `CORR_WIDGET_BAR_LIVE` or `CORR_WIDGET_BAR_CLOSED`.
- **`InpMaxBars`** (*default: `1000`*): Synchronization horizon depth (minimum enforced: `200`).
- **`InpRefreshSeconds`** (*default: `2`*): Background `OnTimer` sync interval in seconds (minimum: `1`).
- **`InpInstanceID`** (*default: `1`*): Unique integer identifier allowing multiple widgets on the same chart.

### === Cross-Asset Correlation Settings ===

- **`InpBenchmarkSym`** (*default: `"US500"`*): Any valid broker symbol used as benchmark (e.g., `"US500"`, `"USTEC"`, `"VIX"`, `"BTCUSD"`).
- **`InpCorrPeriod`** (*default: `20`*): Rolling observation window (minimum: `3`).
- **`InpSyncMode`** (*default: `CORR_SYNC_ACTIVE_OVERLAP`*): Selects `CORR_SYNC_ACTIVE_OVERLAP`, `CORR_SYNC_COMMON_BRIDGE`, or `CORR_SYNC_TIME_HOLD`.
- **`InpDataMode`** (*default: `CA_CORR_LOG_RETURNS`*): Selects `CA_CORR_LOG_RETURNS` or `CA_CORR_RAW_PRICE`.
- **`InpInvertBench`** (*default: `false`*): Multiplies benchmark series by `-1.0` (`(Inv)` label appended in Benchmark cell).

### === Thresholds, Placement & Visuals (Pixels) ===

- **`InpStrongLevel`** (*default: `0.70`*) / **`InpWeakLevel`** (*default: `0.30`*): Correlation zone thresholds (`0.0 <= Weak <= Strong <= 1.0`).
- **`InpTableX`** (*default: `20`*) / **`InpTableY`** (*default: `30`*): Bottom-left pixel offset (`CORNER_LEFT_LOWER`, header sits at `InpTableY + 24`).
- **`InpFontSize`** (*default: `9`*): `Trebuchet MS` font size.
- **`InpHeaderBG`**, **`InpHeaderText`**, **`InpSymBG`**, **`InpSymText`**, **`InpColorNeutralBG`**, **`InpColorNeutralTx`**, **`InpColorPosNorm`**, **`InpColorPosStrong`**, **`InpColorNegNorm`**, **`InpColorNegHigh`**: Full cell background and text color customization.

---

## 6. Quantitative Trading Playbooks

```text
┌────────────────────────────────────────────────────────────────────────┐
│                  CORRELATION WIDGET PRO PLAYBOOKS                      │
├────────────────────────────────────────────────────────────────────────┤
│ 1. Stacked Multi-Benchmark:  Attach Instance 1 (vs US500, Y=30) +      │
│                              Instance 2 (vs VIX, Y=85) on same chart.  │
│ 2. Subwindow-Free Monitoring:Keep chart clean for price action while   │
│                              watching real-time index linkage in HUD.  │
│ 3. Decoupling Warning:       White/Gray cell (-0.30 < r < +0.30) alerts│
│                              that benchmark-driven signals are invalid.│
│ 4. Dual-Timeframe Radar:     Combine M15 live HUD with D1 closed HUD   │
│                              to confirm intraday vs macro alignment.   │
└────────────────────────────────────────────────────────────────────────┘
```

### 6.1. Playbook 1: Stacked Multi-Benchmark HUD Radar

- **Setup:** Attach two instances on `DE40` or `NVDA` (`M15`):
  - Instance 1 (`InpBenchmarkSym = "US500"`, `InpTableY = 30`, `InpInstanceID = 1`)
  - Instance 2 (`InpBenchmarkSym = "VIX"`, `InpTableY = 85`, `InpInstanceID = 2`)
- **Logic:** Because `g_prefix` encodes both `InpBenchmarkSym` and `InpInstanceID`, both HUD bars stack cleanly—letting you confirm simultaneous `US500` positive alignment (`clrDodgerBlue`) and `VIX` negative stress alignment (`clrCrimson`) without sacrificing subwindow height.

### 6.2. Playbook 2: Cross-Asset Breakout Gatekeeping

- **Logic:** Before trading an index-correlated breakout on `DE40` or `SAP` triggered by a `US500` move, verify the Correlation cell reads Green (`>= 0.30`) or Blue (`>= 0.70`). If the cell turns White/Gray (`< 0.30`), local European news is overriding US index direction—suppress index-following trades.

### 6.3. Playbook 3: Daily (`D1`) Closed-Bar Macro Context

- **Setup:** Set `InpTimeframe = PERIOD_D1`, `InpEvalBar = CORR_WIDGET_BAR_CLOSED`, `InpSyncMode = CORR_SYNC_TIME_HOLD`.
- **Logic:** Displays a stable `[C]` daily correlation badge in the bottom-left corner of your intraday execution chart.

> **Risk & Testing Disclaimer:** This HUD widget renders statistical Pearson correlation telemetry strictly for analytical and research purposes. It does not guarantee profitability or risk-free trading. All trading decisions and strategies guided by these metrics require thorough out-of-sample validation and forward testing; historical backtest results do not guarantee future performance.

---

## 7. Graphical Object Map & Programmatic Control

Because **Correlation Widget Pro** is a pure chart HUD (`#property indicator_buffers 0`, `#property indicator_plots 0`), telemetry is rendered via raster-shielded flat buttons rather than `iCustom()` data buffers.

### Deterministic Object Namespace & Z-Order Map

All objects share the instance-isolated prefix:
`CRW_<ChartID>_<EnumToString(CalcTimeframe)>_<BenchmarkSym>_<CorrPeriod>_<InstanceID>_`

| Cell Role | Raster Shield (`Z=99`, `OBJ_RECTANGLE_LABEL`) | Foreground Button (`Z=100`, `OBJ_BUTTON`) | Coordinates `(X, Y, W, H)` |
| :--- | :--- | :--- | :--- |
| **Header: Symbol** | `<prefix>S_H_Sym` | `<prefix>B_H_Sym` | `(X, Y + 24, 110, 22)` |
| **Header: Benchmark** | `<prefix>S_H_Bench` | `<prefix>B_H_Bench` | `(X + 112, Y + 24, 120, 22)` |
| **Header: Correlation** | `<prefix>S_H_Corr` | `<prefix>B_H_Corr` | `(X + 234, Y + 24, 105, 22)` |
| **Data: Symbol** | `<prefix>S_SymLbl` | `<prefix>B_SymLbl` | `(X, Y, 110, 22)` |
| **Data: Benchmark** | `<prefix>S_BenchLbl` | `<prefix>B_BenchLbl` | `(X + 112, Y, 120, 22)` |
| **Data: Correlation** | `<prefix>S_Corr` | `<prefix>B_Corr` | `(X + 234, Y, 105, 22)` |

### Programmatic Attachment & Cell Inspection Snippet (MQL5)

```mql5
//--- Example: Programmatically attach Correlation Widget Pro to the active chart
int hud_handle = iCustom(_Symbol, _Period, "Correlation_Widget_Pro",
                         PERIOD_CURRENT,             // InpTimeframe
                         CORR_WIDGET_BAR_LIVE,       // InpEvalBar
                         1000,                       // InpMaxBars
                         2,                          // InpRefreshSeconds
                         1,                          // InpInstanceID
                         "US500",                    // InpBenchmarkSym
                         20,                         // InpCorrPeriod
                         CORR_SYNC_ACTIVE_OVERLAP,   // InpSyncMode
                         CA_CORR_LOG_RETURNS,        // InpDataMode
                         false                       // InpInvertBench
                         // ... visual parameters fall back to defaults
                        );

if(hud_handle != INVALID_HANDLE)
   ChartIndicatorAdd(0, 0, hud_handle);

//--- Optional: Read rendered correlation string from foreground cell
string corr_obj = StringFormat("CRW_%I64d_%s_%s_%d_%d_B_Corr",
                               ChartID(), EnumToString(_Period), "US500", 20, 1);
if(ObjectFind(0, corr_obj) >= 0)
  {
   string corr_txt = ObjectGetString(0, corr_obj, OBJPROP_TEXT);
   // Returns formatted correlation string (e.g., "0.604") or "Sync..."
  }
```
