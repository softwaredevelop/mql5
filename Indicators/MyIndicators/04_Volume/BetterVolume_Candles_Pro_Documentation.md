# Better Volume Candles Pro (v1.10)

## Main-Chart VSA Candle Coloring Indicator (Standard & Exact Heikin Ashi Geometry) with Strong/Weak Shading, MTF Fast-Path & Optional Chart Legend

**Enterprise Apex Edition — Shared Headless VSA Engine, 10-Buffer `DRAW_COLOR_CANDLES` Layout & Two-Pointer MTF Suite**

---

## 1. Executive Summary & Architecture Overview

**Better Volume Candles Pro (v1.10)** is the main-chart counterpart to **Better Volume Pro**, painting VSA effort-versus-result classifications directly onto price candles (`indicator_chart_window`) so traders can evaluate climax exhaustion, limit-order churn/absorption, and low-volume tests directly at key support/resistance structures without looking away from price action.

Powered by **`BetterVolume_Calculator.mqh (v1.10)`**, it renders **exact Standard OHLC candles** in `CANDLE_STANDARD` mode and **exact Heikin Ashi candle geometry** (`m_ha_open/high/low/close`) in `CANDLE_HEIKIN_ASHI` mode—aligning pixel-for-pixel over **`Chart_HeikinAshi.mq5 (v4.00)`** across both native and MTF timeframes.

```text
┌──────────────────────────────────────────────────────────────────────────────┐
│            BETTER VOLUME CANDLES PRO (v1.10) 3-TIER ARCHITECTURE             │
├───────────────────────────────────────────────────────────────────────────────┤
│ 1. HeikinAshi_Tools.mqh (v3.10)        • Single-Pass HA Candle Geometry      │
├───────────────────────────────────────────────────────────────────────────────┤
│ 2. BetterVolume_Calculator.mqh (v1.10) • Effort * Result & Effort / Progress │
│                                        • Rolling Strong & Weak Window Grades │
│                                        • Zero-Copy Processed OHLC Accessors  │
├───────────────────────────────────────────────────────────────────────────────┤
│ 3. BetterVolume_Candles_Pro.mq5 (v1.10)• 10-Buffer DRAW_COLOR_CANDLES Layout │
│                                        • Exact Standard & HA Candle Shapes   │
│                                        • MTF Candle Overlay & Optional HUD   │
└───────────────────────────────────────────────────────────────────────────────┘
```

### Supporting Core Infrastructure

- **`DataSync_Tools.mqh` (`v1.20`):** Manages asynchronous higher-timeframe history readiness (`EnsureHTFDataReady`) and 1-second timer-driven synchronization (`OnTimerUpdate`).

---

## 2. Mathematical Foundations & Color Blending

```text
           VSA INPUTS: OHLC (Standard or HA) + Volume (Auto / Tick / Real)
                                      │
                                      ▼
           BetterVolume_Calculator (Main Lookback N, Weak Lookback N_W)
           • State: Neutral(0), ClimaxUp(1), ClimaxDown(2), Churn(3),
                    ClimaxChurn(4), LowVolume(5)
           • Grade: None(0), Weak(1), Strong(2)
                                      │
                  ┌───────────────────┴───────────────────┐
                  ▼                                       ▼
    Native Timeframe (Mode 1)               Higher Timeframe (Mode 2 MTF)
    GetCandleOpen..Close + ColorIdx         Project HTF State onto Local LTF
                                            (Standard OHLC or EnsureLTFHeikinAshi)
                                      │
                                      ▼
                  BV_CANDLES_SIGNALS_ONLY -> Neutral = EMPTY_VALUE
                  BV_CANDLES_ALL_BARS     -> Neutral = InpColorNeutral
```

### 2.1. Core VSA Measures (`BetterVolume_Calculator.mqh v1.10`)

For each bar $i$ with positive volume $V_i > 0$ and candle range $R_i = H_i - L_i$:
$$\text{VTR}_i = V_i \cdot R_i, \qquad \text{VPR}_i = \begin{cases} \dfrac{V_i}{R_i}, & \text{if } R_i > 1.0 \times 10^{-12} \\ \texttt{EMPTY\_VALUE}, & \text{otherwise} \end{cases}$$

Rolling extremes (`WindowMaxValid` and `WindowMinPositive`) strictly skip `EMPTY_VALUE` cells. Bars prior to `i = InpLookback - 1` remain `BV_NEUTRAL` (`0`) so partial warmup windows never emit false extremes.

### 2.2. Dual-Window Grading & Classification Hierarchy

