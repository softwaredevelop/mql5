# V-Score Dual Dashboard Pro (v4.00)

## Institutional 4-Corner Multi-Asset Dual-Horizon V-Score Thermal Scanner & Widget

**Enterprise UI Edition — Group Title Headers, 1-Row Chart Widget Mode, 7-Zone Super-Thermal Matrix & DirectX Shields for MetaTrader 5*

---

## 1. Executive Summary & Clean-Slate Architecture

**V-Score Dual Dashboard Pro (v4.00)** is a dual-horizon Volume-Weighted Z-Score (**V-Score**) scanner and on-chart telemetry panel. It simultaneously evaluates **Slot 1 (Tactical Flow)**—such as Session VWAP on `M15`—and **Slot 2 (Strategic Context)**—such as Weekly VWAP on `H1`—across a customizable watchlist or directly on the active chart symbol.

Modernized in **v4.00** to unify the visual and architectural standards of the entire Pro Dashboard Suite, it introduces **4-corner anchoring**, an optional **Group Title Header Bar** (`InpShowTitleHeader`) for separating categorized multi-panel watchlists (`Forex`, `Indices`, `Equities`, `Crypto`), full **column/row sizing controls**, seamless border-matched flat buttons shielded against DirectX semi-transparency bleed, `SYMBOL_VOLUME_LIMIT` real-vs-tick volume arbitration, and **Single-Row Widget Mode** when `InpMaxSymbols = 1` with empty `InpCustomSymbols`:

```text
┌────────────────────────────────────────────────────────────────────────┐
│           V-SCORE DUAL DASHBOARD PRO ARCHITECTURAL OVERVIEW            │
├────────────────────────────────────────────────────────────────────────┤
│ 1. Dual Mode (Dash / Widget)  • InpMaxSymbols > 1: Multi-Asset Scanner │
│                               • InpMaxSymbols = 1 & Empty CSV: Active  │
│                                 Chart Symbol Widget (_Symbol lock)     │
├────────────────────────────────────────────────────────────────────────┤
│ 2. Optional Group Title Bar   • Full-width TitleHeader above Column    │
│    & Multi-Instance ID          Headers; isolated via VSD_<Chart>_<ID> │
├────────────────────────────────────────────────────────────────────────┤
│ 3. 4-Corner Exact Geometry    • Supports Top-Left, Bottom-Left,        │
│    & Full Sizing Controls       Top-Right & Bottom-Right + Width/Height│
├────────────────────────────────────────────────────────────────────────┤
│ 4. 7-Zone Super-Thermal Matrix• Symmetrical Sigma palette (>= +2.5 to  │
│    (3-Decimal Precision)        <= -2.5) with configurable InpDecimals │
├────────────────────────────────────────────────────────────────────────┤
│ 5. Seamless DirectX Shields   • OBJ_RECTANGLE_LABEL (Z=99) behind      │
│    & 1-Click Chart Switching    BORDER_FLAT OBJ_BUTTON (Z=100)         │
└────────────────────────────────────────────────────────────────────────┘
```

---

## 2. Mathematical Foundations & 4-Corner Coordinate Geometry

```text
   WATCHLIST / ACTIVE SYMBOL (_Symbol)
                  │
                  ├──> Slot 1: Dynamic Anchor Lookback ──> CVScoreCalculator
                  └──> Slot 2: Dynamic Anchor Lookback ──> CVScoreCalculator
                  │
                  ▼
      V-Score = (Price - VWAP_reset) / StDev_VWAP(period)
      ──> 7-Zone Super-Thermal Matrix & 4-Corner Shielded Grid (250 ms)
```

### 2.1. Dynamic Anchor Lookback, Volume Arbitration & V-Score

For each asset and slot (`tf`, `reset`, `period`), `GetVScoreValue()` dynamically computes the exact history depth required to span the selected VWAP anchor (`PERIOD_SESSION`: `86400/tf_sec + 20`, `PERIOD_WEEK`: `7*86400/tf_sec + 50`, `PERIOD_MONTH`: `31*86400/tf_sec + 100`, `PERIOD_CUSTOM_SESSION`: `86400/tf_sec + 20`, capped at `3000` bars).

