# FX Beta & Alpha Widget Pro (v2.00)

## Institutional On-Chart FX Beta & FX Alpha Heads-Up Display (HUD)

**Enterprise Ultra Edition — Persistent Chan O(1) Engines, DirectX Anti-Bleed Shields & Multi-Instance Isolation for MetaTrader 5*

---

## 1. Executive Summary & Clean-Slate Architecture

**FX Beta & Alpha Widget Pro (v2.00)** is a lightweight, zero-buffer (`indicator_buffers 0`) on-chart Heads-Up Display (HUD) anchored to the lower-left chart corner (`CORNER_LEFT_LOWER`). It unifies **FX Beta Pro (v2.00)** and **FX Alpha Pro (v2.00)** into a compact 3-column live telemetry bar (`Symbol (TF) | FX Beta | FX Alpha`) evaluated against the **Equal-Weighted 7-Pair G8 USD Index**.

Modernized far beyond legacy polling widgets that re-instantiate calculators and copy hundreds of bars on every refresh, **FX Beta & Alpha Widget Pro** runs persistent global engine instances (`CFXBetaCalculator` and `CFXAlphaCalculator`), decouples $O(1)$ mathematical state updates from a **250 ms DirectX rendering throttle**, and shields every flat button behind a solid `OBJ_RECTANGLE_LABEL` raster layer:

```text
┌────────────────────────────────────────────────────────────────────────┐
│            FX BETA & ALPHA WIDGET PRO ARCHITECTURAL OVERVIEW           │
├────────────────────────────────────────────────────────────────────────┤
│ 1. Persistent Chan O(1)       • Maintains live CFXBetaCalculator and   │
│    Engines (Zero Re-Alloc)      CFXAlphaCalculator instances in memory │
├────────────────────────────────────────────────────────────────────────┤
│ 2. Decoupled Render Throttle  • Math updates in O(1) per tick; GUI     │
│    (250 ms DirectX Guard)       object updates & ChartRedraw >= 250 ms │
├────────────────────────────────────────────────────────────────────────┤
│ 3. DirectX Anti-Bleed Shields • OBJ_RECTANGLE_LABEL (Z-Order 99) behind│
│                                 every BORDER_FLAT OBJ_BUTTON (Z=100)   │
├────────────────────────────────────────────────────────────────────────┤
│ 4. Multi-Instance Isolation   • Deterministic namespace combining      │
│                                 ChartID, TF, Periods, and InpInstanceID│
├────────────────────────────────────────────────────────────────────────┤
│ 5. Live vs. Closed Evaluation • WIDGET_BAR_LIVE (real-time forming bar)│
│                               • WIDGET_BAR_CLOSED (non-repainting [C]) │
└────────────────────────────────────────────────────────────────────────┘
```

---

## 2. Mathematical Foundations: Unified Beta & Alpha Telemetry

```text
               ACTIVE SYMBOL (_Symbol) + 7-PAIR EW-USD BASKET
                                     │
         ┌───────────────────────────┴───────────────────────────┐
         ▼                                                       ▼
  CFXBetaCalculator (v2.00)                              CFXAlphaCalculator (v2.00)
  β = Cov(X, Y_orient) / Var(X)                          α = (mean_Y - β_raw * mean_X) * sign
  Chan O(1) Update on Live Ticks                         Cum% / bps / Noise-Normalized t-Stat
         │                                                       │
         └───────────────────────────┬───────────────────────────┘
                                     ▼
         Target Bar Index = Live (count - 1) or Closed (count - 2)
         ──> 5-Zone Thermal HUD Cell Rendering (Throttled >= 250 ms)
```

### 2.1. Core Metrics Computed in Real Time

Over rolling log-return windows $N_\beta = \text{InpBetaPeriod}$ and $N_\alpha = \text{InpAlphaPeriod}$ against the Equal-Weighted 7-Pair G8 USD Index ($X_t = \ln(B_t / B_{t-1})$):