- **Up/Down Bar Assignment:** $\text{is\_up} = (C_i > O_i) \lor (C_i = O_i \land C_i \ge C_{i-1})$.
- **Strong vs. Weak Windows:**
  - **Strong Prints (`BV_GRADE_STRONG = 2`):** Set an extreme over the full `InpLookback` window ($N$, `2..500`).
  - **Weak Prints (`BV_GRADE_WEAK = 1`):** When `InpGradeWeak = true`, set an extreme over $N_W = \min(\text{InpWeakLookback}, N)$ without setting an extreme over the full $N$ window.
- **Priority Hierarchy (`ClassifyBar`):**
  1. `climax && churn` $\to$ `BV_CLIMAX_CHURN` (`4`)
  2. `climax` $\to$ `BV_CLIMAX_UP` (`1`) if `is_up` else `BV_CLIMAX_DOWN` (`2`)
  3. `churn` $\to$ `BV_CHURN` (`3`)
  4. `low_volume` ($V_i \le \min(V, N)$) $\to$ `BV_LOW_VOLUME` (`5`)
  5. Otherwise $\to$ `BV_NEUTRAL` (`0`)

### 2.3. 11-Color Transparency Emulation (`BlendColor`)

`OnInit()` queries `CHART_COLOR_BACKGROUND` safely via `long bg_raw` and computes Weak shades using:
$$\text{Color}_{\text{Weak}} = \text{BlendColor}(\text{Color}_{\text{Strong}},\; \text{ChartBG},\; 0.45)$$
reproducing `55%` weak-print transparency cleanly across both dark and light chart themes.

---

## 3. Classification Matrices, Candle Display & Volume Modes

### 3.1. VSA Classification States (`ENUM_BV_STATE`) & Color Index Map

| State ID | Enum Identifier | Strong Color Index | Weak Color Index | Visual & VSA Meaning on Chart |
| :---: | :--- | :---: | :---: | :--- |
| **0** | `BV_NEUTRAL` | `0` | `0` | Transparent (`EMPTY_VALUE`) in Signals-Only mode; `InpColorNeutral` in All-Bars mode |
| **1** | `BV_CLIMAX_UP` | `1` | `6` | `VTR` high on up candle — buying climax / strong breakout thrust |
| **2** | `BV_CLIMAX_DOWN` | `2` | `7` | `VTR` high on down candle — selling climax / capitulation bar |
| **3** | `BV_CHURN` | `3` | `8` | `VPR` high — heavy volume trapped in narrow candle (absorption) |
| **4** | `BV_CLIMAX_CHURN` | `4` | `9` | Both `VTR` and `VPR` highs — strongest institutional absorption alert |
| **5** | `BV_LOW_VOLUME` | `5` | `10` | Lowest raw volume in window — quiet test / no-demand / no-supply candle |

### 3.2. Candle Coloring, Volume Routing & Candle Source Modes

| Setting | Enum Option | Behavior |
| :--- | :--- | :--- |
| `InpCandleMode` | `BV_CANDLES_SIGNALS_ONLY` (default) | Paints only classified VSA bars (`1..5`); sets `EMPTY_VALUE` on `BV_NEUTRAL` bars so underlying chart/HA candles show through |
| `InpCandleMode` | `BV_CANDLES_ALL_BARS` | Paints every candle (`BV_NEUTRAL` bars rendered in `InpColorNeutral` so VSA colors pop) |
| `InpVolumeSource` | `BV_VOL_AUTO` (default) | Uses `real_volume` when `SYMBOL_VOLUME_LIMIT > 0`, else routes `tick_volume` |
| `InpVolumeSource` | `BV_VOL_TICK` | Forces broker `tick_volume` |
| `InpVolumeSource` | `BV_VOL_REAL` | Forces `real_volume`; executes **Mute & Alert** if `SYMBOL_VOLUME_LIMIT <= 0` |
| `InpCandleSource` | `CANDLE_STANDARD` (default) | Classifies and draws standard chart OHLC candles |
| `InpCandleSource` | `CANDLE_HEIKIN_ASHI` | Classifies AND renders exact Heikin Ashi candle geometry (`Open/High/Low/Close`) matching `Chart_HeikinAshi` |

---

## 4. Multi-Timeframe (MTF) Fast-Path & Optional Chart HUD Protocol

### 4.1. MTF Candle Overlay (`InpTimeframe > Period()`)

When `InpTimeframe > Period()`, `BetterVolume_Candles_Pro.mq5 (v1.10)` evaluates VSA states on the higher timeframe while coloring **local lower-timeframe candles** (Standard OHLC or `EnsureLTFHeikinAshi()` HA geometry):