Volume routing validates broker capability via `SymbolInfoDouble(symbol, SYMBOL_VOLUME_LIMIT)`: if real volume is supported (`> 0`) and `CopyRealVolume()` succeeds, real volume is used; otherwise it falls back cleanly to `tick_volume`. A stack-allocated `CVScoreCalculator` computes:

$$\text{V-Score}_t = \frac{P_t - \text{VWAP}_t}{\sigma_{\text{VWAP}, t}}$$

supporting both `CANDLE_STANDARD` and `CANDLE_HEIKIN_ASHI` candle sources with configurable timezone shift (`InpTzShift`) and custom session windows.

### 2.2. Exact 4-Corner Coordinate Equations

Let $W_{\text{sym}} = \text{InpColSymWidth}$, $W_v = \text{InpColValWidth}$, $H = \text{InpRowHeight}$, $G = \text{InpGap}$, $\text{step}_y = H + G$, and $\text{total\_w} = W_{\text{sym}} + 2 W_v + 2 G$:

- **Horizontal Column Offsets ($x_{\text{sym}}, x_{s1}, x_{s2}$):**
  - **Left Corners (`VSD_TOP_LEFT`, `VSD_BOTTOM_LEFT`):**
    $$x_{\text{sym}} = X, \qquad x_{s1} = X + W_{\text{sym}} + G, \qquad x_{s2} = X + W_{\text{sym}} + W_v + 2G$$
  - **Right Corners (`VSD_TOP_RIGHT`, `VSD_BOTTOM_RIGHT`):**
    $$x_{\text{sym}} = X + \text{total\_w}, \qquad x_{s1} = X + 2W_v + G, \qquad x_{s2} = X + W_v$$

- **Vertical Row Offsets ($y$):**
  - **Top Corners (`VSD_TOP_LEFT`, `VSD_TOP_RIGHT`):**
    `title_y = Y`, `col_hdr_y = InpShowTitleHeader ? (Y + step_y) : Y`, `row_y(r) = col_hdr_y + (r + 1) * step_y`.
  - **Bottom Corners (`VSD_BOTTOM_LEFT`, `VSD_BOTTOM_RIGHT`):**
    `row_y(r) = Y + (N - 1 - r) * step_y`, `col_hdr_y = Y + N * step_y`, `title_y = Y + (N + 1) * step_y`.

---

## 3. Super-Thermal Palette & Configuration Matrices

### 3.1. Symmetrical 7-Zone Super-Thermal Sigma Palette

| Zone | Sigma Condition | Background Color | Text Color | Quantitative Interpretation |
| :---: | :--- | :---: | :---: | :--- |
| **Bull Extreme** | $\text{V-Score} \ge +2.5\sigma$ | `clrMidnightBlue` | `clrWhite` | Extreme bullish exhaustion / overextension |
| **Bull Climax** | $+2.0\sigma \le \text{V-Score} < +2.5\sigma$ | `clrDeepSkyBlue` | `clrWhite` | Bullish statistical climax |
| **Bull Flow** | $+1.5\sigma \le \text{V-Score} < +2.0\sigma$ | `clrLightSkyBlue` | `clrBlack` | Bullish directional expansion |
| **Neutral Range** | $-1.5\sigma < \text{V-Score} < +1.5\sigma$ | `clrWhite` | `clrDarkGray` | Equilibrium / Intra-value noise |
| **Bear Flow** | $-2.0\sigma < \text{V-Score} \le -1.5\sigma$ | `clrCoral` | `clrBlack` | Bearish directional expansion |
| **Bear Climax** | $-2.5\sigma < \text{V-Score} \le -2.0\sigma$ | `clrOrangeRed` | `clrWhite` | Bearish statistical climax |
| **Bear Extreme** | $\text{V-Score} \le -2.5\sigma$ | `clrDarkRed` | `clrWhite` | Extreme bearish capitulation floor |
| **Synchronizing** | `EMPTY_VALUE` | `clrWhite` | `clrSilver` | Displays `"Sync..."` while multi-symbol history downloads |