1. **FX Beta ($\beta_t$):**
   $$\beta_t = \frac{\sum_{j=0}^{N_\beta-1} (X_{t-j} - \bar{X}_t)(Y_{\text{orient}, t-j} - \bar{Y}_{\text{orient}, t})}{\sum_{j=0}^{N_\beta-1} (X_{t-j} - \bar{X}_t)^2}$$
   where $Y_{\text{orient}, t} = \text{sign} \cdot \ln(P_t / P_{t-1})$ applies automatic USD Base/Quote orientation when `InpOrientMode = FX_ORIENT_ALIGNED`.

2. **FX Alpha ($\alpha_t$):**
   $$\alpha_{\text{bar}, t} = \left(\bar{Y}_t - \beta_{\text{raw}, t} \bar{X}_t\right) \cdot \text{output\_sign}$$
   Formatted according to `InpScaleMode`:
   - `ALPHA_SCALE_CUM_PCT`: $100.0 \cdot N_\alpha \cdot \alpha_{\text{bar}, t}$ (3 decimals, `%`)
   - `ALPHA_SCALE_BPS_BAR`: $10000.0 \cdot \alpha_{\text{bar}, t}$ (3 decimals, `bps`)
   - `ALPHA_SCALE_TSTAT_IR`: $(\alpha_{\text{bar}, t} \cdot \sqrt{N_\alpha}) / \sigma_{\varepsilon, t}$ (2 decimals, noise-normalized t-Statistic)

### 2.2. Live vs. Closed Bar Evaluation (`InpEvalBar`)

- **`WIDGET_BAR_LIVE` (Default):** Reads index `count - 1`, updating intra-bar via Chan’s $O(1)$ parallel moments identity. Ideal for watching real-time factor alignment unfold during active sessions.
- **`WIDGET_BAR_CLOSED`:** Reads index `count - 2` (the last finalized closed bar) and appends `[C]` to the header column (`Symbol (M15) [C]`). Values remain strictly immutable until bar close.

---

## 3. HUD Color Polarity & Configuration Matrices

### 3.1. Unified 5-Zone Thermal HUD Cell Palette

Both `RenderBetaCell()` and `RenderAlphaCell()` apply a symmetric 5-zone color matrix using their respective thresholds (`InpLowBetaLvl / InpHighBetaLvl` and `InpLowAlphaLvl / InpHighAlphaLvl`):

| Zone | Beta Condition | Alpha Condition | Background Color | Text Color | Interpretation |
| :---: | :--- | :--- | :---: | :---: | :--- |
| **Strong Positive** | $\beta \ge +L_{\text{high}}$ | $\alpha \ge +A_{\text{high}}$ | `clrDodgerBlue` | `clrWhite` | High-Beta Leader / Strong Positive Alpha |
| **Moderate Positive** | $+L_{\text{low}} \le \beta < +L_{\text{high}}$ | $+A_{\text{low}} \le \alpha < +A_{\text{high}}$ | `clrMediumSeaGreen` | `clrWhite` | Normal Positive Beta / Moderate Positive Alpha |
| **Neutral / Noise** | $-L_{\text{low}} < \beta < +L_{\text{low}}$ | $-A_{\text{low}} < \alpha < +A_{\text{low}}$ | `clrWhite` | `clrDarkGray` | Decoupled Beta / Benchmark-Pure Noise |
| **Moderate Negative** | $-L_{\text{high}} < \beta \le -L_{\text{low}}$ | $-A_{\text{high}} < \alpha \le -A_{\text{low}}$ | `clrCoral` | `clrWhite` | Moderate Inverse Beta / Moderate Negative Alpha |
| **Strong Negative** | $\beta \le -L_{\text{high}}$ | $\alpha \le -A_{\text{high}}$ | `clrCrimson` | `clrWhite` | Strong Inverse Beta / Strong Negative Alpha |
| **Synchronizing** | `EMPTY_VALUE` | `EMPTY_VALUE` | `clrWhite` | `clrSilver` | Displays `"Sync..."` while multi-symbol history loads |

