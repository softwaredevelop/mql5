# Better Volume Pro (v1.00)

## Institutional VSA Volume Classifications (Climax, Churn & Low Volume) with Strong/Weak Grading, Subwindow Dashboard & MTF Fast-Path

**Enterprise Apex Edition — Headless VSA Calculator Engine, 11-Color Transparency Blending & Two-Pointer MTF Suite*

---

## 1. Executive Summary & Architecture Overview

**Better Volume Pro (v1.00)** brings Volume Spread Analysis (VSA) classification to MetaTrader 5 by decomposing every bar's **Effort** (Volume) relative to **Result** (Candle Range `High - Low`). Rather than reading raw volume bars in isolation, the indicator evaluates three simultaneous dimensions against rolling historical extremes: raw volume, $\text{Volume} \times \text{Range}$, and $\text{Volume} \div \text{Range}$.

Built on **`BetterVolume_Calculator.mqh (v1.00)`**, the engine separates mathematical classification from chart presentation so the exact same VSA state machine can drive both this subwindow histogram (`BetterVolume_Pro.mq5`) and future main-chart bar-coloring tools.

```text
┌──────────────────────────────────────────────────────────────────────────────┐
│                 BETTER VOLUME PRO (v1.00) 3-TIER ARCHITECTURE                │
├───────────────────────────────────────────────────────────────────────────────┤
│ 1. HeikinAshi_Tools.mqh (v3.10)        • Optional Single-Pass HA OHLC Input  │
├───────────────────────────────────────────────────────────────────────────────┤
│ 2. BetterVolume_Calculator.mqh (v1.00) • Effort * Result & Effort / Progress │
│                                        • Rolling Strong & Weak Window Grades │
│                                        • EMPTY_VALUE-Safe Extremum Scanners  │
├───────────────────────────────────────────────────────────────────────────────┤
│ 3. BetterVolume_Pro.mq5 (v1.00)        • 11-Color Strong/Weak Histogram      │
│                                        • DirectX-Shielded 3x6 Subwindow HUD  │
│                                        • Two-Pointer MTF & Volume Arbitration│
└───────────────────────────────────────────────────────────────────────────────┘
```

### Supporting Core Infrastructure

- **`DataSync_Tools.mqh` (`v1.20`):** Manages asynchronous higher-timeframe history readiness (`EnsureHTFDataReady`) and 1-second timer-driven synchronization (`OnTimerUpdate`).

---

## 2. Mathematical Foundations & VSA Classification

```text
           CANDLE SOURCE: Standard OHLC or Single-Pass Heikin Ashi
                                      │
                                      ▼
       Volume V[i] (Auto / Tick / Real)   &   Bar Range R[i] = High[i] - Low[i]
                                      │
         ┌────────────────────────────┼────────────────────────────┐
         ▼                            ▼                            ▼
  Raw Volume V[i]         Effort · Result (VTR)        Effort / Progress (VPR)
  Lowest V -> Test        V[i] · R[i] -> Climax        V[i] / R[i] -> Churn
         └────────────────────────────┼────────────────────────────┘
                                      ▼
             Compare Against Rolling Full (N) & Weak (N_W) Windows
             • Both Climax & Churn  -> Climax Churn (4)
             • Climax Only          -> Climax Up (1) or Climax Down (2)
             • Churn Only           -> Churn (3)
             • Lowest Volume Only   -> Low Volume (5)
             • Otherwise            -> Neutral (0)
```

### 2.1. Core VSA Measures (`BetterVolume_Calculator.mqh v1.00`)

For each bar $i$ with positive volume $V_i > 0$ and candle range $R_i = H_i - L_i$:
$$\text{VTR}_i = V_i \cdot R_i, \qquad \text{VPR}_i = \begin{cases} \dfrac{V_i}{R_i}, & \text{if } R_i > 1.0 \times 10^{-12} \\ \texttt{EMPTY\_VALUE}, & \text{otherwise} \end{cases}$$

Rolling extremes (`WindowMaxValid` and `WindowMinPositive`) strictly skip `EMPTY_VALUE` cells so zero-range doji bars never corrupt window bounds with `DBL_MAX`.

### 2.2. Dual-Window Grading & Classification Hierarchy