1. **Asynchronous Sync Daemon:** `OnTimer()` fires every 1 second and delegates strictly to `CDataSync::OnTimerUpdate()`. Transient data gaps return `(prev_calculated > 0) ? prev_calculated : 0`.
2. **Local LTF Heikin Ashi Sync (`EnsureLTFHeikinAshi`):** When `InpCandleSource == CANDLE_HEIKIN_ASHI` in MTF mode, `g_ltf_ha_calc` computes the chart timeframe's HA OHLC incrementally (`O(1)` on live ticks) into `2048`-reserved `g_ltf_ha_*` arrays so VSA overlays match `Chart_HeikinAshi` shapes cleanly.
3. **Atomic Bulk HTF Sync (`Mode 2A`):** On startup or HTF bar closure, one `CopyRates()` query loads up to `MathMin(htf_bars, 3000)` HTF bars into `2048`-reserved caches, computes HTF VSA states, and maps each HTF classification onto local LTF bars via a single $O(N)$ **Two-Pointer Chronological Sweep**.
4. **Live-Tick RAM Mocking (`Mode 2B`):** Intra-bar ticks refresh only the forming HTF bar (`CopyRates(..., 0, 1, htf_rate)`) at `live_idx = g_htf_count - 1` and update all LTF bars inside the active HTF block via $O(\log N)$ `ArrayBsearch()`.

### 4.2. Optional Main-Chart Legend Dashboard (`InpShowDashboard`)

- **Default Off (`false`):** Avoids overlapping existing main-chart dashboards (such as `Beta_Alpha_Dashboard_Pro`) when the subwindow `BetterVolume_Pro` already displays its own legend.
- **Standalone Mode (`true`):** Renders a 3×6 DirectX-shielded (`Z = 99/100`) legend inside window `0` under the isolated `BVC_<ChartID>_<TF>_<Lookback>_<InstanceID>_` namespace, throttled to `>= 250 ms` on live ticks with retraction-safe backward `barsSince` scanning.

---

## 5. Parameters Reference

### === Timeframe & Instance Settings ===

- **`InpTimeframe`** (*default: `PERIOD_CURRENT`*): Calculation timeframe (`PERIOD_CURRENT` or any higher timeframe `>= Period()`).
- **`InpInstanceID`** (*default: `1`*, *min: `1`*): Unique instance identifier for isolating multiple instances on one chart.

### === Classification Settings ===

- **`InpLookback`** (*default: `20`*, *range: `2..500`*): Primary rolling lookback window ($N$) for Strong extremes and Low Volume detection.
- **`InpGradeWeak`** (*default: `true`*): Enables secondary shorter-window grading for Weak prints.
- **`InpWeakLookback`** (*default: `10`*, *range: `2..500`*): Shorter grading window ($N_W$, clamped `<= InpLookback`).
- **`InpCandleSource`** (*default: `CANDLE_STANDARD`*): OHLC source for both classification and rendered candle geometry (`CANDLE_STANDARD` or `CANDLE_HEIKIN_ASHI`).
- **`InpVolumeSource`** (*default: `BV_VOL_AUTO`*): Volume stream arbitration (`BV_VOL_AUTO`, `BV_VOL_TICK`, or `BV_VOL_REAL`).
- **`InpCandleMode`** (*default: `BV_CANDLES_SIGNALS_ONLY`*): Selects `BV_CANDLES_SIGNALS_ONLY` or `BV_CANDLES_ALL_BARS`.

### === Main-Chart Dashboard Settings ===

- **`InpShowDashboard`** (*default: `false`*): Toggles the optional 3×6 VSA Legend Dashboard on the main price chart.
- **`InpDashCorner`** (*default: `BV_TOP_RIGHT`*): Chart anchor corner (`BV_TOP_RIGHT`, `BV_TOP_LEFT`, `BV_BOTTOM_RIGHT`, `BV_BOTTOM_LEFT`).
- **`InpDashX`** / **`InpDashY`** (*defaults: `12`, `30`*): Corner offsets in pixels.
- **`InpDashFontSize`** (*default: `8`*): Dashboard text font size (`Trebuchet MS`).
- **`InpDashBG`**, **`InpDashHeaderCol`**, **`InpDashTextCol`**: Dashboard background, inactive/header text, and active row text colors.

### === Visual Settings - Classification Colors ===

- **`InpColorClimaxUp`** (*default: `C'8,153,129'`*): Strong Climax Up candle color.
- **`InpColorClimaxDown`** (*default: `C'242,54,69'`*): Strong Climax Down candle color.
- **`InpColorChurn`** (*default: `C'255,152,0'`*): Strong Churn candle color.
- **`InpColorClimChurn`** (*default: `C'230,81,0'`*): Strong Climax Churn candle color.
- **`InpColorLowVol`** (*default: `C'219,219,219'`*): Strong Low Volume candle color.
- **`InpColorNeutral`** (*default: `C'90,94,104'`*): Neutral candle color (visible in `BV_CANDLES_ALL_BARS` mode).