*(Note: Alpha cells also prepend directional arrows `▲` for `val > 0`, `▼` for `val < 0`, and `■` for `val == 0`.)*

### 3.2. Widget Operation Modes

| Setting | Mode | Visual & Analytical Behavior |
| :--- | :--- | :--- |
| `InpEvalBar` | `WIDGET_BAR_LIVE` | Displays live forming candle metrics updated via Chan $O(1)$ math (header: `Symbol (TF)`). |
| `InpEvalBar` | `WIDGET_BAR_CLOSED` | Displays last finalized closed candle metrics (header: `Symbol (TF) [C]`). |
| `InpTimeframe` | `PERIOD_CURRENT` | Runs directly on `OnCalculate` chart arrays (`time[]`, `close[]`). |
| `InpTimeframe` | `PERIOD_M15` .. `PERIOD_MN1` | Projects higher-timeframe Beta/Alpha HUD onto the execution chart (`H1`/`H4` macro radar). |

---

## 4. Synchronization, Throttling & Multi-Instance Protocol

1. **Non-Blocking Startup & Background Daemon:** `OnInit()` validates inputs, creates the deterministic object prefix, initializes both engines, draws the initial `"Sync..."` placeholder immediately, and starts `EventSetTimer(InpRefreshSeconds)`.
2. **Continuous $O(1)$ Math vs. 250 ms UI Throttle:**
   - On every incoming tick, `OnCalculate()` keeps `g_beta_calc` and `g_alpha_calc` synchronized in $O(1)$ time (ensuring bar transitions are never skipped).
   - Graphic updates (`RenderWidget()` + `ChartRedraw(0)`) execute strictly at most once every `250 ms` via `GetTickCount64()` gating—preventing DirectX pipeline stalls even across 14+ simultaneous chart windows.
3. **Off-Hours / HTF Fallback:** `OnTimer()` calls `UpdateTargetTimeframeMetrics()` and refreshes the HUD automatically during asynchronous broker history downloads or low-tick periods.
4. **Clean Multi-Instance Exit:** `OnDeinit()` kills the timer and runs `ObjectsDeleteAll(0, g_prefix); ChartRedraw(0);`, removing strictly the objects owned by that widget instance without touching user drawings or companion widgets.

---

## 5. Parameters Reference

### === Heads-Up Display & Timeframe Settings ===

- **`InpTimeframe`** (*default: `PERIOD_CURRENT`*): Calculation timeframe (`PERIOD_CURRENT` or higher HTF).
- **`InpEvalBar`** (*default: `WIDGET_BAR_LIVE`*): Selects `WIDGET_BAR_LIVE` (forming bar) or `WIDGET_BAR_CLOSED` (last closed bar).
- **`InpMaxBars`** (*default: `1000`*): Synchronization horizon depth (minimum enforced: `200`).
- **`InpRefreshSeconds`** (*default: `2`*): Background `OnTimer` sync interval in seconds (minimum enforced: `1`).
- **`InpInstanceID`** (*default: `1`*): Unique integer identifier allowing multiple HUD instances (e.g., `M15` and `H4`) on the same chart.

### === FX Beta Settings ===

- **`InpBetaPeriod`** (*default: `20`*): Rolling Beta lookback period (minimum: `3`).
- **`InpOrientMode`** (*default: `FX_ORIENT_ALIGNED`*): Selects `FX_ORIENT_ALIGNED` or `FX_ORIENT_RAW`.
- **`InpHighBetaLvl`** (*default: `1.00`*): High-Beta threshold (`clrDodgerBlue` / `clrCrimson`).
- **`InpLowBetaLvl`** (*default: `0.25`*): Neutral/decoupled threshold (`0.0 <= Low < High`).

### === FX Alpha Settings ===