- **Warmup Protection:** Bars prior to `i = InpLookback - 1` emit `BV_NEUTRAL` (`0`) so incomplete startup windows do not generate false extreme prints.
- **Up/Down Bar Assignment:** $\text{is\_up} = (C_i > O_i) \lor (C_i = O_i \land C_i \ge C_{i-1})$.
- **Strong vs. Weak Windows:**
  - **Strong Extremes** (`BV_GRADE_STRONG = 2`): Evaluated over the full `InpLookback` window ($N$, `2..500`).
  - **Weak Extremes** (`BV_GRADE_WEAK = 1`): When `InpGradeWeak = true`, evaluated over $N_W = \min(\text{InpWeakLookback}, N)$. A bar prints as **Weak** if it triggers a classification over $N_W$ without setting an extreme over the full $N$ window.
- **Priority Hierarchy (`ClassifyBar`):**
  1. `climax && churn` $\to$ `BV_CLIMAX_CHURN` (`4`)
  2. `climax` $\to$ `BV_CLIMAX_UP` (`1`) if `is_up` else `BV_CLIMAX_DOWN` (`2`)
  3. `churn` $\to$ `BV_CHURN` (`3`)
  4. `low_volume` ($V_i \le \min(V, N)$) $\to$ `BV_LOW_VOLUME` (`5`)
  5. Otherwise $\to$ `BV_NEUTRAL` (`0`)

### 2.3. 11-Color Transparency Emulation (`BlendColor`)

MT5 histograms do not support per-bar alpha channels directly. To reproduce TradingView's `55%` weak-print transparency across both dark and light chart themes, `OnInit()` queries `CHART_COLOR_BACKGROUND` and computes:
$$\text{Color}_{\text{Weak}} = \text{BlendColor}(\text{Color}_{\text{Strong}},\; \text{ChartBG},\; 0.45)$$
mapping Strong states to color indices `1..5`, Weak states to `6..10`, and Neutral bars to `0`.

---

## 3. Classification Matrices, Volume Routing & Dashboard Legend

### 3.1. VSA Classification States (`ENUM_BV_STATE`) & Color Index Map

| State ID | Enum Identifier | Strong Color Index | Weak Color Index | Rule & VSA Interpretation |
| :---: | :--- | :---: | :---: | :--- |
| **0** | `BV_NEUTRAL` | `0` | `0` | No extreme of raw volume, `VTR`, or `VPR` |
| **1** | `BV_CLIMAX_UP` | `1` | `6` | `VTR` window high on up bar — aggressive buying climax / breakout participation |
| **2** | `BV_CLIMAX_DOWN` | `2` | `7` | `VTR` window high on down bar — aggressive selling climax / capitulation |
| **3** | `BV_CHURN` | `3` | `8` | `VPR` window high — heavy effort trapped in narrow range (absorption warning) |
| **4** | `BV_CLIMAX_CHURN` | `4` | `9` | Both `VTR` and `VPR` highs simultaneously — strongest absorption signal |
| **5** | `BV_LOW_VOLUME` | `5` | `10` | Lowest raw volume in `InpLookback` — quiet test / no-demand / no-supply bar |

### 3.2. Volume Routing (`ENUM_BV_VOLUME_SOURCE`) & Candle Source Modes

| Setting | Enum Option | Behavior |
| :--- | :--- | :--- |
| `InpVolumeSource` | `BV_VOL_AUTO` (default) | Uses `real_volume` when `SYMBOL_VOLUME_LIMIT > 0`, else cleanly routes `tick_volume` |
| `InpVolumeSource` | `BV_VOL_TICK` | Forces broker `tick_volume` |
| `InpVolumeSource` | `BV_VOL_REAL` | Forces `real_volume`; executes **Mute & Alert** if `SYMBOL_VOLUME_LIMIT <= 0` (no silent fallback) |
| `InpCandleSource` | `CANDLE_STANDARD` (default) | Evaluates `Open/High/Low/Close` on raw chart candles |
| `InpCandleSource` | `CANDLE_HEIKIN_ASHI` | Evaluates smoothed single-pass Heikin Ashi OHLC ranges |

---

## 4. Multi-Timeframe (MTF) Fast-Path & Subwindow HUD Protocol

### 4.1. Two-Pointer MTF Fast-Path Engine