### 3.2. Asset Selection & Anchor Modes

| Setting | Condition / Option | Operational Behavior |
| :--- | :--- | :--- |
| `InpCustomSymbols` | Non-empty CSV (`"EURUSD,GBPUSD,..."`) | Validates `SYMBOL_EXIST`, enables via `SymbolSelect()`, displays up to `InpMaxSymbols`. |
| `InpCustomSymbols` | Empty (`""`) and `InpMaxSymbols == 1` | **Widget Mode:** Automatically locks to the active chart symbol (`_Symbol`). |
| `InpCustomSymbols` | Empty (`""`) and `InpMaxSymbols > 1` | **Dashboard Mode:** Mirrors active Market Watch symbols up to `InpMaxSymbols` and auto-updates on changes. |
| `InpShowTitleHeader` | `true` / `false` | Renders optional full-width `InpTitleText` group header bar directly above column headers. |
| `InpAnchorCorner` | `VSD_TOP_LEFT`, `BOTTOM_LEFT`, `TOP_RIGHT`, `BOTTOM_RIGHT` | Anchors panel cleanly to any chart corner with consistent left-to-right columns. |

---

## 4. Synchronization, Throttling & 1-Click Switching Protocol

1. **250 ms DirectX Throttling & Reentrancy Guard:** `OnCalculate()` throttles `RenderDashboard()` to at most once every `250 ms` via `GetTickCount64()`, while `g_updating` prevents overlapping redraws. `OnTimer()` ensures continuous synchronization across off-hours and initial downloads.
2. **Live Market Watch & Widget Auto-Sync:** Inside `OnCalculate()`, the indicator detects Market Watch size changes (in Dashboard mode) or external `_Symbol` changes (in 1-Row Widget mode), automatically rebuilding `g_symbols[]` and redrawing cleanly.
3. **Dual-Layer 1-Click Chart Switching (`OnChartEvent`):** Clicking either the foreground `B__SymBtn_<sym>` button or its underlying `S__SymBtn_<sym>` shield resets `OBJPROP_STATE = false` immediately and invokes `ChartSetSymbolPeriod(0, target_symbol, _Period)`. Clicking non-switcher cells (`TitleHeader`, column headers, V-Score cells) cleanly resets button state without altering the chart.
4. **Clean Exit & Multi-Instance Isolation:** Every object sets `OBJPROP_HIDDEN = true` and `OBJPROP_SELECTABLE = false`. `OnDeinit()` kills the timer and deletes strictly objects prefixed by `VSD_<ChartID>_<InpInstanceID>_`.

---

## 5. Parameters Reference

### === Asset Selection Settings ===

- **`InpCustomSymbols`** (*default: `""`*): Comma-separated custom symbol list; leave empty to scan Market Watch (or lock to `_Symbol` when `InpMaxSymbols == 1`).
- **`InpMaxSymbols`** (*default: `15`*): Maximum displayed rows (`1` activates Single-Row Chart Widget mode when `InpCustomSymbols` is empty).
- **`InpRefreshSeconds`** (*default: `3`*): Background `OnTimer` fallback interval in seconds (minimum: `1`).
- **`InpInstanceID`** (*default: `1`*): Unique integer identifier allowing multiple categorized V-Score panels simultaneously on one chart.

### === Slot 1: Tactical Flow & Slot 2: Strategic Context ===

- **`InpSlot1Label`** (*default: `"Daily"`*) / **`InpSlot2Label`** (*default: `"Weekly"`*): Custom column header labels.
- **`InpSlot1TF`** (*default: `PERIOD_M15`*) / **`InpSlot2TF`** (*default: `PERIOD_H1`*): Evaluation timeframes.
- **`InpSlot1Reset`** (*default: `PERIOD_SESSION`*) / **`InpSlot2Reset`** (*default: `PERIOD_WEEK`*): VWAP anchor reset periods (`SESSION`, `WEEK`, `MONTH`, `CUSTOM_SESSION`).
- **`InpSlot1Period`** (*default: `20`*) / **`InpSlot2Period`** (*default: `20`*): Volatility lookback periods (minimum: `2`).