- **`InpAlphaPeriod`** (*default: `20`*): Rolling Alpha lookback period (minimum: `4`).
- **`InpDirMode`** (*default: `ALPHA_DIR_CHART`*): Selects `ALPHA_DIR_CHART` or `ALPHA_DIR_VS_USD`.
- **`InpScaleMode`** (*default: `ALPHA_SCALE_CUM_PCT`*): Selects `ALPHA_SCALE_CUM_PCT`, `ALPHA_SCALE_BPS_BAR`, or `ALPHA_SCALE_TSTAT_IR`.
- **`InpHighAlphaLvl`** (*default: `0.25`*): Strong Alpha threshold (use `2.00` for `tStat`).
- **`InpLowAlphaLvl`** (*default: `0.05`*): Noise dead-zone threshold (use `0.50` for `tStat`).

### === Forex Basket Symbols (7-Pair Equal-Weighted USD) ===

- **`InpSymbolPrefix`** / **`InpSymbolSuffix`**: Broker affixes applied to all 7 basket symbols.
- **`InpSymEURUSD` .. `InpSymUSDCAD`**: Base names for the 7 major USD basket pairs.

### === Widget Placement & Visuals (Pixels) ===

- **`InpTableX`** (*default: `20`*): Horizontal offset from bottom-left chart corner in pixels.
- **`InpTableY`** (*default: `30`*): Vertical offset from bottom-left chart corner in pixels (header sits at `InpTableY + 24`).
- **`InpFontSize`** (*default: `9`*): `Trebuchet MS` font size for all cells.
- **`InpHeaderBG`**, **`InpHeaderText`**, **`InpSymBG`**, **`InpSymText`**, **`InpColorNeutralBG`**, **`InpColorNeutralTx`**, **`InpColorPosNorm`**, **`InpColorPosHigh`**, **`InpColorNegNorm`**, **`InpColorNegHigh`**: Full cell background and text color customization.

---

## 6. Quantitative Trading Playbooks

```text
┌────────────────────────────────────────────────────────────────────────┐
│                  FX BETA & ALPHA WIDGET PLAYBOOKS                      │
├────────────────────────────────────────────────────────────────────────┤
│ 1. Clean Chart Space:        Keep subwindows free for price/channels   │
│                              while monitoring Beta & Alpha live in HUD.│
│ 2. Dual-Horizon Stacking:    Attach Instance 1 (M15, Y=30) + Instance 2│
│                              (H4, Y=85) for instant MTF regime radar.  │
│ 3. Confluence Gatekeeping:   Blue Beta (>= 1.0) + Green/Blue Alpha     │
│                              confirms active leader momentum breakout. │
│ 4. Decoupled Warning:        Gray Beta (< 0.25) warns USD macro rules  │
│                              are temporarily inactive on this symbol.  │
└────────────────────────────────────────────────────────────────────────┘
```

### 6.1. Playbook 1: Dual-Timeframe Stacked HUD Radar

- **Setup:** Attach two instances on an `M15` chart:
  - Instance 1 (`InpTimeframe = PERIOD_CURRENT`, `InpTableY = 30`, `InpInstanceID = 1`)
  - Instance 2 (`InpTimeframe = PERIOD_H4`, `InpTableY = 85`, `InpInstanceID = 2`)
- **Logic:** Instantly inspect whether intraday factor sensitivity and excess return (`M15`) align with macro institutional flow (`H4`) without dedicating two separate oscillator subwindows.

### 6.2. Playbook 2: Breakout Quality Triage

- **Logic:** When a price breakout occurs in the direction of `EW-USD`:
  - **Ideal Setup:** `FX Beta` is Blue (`>= 1.00`) and `FX Alpha` (`ALPHA_DIR_CHART`) is Green/Blue in the breakout direction—confirming both high USD responsiveness and supportive idiosyncratic flow.
  - **Caution Setup:** `FX Beta` is Gray (`< 0.25`) or `FX Alpha` strongly opposes the trade (`Crimson` on a long breakout)—warning of counter-flow drag.

### 6.3. Playbook 3: Non-Repainting Closed-Bar Dashboard Monitoring