When `InpTimeframe > Period()`, `BetterVolume_Pro.mq5 (v1.00)` switches automatically to the synchronized MTF Fast-Path engine (timeframes lower than the current chart period are rejected in `OnInit()` with `INIT_PARAMETERS_INCORRECT`):

1. **Asynchronous Sync Daemon:** `OnTimer()` fires every 1 second and delegates strictly to `CDataSync::OnTimerUpdate()`. Transient data gaps return `(prev_calculated > 0) ? prev_calculated : 0`.
2. **Atomic Bulk HTF Sync (`Mode 2A`):** On startup or HTF bar closure, one `CopyRates()` query loads up to `MathMin(htf_bars, 3000)` HTF bars into `2048`-reserved caches, computes VSA classifications in the HTF domain, and maps all 6 output buffers onto LTF bars via a single $O(N)$ **Two-Pointer Chronological Sweep** with zero `iBarShift()` calls.
3. **Live-Tick RAM Mocking (`Mode 2B`):** Intra-bar ticks refresh only the forming HTF candle (`CopyRates(..., 0, 1, htf_rate)`) at `live_idx = g_htf_count - 1` and snap directly to the active LTF block via $O(\log N)$ `ArrayBsearch()`.

### 4.2. DirectX-Shielded Subwindow Dashboard & Live-Tick Consistency

- **Exact Subwindow Binding (`GetSubwindow()`):** Uses zero-parameter `ChartWindowFind()` (with `g_indicator_shortname` fallback) so every dashboard object (`BV_<ChartID>_<TF>_<Lookback>_<InstanceID>_`) renders strictly inside its own subwindow without colliding across concurrent instances.
- **DirectX Anti-Bleed Shields & Throttling:** Renders a 3×6 grid of solid `OBJ_RECTANGLE_LABEL` shields (`Z = 99`) beneath flat `OBJ_BUTTON` cells (`Z = 100`), throttled to at most once every `250 ms` on live ticks (`GetTickCount64()`).
- **Retraction-Safe `Bars Since` Counter:** Scans backward from the active bar across `BufferState` (`h_res_state` in MTF mode) rather than latching live intrabar states—so if a forming bar shifts from `Low Volume` to `Neutral` as ticks arrive, `"now"` disappears immediately and reverts cleanly to the prior finalized occurrence.

---

## 5. Parameters Reference

### === Timeframe & Instance Settings ===

- **`InpTimeframe`** (*default: `PERIOD_CURRENT`*): Calculation timeframe (`PERIOD_CURRENT` or any higher timeframe `>= Period()`).
- **`InpInstanceID`** (*default: `1`*, *min: `1`*): Unique instance identifier for isolating multiple subwindow dashboards.

### === Classification Settings ===

- **`InpLookback`** (*default: `20`*, *range: `2..500`*): Primary rolling lookback window ($N$) for Strong extremes and Low Volume detection.
- **`InpGradeWeak`** (*default: `true`*): Enables secondary shorter-window grading for Weak prints.
- **`InpWeakLookback`** (*default: `10`*, *range: `2..500`*): Shorter grading window ($N_W$, clamped `<= InpLookback`).
- **`InpCandleSource`** (*default: `CANDLE_STANDARD`*): OHLC source (`CANDLE_STANDARD` or `CANDLE_HEIKIN_ASHI`).
- **`InpVolumeSource`** (*default: `BV_VOL_AUTO`*): Volume stream arbitration (`BV_VOL_AUTO`, `BV_VOL_TICK`, or `BV_VOL_REAL`).

### === Subwindow Dashboard Settings ===

- **`InpShowDashboard`** (*default: `true`*): Displays or hides the 3×6 VSA Legend Dashboard inside the indicator subwindow.
- **`InpDashCorner`** (*default: `BV_TOP_RIGHT`*): Subwindow anchor corner (`BV_TOP_RIGHT`, `BV_TOP_LEFT`, `BV_BOTTOM_RIGHT`, `BV_BOTTOM_LEFT`).
- **`InpDashX`** / **`InpDashY`** (*defaults: `12`, `10`*): Corner offsets in pixels.
- **`InpDashFontSize`** (*default: `8`*): Dashboard text font size (`Trebuchet MS`).
- **`InpDashBG`**, **`InpDashHeaderCol`**, **`InpDashTextCol`**: Dashboard background, inactive/header text, and active row text colors.