### === Calculation & Session Settings ===

- **`InpVolumeType`** (`VOLUME_TICK`), **`InpCandleSource`** (`CANDLE_STANDARD` / `CANDLE_HEIKIN_ASHI`), **`InpTzShift`** (`0`), **`InpCustomSessionStart`** (`"09:30"`), **`InpCustomSessionEnd`** (`"16:00"`).

### === Indicator Levels (Sigma Units) ===

- **`InpLevelFlowHigh`** (`1.5`), **`InpLevelFlowLow`** (`-1.5`), **`InpLevelClimaxHigh`** (`2.0`), **`InpLevelClimaxLow`** (`-2.0`), **`InpLevelExtremeHigh`** (`2.5`), **`InpLevelExtremeLow`** (`-2.5`).

### === Placement, Group Header & Sizing (Pixels) ===

- **`InpAnchorCorner`** (*default: `VSD_TOP_LEFT`*): Selects `VSD_TOP_LEFT`, `VSD_BOTTOM_LEFT`, `VSD_TOP_RIGHT`, or `VSD_BOTTOM_RIGHT`.
- **`InpTableX`** (`20`) / **`InpTableY`** (`50`), **`InpColSymWidth`** (`100`), **`InpColValWidth`** (`95`), **`InpRowHeight`** (`22`), **`InpGap`** (`2`), **`InpFontSize`** (`9`), **`InpDecimals`** (`3`).
- **`InpShowTitleHeader`** (*default: `false`*) / **`InpTitleText`** (*default: `"V-Score Group"`*): Enables and titles the optional group header bar above the column headers.

### === Visual Theme Colors ===

- **`InpTitleBG`** (`clrMidnightBlue`), **`InpTitleTextCol`** (`clrWhite`), **`InpHeaderBG`** (`clrDarkSlateGray`), **`InpHeaderTextCol`** (`clrWhite`), **`InpActiveSymBG`** (`clrSteelBlue`), **`InpActiveSymText`** (`clrWhite`), **`InpSymBG`** (`clrLightGray`), **`InpSymText`** (`clrBlack`).

---

## 6. Quantitative Trading Playbooks

```text
┌────────────────────────────────────────────────────────────────────────┐
│                 V-SCORE DUAL DASHBOARD PRO PLAYBOOKS                   │
├────────────────────────────────────────────────────────────────────────┤
│ 1. Categorized Multi-Panels:  Run Instance 1 ("Forex", Top-Left) and   │
│                               Instance 2 ("Indices", Top-Right) cleanly│
│ 2. 1-Row Chart Widget Mode:   Set InpMaxSymbols=1, Empty CSV, Bottom-L │
│                               for a live tactical+strategic chart HUD. │
│ 3. Dual-Horizon Confluence:   Fade Extreme (>= +2.5) Daily V-Score when│
│                               Weekly V-Score also hits Climax (>= +2.0)│
│ 4. Mean-Reversion Timing:     Enter pullbacks when Tactical Flow hits  │
│                               -1.5..-2.0 while Weekly stays +1.5..+2.0.│
└────────────────────────────────────────────────────────────────────────┘
```

### 6.1. Playbook 1: Categorized Asset-Group Dashboards

- **Setup:**
  - Instance 1: `InpCustomSymbols = "EURUSD,GBPUSD,AUDUSD,NZDUSD,USDJPY,USDCHF,USDCAD"`, `InpShowTitleHeader = true`, `InpTitleText = "Forex Majors"`, `InpAnchorCorner = VSD_TOP_LEFT`, `InpInstanceID = 1`.
  - Instance 2: `InpCustomSymbols = "US500,USTEC,DE40,XAUUSD,BTCUSD"`, `InpShowTitleHeader = true`, `InpTitleText = "Indices & Macro"`, `InpAnchorCorner = VSD_TOP_RIGHT`, `InpInstanceID = 2`.