- **Setup:** Set `InpEvalBar = WIDGET_BAR_CLOSED` (`[C]` tag shown in header).
- **Logic:** Prevents visual flickers near threshold boundaries during volatile intra-bar ticks when making manual discretionary trade-gating decisions.

> **Risk & Testing Disclaimer:** This HUD widget presents mathematical regression metrics strictly for analytical and research purposes. It does not guarantee profitability or risk-free trading. All trading decisions and strategies guided by these metrics require thorough out-of-sample validation and forward testing; historical backtest results do not guarantee future performance.

---

## 7. Graphical Object Map & Programmatic Control

Because **FX Beta & Alpha Widget Pro** is a pure chart HUD (`#property indicator_buffers 0`, `#property indicator_plots 0`), it renders telemetry via chart objects rather than `iCustom()` data buffers. (For EA signal ingestion via `CopyBuffer()`, attach or instantiate `FX_Beta_Pro` and `FX_Alpha_Pro` directly.)

### Deterministic Object Namespace & Z-Order Map

All objects share the instance-isolated prefix:
`BAW_<ChartID>_<EnumToString(CalcTimeframe)>_<BetaPeriod>_<AlphaPeriod>_<InstanceID>_`

| Cell Role | Raster Shield (`Z=99`, `OBJ_RECTANGLE_LABEL`) | Foreground Button (`Z=100`, `OBJ_BUTTON`) | Coordinates `(X, Y, W, H)` |
| :--- | :--- | :--- | :--- |
| **Header: Symbol** | `<prefix>S_H_Sym` | `<prefix>B_H_Sym` | `(X, Y + 24, 110, 22)` |
| **Header: FX Beta** | `<prefix>S_H_Beta` | `<prefix>B_H_Beta` | `(X + 112, Y + 24, 90, 22)` |
| **Header: FX Alpha** | `<prefix>S_H_Alpha` | `<prefix>B_H_Alpha` | `(X + 204, Y + 24, 110, 22)` |
| **Data: Symbol** | `<prefix>S_SymLbl` | `<prefix>B_SymLbl` | `(X, Y, 110, 22)` |
| **Data: FX Beta** | `<prefix>S_Beta` | `<prefix>B_Beta` | `(X + 112, Y, 90, 22)` |
| **Data: FX Alpha** | `<prefix>S_Alpha` | `<prefix>B_Alpha` | `(X + 204, Y, 110, 22)` |

### Reading Widget Telemetry or Attaching Programmatically (MQL5 Snippet)

```mql5
//--- Example: Programmatically attach the HUD Widget to the active chart
int hud_handle = iCustom(_Symbol, _Period, "FX_Beta_Alpha_Widget_Pro",
                         PERIOD_CURRENT,          // InpTimeframe
                         WIDGET_BAR_LIVE,         // InpEvalBar
                         1000,                    // InpMaxBars
                         2,                       // InpRefreshSeconds
                         1,                       // InpInstanceID
                         20,                      // InpBetaPeriod
                         FX_ORIENT_ALIGNED,       // InpOrientMode
                         1.00,                    // InpHighBetaLvl
                         0.25,                    // InpLowBetaLvl
                         20,                      // InpAlphaPeriod
                         ALPHA_DIR_CHART,         // InpDirMode
                         ALPHA_SCALE_CUM_PCT      // InpScaleMode
                         // ... basket & visual parameters fall back to defaults
                        );

if(hud_handle != INVALID_HANDLE)
   ChartIndicatorAdd(0, 0, hud_handle);

//--- Optional: Read rendered text directly from the HUD foreground cell
string beta_obj = StringFormat("BAW_%I64d_%s_%d_%d_%d_B_Beta",
                               ChartID(), EnumToString(_Period), 20, 20, 1);
if(ObjectFind(0, beta_obj) >= 0)
  {
   string beta_txt = ObjectGetString(0, beta_obj, OBJPROP_TEXT);
   // Returns formatted Beta string (e.g., "1.259") or "Sync..."
  }
```