### === Visual Settings - Classification Colors ===

- **`InpColorClimaxUp`** (*default: `C'8,153,129'`*): Strong Climax Up color.
- **`InpColorClimaxDown`** (*default: `C'242,54,69'`*): Strong Climax Down color.
- **`InpColorChurn`** (*default: `C'255,152,0'`*): Strong Churn color.
- **`InpColorClimChurn`** (*default: `C'230,81,0'`*): Strong Climax Churn color.
- **`InpColorLowVol`** (*default: `C'219,219,219'`*): Strong Low Volume color.
- **`InpColorNeutral`** (*default: `C'90,94,104'`*): Neutral unclassified bar color.
- **`InpBarWidth`** (*default: `2`*, *range: `1..5`*): Histogram bar thickness.

### === Alerts (Closed Bar Only) ===

- **`InpEnableAlerts`** (*default: `false`*): Logs a single Journal alert when a finalized closed bar (`rates_total - 2`) triggers a non-neutral VSA classification.

---

## 6. Quantitative Trading Playbooks

```text
┌────────────────────────────────────────────────────────────────────────┐
│                   BETTER VOLUME PRO (v1.00) PLAYBOOKS                  │
├────────────────────────────────────────────────────────────────────────┤
│ 1. Breakout Confirmation:      Require Strong Climax Up/Down breaking  │
│                                a key range boundary with follow-through│
│ 2. Exhaustion & Churn Trap:    Fade failed follow-through after Climax │
│                                Churn / Churn prints at swing extremes. │
│ 3. Low-Volume Test Entry:      Enter trend continuation when a pullback│
│                                prints Low Volume and rejects the level.│
│ 4. MTF HTF Participation:      Check H1 Better Volume state to verify  │
│                                institutional effort behind M15 setups. │
└────────────────────────────────────────────────────────────────────────┘
```

### 6.1. Playbook 1: Breakout Participation vs. Exhaustion Climax (`Climax Up` / `Climax Down`)

- **At a Range Boundary:** A Strong `Climax Up` (`state == 1, grade == 2`) breaking cleanly out of consolidation confirms genuine institutional participation.
- **After an Extended Trend:** A Strong `Climax Up` after 5+ consecutive directional bars warns of buying exhaustion—wait for either a narrow `Churn` bar or failed follow-through before fading.

### 6.2. Playbook 2: Absorption & Capping Detection (`Churn` & `Climax Churn`)

- **`Churn` (`3`) & `Climax Churn` (`4`):** Heavy volume trapped inside a tight candle range signals hidden limit-order absorption (passive sellers absorbing aggressive market buyers near resistance, or vice versa near support). Repeated `Churn` or `Climax Churn` prints into the same price zone warn that directional momentum is being capped.

### 6.3. Playbook 3: Classic VSA `Low Volume` Test Bar (`state == 5`)

- **Trend Continuation:** During a healthy pullback against a primary trend, a `Low Volume` bar (`state == 5`) indicates drying counter-trend pressure (VSA no-supply / no-demand). Enter in the primary trend direction when the next candle breaks above/below the test bar.
- **Post-Climax Confirmation:** A `Low Volume` retest that holds above a prior `Climax Down` low (or below a `Climax Up` high) strengthens reversal confirmation.

### 6.4. Playbook 4: Higher-Timeframe VSA Context (`MTF`)

- Attach an **H1 `BetterVolume_Pro`** (`InpTimeframe = PERIOD_H1`, `InpInstanceID = 2`) onto an **M15** chart to observe whether intraday breakouts align with active H1 `Climax` expansion or are running into H1 `Churn` absorption.

### Risk & Validation Disclaimer

This indicator and its playbooks implement deterministic volume-spread classification rules only. They do **not** guarantee profitability or risk-free trading. On decentralized spot FX/CFD instruments, `tick_volume` reflects broker quote-update frequency rather than centralized exchange volume. Any strategy incorporating `BetterVolume_Pro` requires rigorous historical backtesting, out-of-sample validation across target symbols, and strict stop-loss and position-sizing risk controls prior to live deployment.

---

## 7. Indicator Buffer Map, Chart Object Namespace & Developer API

### Output Buffer Indexing