### === Alerts (Closed Bar Only) ===

- **`InpEnableAlerts`** (*default: `false`*): Logs a single Journal alert when a finalized closed bar (`rates_total - 2`) triggers a non-neutral VSA classification.

---

## 6. Quantitative Trading Playbooks

```text
┌────────────────────────────────────────────────────────────────────────┐
│                BETTER VOLUME CANDLES PRO (v1.10) PLAYBOOKS             │
├────────────────────────────────────────────────────────────────────────┤
│ 1. Structure-Level Absorption: Spot Orange/Red Churn/Climax Churn bars │
│                                directly at key S/R swing levels.       │
│ 2. Breakout Thrust Validation: Require Green/Red Climax candles closing│
│                                cleanly outside consolidation ranges.   │
│ 3. Heikin Ashi Overlay Stack:  Attach Chart_HeikinAshi first, then add │
│                                BetterVolume_Candles_Pro (HA + Signals).│
│ 4. H1 VSA Coloring on M15:     Color M15 candles by H1 VSA state to see│
│                                institutional hour-level participation. │
└────────────────────────────────────────────────────────────────────────┘
```

### 6.1. Playbook 1: Absorption & Liquidity Traps at Swing Levels (`Churn` / `Climax Churn`)

- **Logic:** When price rallies into prior daily/weekly resistance and paints an **Orange (`Churn`)** or **Deep Orange (`Climax Churn`)** candle with a long upper wick or narrow body, passive limit sellers are absorbing aggressive market buyers. Wait for the next candle to close below that bar's low before entering short.

### 6.2. Playbook 2: Breakout Participation Confirmation (`Climax Up` / `Climax Down`)

- **Logic:** Breakouts from tight consolidations accompanied by a Strong **`Climax Up`** (Teal/Green) candle show genuine initiative demand. Conversely, a Strong `Climax Up` appearing *after* an extended 6–10 bar rally often marks final buyer exhaustion.

### 6.3. Playbook 3: Layering Cleanly Over `Chart_HeikinAshi`

- **Setup:** Attach `Chart_HeikinAshi` (`v4.00`) to the chart first (base CornflowerBlue/Chocolate HA candles), then attach `BetterVolume_Candles_Pro` (`v1.10`) with `InpCandleSource = CANDLE_HEIKIN_ASHI` and `InpCandleMode = BV_CANDLES_SIGNALS_ONLY`.
- **Result:** Neutral bars remain transparent (`EMPTY_VALUE`) revealing the clean `Chart_HeikinAshi` base candles, while VSA-classified bars paint directly over the exact matching HA candle bodies and wicks. *(For standalone HA use without `Chart_HeikinAshi`, select `BV_CANDLES_ALL_BARS`.)*

### 6.4. Playbook 4: Higher-Timeframe VSA Candle Overlay (`InpTimeframe = PERIOD_H1`)

- Attach `BetterVolume_Candles_Pro` configured for **`PERIOD_H1`** onto an **`M15`** execution chart (with `InpCandleMode = BV_CANDLES_SIGNALS_ONLY`). M15 candles (Standard or HA) inside an active H1 `Climax` or `Churn` hour are highlighted directly on your entry chart.

### Risk & Validation Disclaimer

This indicator and its playbooks implement deterministic volume-spread classification rules only. They do **not** guarantee profitability or risk-free trading. On decentralized spot FX/CFD instruments, `tick_volume` reflects broker quote-update frequency rather than centralized exchange volume. Any strategy incorporating `BetterVolume_Candles_Pro` requires rigorous historical backtesting, out-of-sample validation across target symbols, and strict stop-loss and position-sizing risk controls prior to live deployment.

---

## 7. Indicator Buffer Map, Chart Object Namespace & Developer API

### Output Buffer Indexing

All 10 buffers use strict chronological ordering (`ArraySetAsSeries = false`), with price precision matching `_Digits`. Buffers `0..4` drive `DRAW_COLOR_CANDLES` (Plot `0`), while buffers `5..9` use `DRAW_NONE` for Data Window and EA access.