- **Logic:** Separates uncorrelated asset classes into clean, titled scanners with independent 1-click navigation.

### 6.2. Playbook 2: Single-Row Active Chart Widget (`InpMaxSymbols = 1`)

- **Setup:** Set `InpCustomSymbols = ""`, `InpMaxSymbols = 1`, `InpAnchorCorner = VSD_BOTTOM_LEFT`, `InpTableY = 30`.
- **Logic:** Locks automatically onto whichever symbol is currently open (`_Symbol`), acting as a compact 1-row dual-timeframe V-Score HUD without cluttering the chart.

### 6.3. Playbook 3: Tactical Pullback Inside Strategic Trend

- **Logic:** When Strategic Context (`Slot 2`, Weekly) is LightSkyBlue/DeepSkyBlue (`+1.5 .. +2.5`), wait for Tactical Flow (`Slot 1`, Daily) to dip into Coral (`-1.5 .. -2.0`) and click `_SymBtn_` to execute a trend-aligned mean-reversion entry.

> **Risk & Testing Disclaimer:** This dashboard scanner calculates Volume-Weighted Z-Score statistics strictly for analytical and research purposes. It does not guarantee profitability or risk-free trading. All trading decisions, mean-reversion fades, and automated systems guided by these metrics require thorough out-of-sample validation and forward testing; historical backtest results do not guarantee future performance.

---

## 7. Graphical Object Map & Programmatic Control

Because **V-Score Dual Dashboard Pro** is a pure chart interface (`#property indicator_buffers 0`, `#property indicator_plots 0`), telemetry is rendered via raster-shielded flat buttons.

### Deterministic Object Namespace & Z-Order Map

All objects share the instance-isolated prefix:
`VSD_<ChartID>_<InpInstanceID>_`

| Cell Role | Raster Shield (`Z=99`, `OBJ_RECTANGLE_LABEL`) | Foreground Button (`Z=100`, `OBJ_BUTTON`) | Width |
| :--- | :--- | :--- | :---: |
| **Optional Group Title** | `<prefix>S_TitleHeader` | `<prefix>B_TitleHeader` | `total_w` |
| **Header: Symbol** | `<prefix>S_H_Sym` | `<prefix>B_H_Sym` | `InpColSymWidth` |
| **Header: Slot 1** | `<prefix>S_H_S1` | `<prefix>B_H_S1` | `InpColValWidth` |
| **Header: Slot 2** | `<prefix>S_H_S2` | `<prefix>B_H_S2` | `InpColValWidth` |
| **Row `r`: Switcher** | `<prefix>S__SymBtn_<sym>` | `<prefix>B__SymBtn_<sym>` | `InpColSymWidth` |
| **Row `r`: Slot 1 Cell** | `<prefix>S_Slot1_<sym>` | `<prefix>B_Slot1_<sym>` | `InpColValWidth` |
| **Row `r`: Slot 2 Cell** | `<prefix>S_Slot2_<sym>` | `<prefix>B_Slot2_<sym>` | `InpColValWidth` |

### Programmatic Attachment Snippet (MQL5)

```mql5
//--- Example: Attach a Bottom-Left 1-Row Active Chart V-Score Widget
int vsd_handle = iCustom(_Symbol, _Period, "VScore_Dual_Dashboard_Pro",
                         "",                  // InpCustomSymbols (Empty + Max=1 -> Active Chart)
                         1,                   // InpMaxSymbols
                         3,                   // InpRefreshSeconds
                         1,                   // InpInstanceID
                         "Daily",             // InpSlot1Label
                         PERIOD_M15,          // InpSlot1TF
                         PERIOD_SESSION,      // InpSlot1Reset
                         20,                  // InpSlot1Period
                         "Weekly",            // InpSlot2Label
                         PERIOD_H1,           // InpSlot2TF
                         PERIOD_WEEK,         // InpSlot2Reset
                         20                   // InpSlot2Period
                         // ... remaining parameters fall back to defaults
                        );

if(vsd_handle != INVALID_HANDLE)
   ChartIndicatorAdd(0, 0, vsd_handle);
```