All 6 buffers use strict chronological ordering (`ArraySetAsSeries = false`), formatted to `2` decimal places (`INDICATOR_DIGITS = 2`) with `INDICATOR_MINIMUM = 0.0`. Buffers `2–5` use `DRAW_NONE` so they appear in the Data Window and are directly readable via `CopyBuffer()` without altering histogram scaling.

| Buffer Index | Identifier | Buffer Type | Plot Mapping | Description |
| :---: | :--- | :--- | :--- | :--- |
| **0** | `BufferVolume` | `INDICATOR_DATA` | Plot `0` (`DRAW_COLOR_HISTOGRAM`) | Selected volume series (`real_volume` or `tick_volume`) |
| **1** | `BufferColor` | `INDICATOR_COLOR_INDEX` | Plot `0` Color Index | `0` = Neutral, `1..5` = Strong, `6..10` = Weak |
| **2** | `BufferState` | `INDICATOR_DATA` | Plot `1` (`DRAW_NONE`) | Classification ID (`0..5`: `Neutral`, `ClimaxUp`, `ClimaxDown`, `Churn`, `ClimaxChurn`, `LowVol`) |
| **3** | `BufferGrade` | `INDICATOR_DATA` | Plot `2` (`DRAW_NONE`) | Print Grade (`0` = None, `1` = Weak, `2` = Strong) |
| **4** | `BufferVTR` | `INDICATOR_DATA` | Plot `3` (`DRAW_NONE`) | Effort $\times$ Result (`Volume * (High - Low)`) |
| **5** | `BufferVPR` | `INDICATOR_DATA` | Plot `4` (`DRAW_NONE`) | Effort / Progress (`Volume / (High - Low)`, or `EMPTY_VALUE` on zero range) |

### Chart Object Namespace (`g_prefix`)

- **Prefix Format:** `BV_<ChartID>_<CalcTimeframe>_<InpLookback>_<InpInstanceID>_`
- **Dashboard Shield Layer (`Z = 99`):** `<g_prefix>S_<H0..H2 | L0_0..L2_4>` (`OBJ_RECTANGLE_LABEL`)
- **Dashboard Cell Layer (`Z = 100`):** `<g_prefix>B_<H0..H2 | L0_0..L2_4>` (`OBJ_BUTTON`)

### Expert Advisor / Scanner Integration (`iCustom`)

For automated EA use, pass `InpShowDashboard = false` (`8th` input) to suppress GUI object creation:

```mql5
//--- Create handle for Native or MTF BetterVolume_Pro (v1.00 - Headless EA Mode)
int handle = iCustom(_Symbol, _Period, "BetterVolume_Pro",
                     PERIOD_CURRENT,   // 1. InpTimeframe
                     1,                // 2. InpInstanceID
                     20,               // 3. InpLookback
                     true,             // 4. InpGradeWeak
                     10,               // 5. InpWeakLookback
                     CANDLE_STANDARD,  // 6. InpCandleSource
                     BV_VOL_AUTO,      // 7. InpVolumeSource
                     false             // 8. InpShowDashboard (false for zero GUI overhead in EAs)
                     // Remaining dashboard, visual & alert inputs use defaults
                    );

if(handle == INVALID_HANDLE)
  {
   Print("Critical Error: Failed to create BetterVolume_Pro handle.");
   return;
  }

//--- Verify calculated bars before querying buffers
if(BarsCalculated(handle) < 30)
   return;

double state_val[], grade_val[], vol_val[];
ArraySetAsSeries(state_val, true);
ArraySetAsSeries(grade_val, true);
ArraySetAsSeries(vol_val,   true);

//--- Read latest finalized closed bar (shift 1)
//--- Buffer 0 = Volume, Buffer 2 = State (0..5), Buffer 3 = Grade (0..2)
if(CopyBuffer(handle, 0, 1, 1, vol_val)   == 1 &&
   CopyBuffer(handle, 2, 1, 1, state_val) == 1 &&
   CopyBuffer(handle, 3, 1, 1, grade_val) == 1)
  {
   int bv_state = (int)state_val[0];
   int bv_grade = (int)grade_val[0];

   // Example Signal: Strong Climax Up (state == 1, grade == 2) on finalized closed bar
   if(bv_state == 1 && bv_grade == 2)
     {
      // Forward validated VSA breakout/exhaustion event to EA logic (with Stop Loss & risk checks)
     }
  }
```