| Buffer Index | Identifier | Buffer Type | Plot Mapping | Description |
| :---: | :--- | :--- | :--- | :--- |
| **0** | `BufferOpen` | `INDICATOR_DATA` | Plot `0` (`DRAW_COLOR_CANDLES`) | Standard or HA Candle Open (`EMPTY_VALUE` on hidden neutral bars) |
| **1** | `BufferHigh` | `INDICATOR_DATA` | Plot `0` (`DRAW_COLOR_CANDLES`) | Standard or HA Candle High (`EMPTY_VALUE` on hidden neutral bars) |
| **2** | `BufferLow` | `INDICATOR_DATA` | Plot `0` (`DRAW_COLOR_CANDLES`) | Standard or HA Candle Low (`EMPTY_VALUE` on hidden neutral bars) |
| **3** | `BufferClose` | `INDICATOR_DATA` | Plot `0` (`DRAW_COLOR_CANDLES`) | Standard or HA Candle Close (`EMPTY_VALUE` on hidden neutral bars) |
| **4** | `BufferColor` | `INDICATOR_COLOR_INDEX` | Plot `0` Color Index | `0` = Neutral, `1..5` = Strong, `6..10` = Weak |
| **5** | `BufferState` | `INDICATOR_DATA` | Plot `1` (`DRAW_NONE`) | Classification ID (`0..5`: `Neutral`, `ClimaxUp`, `ClimaxDown`, `Churn`, `ClimaxChurn`, `LowVol`) |
| **6** | `BufferGrade` | `INDICATOR_DATA` | Plot `2` (`DRAW_NONE`) | Print Grade (`0` = None, `1` = Weak, `2` = Strong) |
| **7** | `BufferVolume` | `INDICATOR_DATA` | Plot `3` (`DRAW_NONE`) | Selected volume series (`real_volume` or `tick_volume`) |
| **8** | `BufferVTR` | `INDICATOR_DATA` | Plot `4` (`DRAW_NONE`) | Effort $\times$ Result (`Volume * (High - Low)`) |
| **9** | `BufferVPR` | `INDICATOR_DATA` | Plot `5` (`DRAW_NONE`) | Effort / Progress (`Volume / (High - Low)`, or `EMPTY_VALUE`) |

### Chart Object Namespace (`g_prefix`)

- **Prefix Format:** `BVC_<ChartID>_<CalcTimeframe>_<InpLookback>_<InpInstanceID>_`
- **Dashboard Shield Layer (`Z = 99`):** `<g_prefix>S_<H0..H2 | L0_0..L2_4>` (`OBJ_RECTANGLE_LABEL`)
- **Dashboard Cell Layer (`Z = 100`):** `<g_prefix>B_<H0..H2 | L0_0..L2_4>` (`OBJ_BUTTON`)

### Expert Advisor / Scanner Integration (`iCustom`)

Notice that **`BufferState` is at Buffer `5`** and **`BufferGrade` is at Buffer `6`** (because Buffers `0..4` belong to `DRAW_COLOR_CANDLES`):

```mql5
//--- Create handle for BetterVolume_Candles_Pro (v1.10 - Headless EA Mode)
int handle = iCustom(_Symbol, _Period, "BetterVolume_Candles_Pro",
                     PERIOD_CURRENT,          // 1. InpTimeframe
                     1,                       // 2. InpInstanceID
                     20,                      // 3. InpLookback
                     true,                    // 4. InpGradeWeak
                     10,                      // 5. InpWeakLookback
                     CANDLE_STANDARD,         // 6. InpCandleSource
                     BV_VOL_AUTO,             // 7. InpVolumeSource
                     BV_CANDLES_SIGNALS_ONLY, // 8. InpCandleMode
                     false                    // 9. InpShowDashboard (false in EAs)
                     // Remaining dashboard, visual & alert inputs use defaults
                    );

if(handle == INVALID_HANDLE)
  {
   Print("Critical Error: Failed to create BetterVolume_Candles_Pro handle.");
   return;
  }

//--- Verify calculated bars before querying buffers
if(BarsCalculated(handle) < 30)
   return;

double state_val[], grade_val[];
ArraySetAsSeries(state_val, true);
ArraySetAsSeries(grade_val, true);

//--- Read latest finalized closed bar (shift 1) from Buffer 5 (State) and Buffer 6 (Grade)
if(CopyBuffer(handle, 5, 1, 1, state_val) == 1 &&
   CopyBuffer(handle, 6, 1, 1, grade_val) == 1)
  {
   int bv_state = (int)state_val[0];
   int bv_grade = (int)grade_val[0];

   // Example Signal: Strong Churn (3) or Climax Churn (4) absorption alert on closed bar
   if((bv_state == 3 || bv_state == 4) && bv_grade == 2)
     {
      // Forward validated VSA absorption event to EA logic (with Stop Loss & risk checks)
     }
  }
```
