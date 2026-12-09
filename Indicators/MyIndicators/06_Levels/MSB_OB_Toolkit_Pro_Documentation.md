# MSB & OB Probability Toolkit Pro (v1.20)

## Institutional Non-Repainting Market Structure Break & Quality-Scored Order Block Engine

**Enterprise Ultra Edition — Closed-Bar State Machine, Synthetic Heikin Ashi, MTF Fast-Path & Data Window Analytics for MetaTrader 5*

---

## 1. Executive Summary & Clean-Slate Architecture

**MSB & OB Probability Toolkit Pro (v1.20)** is an institutional price-structure and supply/demand zone overlay ported and upgraded from TradingView Pine Script v6. It identifies confirmed **Market Structure Breaks (MSB)**—filtering out weak false breaks via a **50-bar Momentum Z-Score**—and maps the originating opposite-colored **Order Block (OB)** along with its **50% Point of Control (POC)** dotted midline and a **0–100% Quality Score**.

Because MetaTrader 5 lacks Pine Script’s automatic intra-bar `var` rollback, naive MQL5 ports suffer from duplicated Order Blocks and corrupted statistics on live ticks. **`MSB_OB_Toolkit_Calculator.mqh` (v1.20)** solves this with a **Strictly Closed-Bar State Machine**, while replacing the Pine Script table with native **Data Window Analytics (`DRAW_NONE` buffers)** and adding full **Multi-Timeframe (MTF) Fast-Path** and **Synthetic Heikin Ashi** support:

```text
┌────────────────────────────────────────────────────────────────────────┐
│           MSB & OB TOOLKIT PRO ARCHITECTURAL OVERVIEW                  │
├────────────────────────────────────────────────────────────────────────┤
│ 1. Closed-Bar State Machine   • Advances Pivot, MSB, OB & Mitigation   │
│    (Zero Live Duplication)      strictly on finalized closed bars      │
├────────────────────────────────────────────────────────────────────────┤
│ 2. Quantitative OB Scoring    • Combines Momentum Z-Score (50-bar) and │
│    (0–100% & HPZ > 80%)         Volume Percentrank (100-bar)           │
├────────────────────────────────────────────────────────────────────────┤
│ 3. Data Window Analytics      • Exposes Reliability (%), HP-OB Count,  │
│    (4 DRAW_NONE Buffers)        Active OBs & Momentum Z cleanly        │
├────────────────────────────────────────────────────────────────────────┤
│ 4. Standard & Synthetic HA    • Supports all 7 Standard & 7 Synthetic  │
│    (Single-Pass Pipeline)       Heikin Ashi price/candle structures    │
├────────────────────────────────────────────────────────────────────────┤
│ 5. 2026 MTF Fast-Path Protocol• Projects higher-TF MSB & OB zones onto │
│                                 LTF execution charts via CDataSync     │
└────────────────────────────────────────────────────────────────────────┘
```

---

## 2. Mathematical Foundations: Momentum Z-Score, Pivots & OB Quality Scoring

```text
                  RAW MARKET OHLCV (Standard or Heikin Ashi)
                                           │
               ┌───────────────────────────┼───────────────────────────┐
               ▼                           ▼                           ▼
      Momentum Z-Score (50)       Volume Percentrank (100)     Pivot High/Low (L, L)
   (ΔP - SMA50) / StDev50_pop     % of past 100 vols <= V[i]   Confirmed at i (bar i-L)
               │                           │                           │
               └───────────────────────────┴───────────────────────────┘
                                           │
                                           ▼
        MSB Trigger: Close crosses Last Pivot AND |MomZ| > InpMSBZScore
        ──> Locate Origin OB Candle (Last Opposite Candle in lookback 1..10)
        ──> Quality Score = min(100, |MomZ| * 20 + VolPercent * 0.5)
```

### 2.1. Momentum Z-Score vs. Volume Percentrank

Over rolling lookbacks of $N_m = 50$ and $N_v = 100$ bars, using single-pass prepared price $P_t$ (`InpSourcePrice`) and broker-arbitrated volume $V_t$ (`real_volume` when `SYMBOL_VOLUME_LIMIT > 0`, else `tick_volume`):

$$\Delta P_t = P_t - P_{t-1}, \qquad \mu_t = \frac{1}{50}\sum_{k=0}^{49} \Delta P_{t-k}, \qquad \sigma_t = \sqrt{\frac{1}{50}\sum_{k=0}^{49} (\Delta P_{t-k} - \mu_t)^2}$$

$$\text{MomentumZ}_t = \begin{cases} \dfrac{\Delta P_t - \mu_t}{\sigma_t}, & \text{if } \sigma_t > 10^{-12} \\ 0.0, & \text{otherwise} \end{cases}$$

$$\text{VolPercent}_t = \frac{100.0}{100} \sum_{k=1}^{100} \mathbf{1}\left(V_{t-k} \le V_t\right)$$

*Conceptual Contrast with VWAP V-Score:* Whereas a VWAP V-Score measures **price location** relative to a session mean (mean-reversion overextension), **Momentum Z-Score** measures the **rate of price change (bar velocity)** relative to recent bar volatility—verifying authentic breakout impulse at structure breaks.

### 2.2. Pivot Detection & Market Structure Breaks (MSB)

At closed bar $i \ge 2L$ ($L = \text{InpPivotLen}$), candidate pivot index $p = i - L$ confirms as a Pivot High ($\text{LastPH}$) or Pivot Low ($\text{LastPL}$) when no bar in $[p - L, p - 1]$ exceeds it and no bar in $[p + 1, p + L]$ equals or exceeds it (strictly non-repainting $L$-bar confirmation).

A Market Structure Break fires on closed bar $i$ when $P_t$ crosses the active structural pivot backed by sufficient momentum:

$$\text{isMSBBull}_i = \left(P_i > \text{LastPH}\right) \;\land\; \left(P_{i-1} \le \text{LastPH}\right) \;\land\; \left(\text{MomentumZ}_i > \text{InpMSBZScore}\right)$$
$$\text{isMSBBear}_i = \left(P_i < \text{LastPL}\right) \;\land\; \left(P_{i-1} \ge \text{LastPL}\right) \;\land\; \left(\text{MomentumZ}_i < -\text{InpMSBZScore}\right)$$

### 2.3. Order Block Origin, Quality Score & Mitigation

Upon an MSB, the engine scans backward $k = 1 \dots 10$ bars for the nearest opposite-colored candle (`close < open` for Bullish MSB; `close > open` for Bearish MSB) and defines:

$$\text{Top} = H_{\text{ob}}, \qquad \text{Bottom} = L_{\text{ob}}, \qquad \text{POC} = \frac{\text{Top} + \text{Bottom}}{2}$$

$$\text{QualityScore} = \min\Big(100.0,\; |\text{MomentumZ}_i| \cdot 20.0 + \text{VolPercent}_i \cdot 0.5\Big)$$

- **High-Probability Zone (HPZ):** Flagged whenever $\text{QualityScore} > 80.0$.
- **Mitigation Rule:** On subsequent closed bars, an active Bullish OB is mitigated if $L_t < \text{Bottom}$; an active Bearish OB is mitigated if $H_t > \text{Top}$.
- **Reliability (%):** Cumulative percentage of all detected Order Blocks that have been mitigated (`(TotalMitigated / TotalOBs) * 100.0`).

---

## 3. Quality Score, Display & Candle Source Matrices

### 3.1. Order Block Quality Score & Visual States

| State / Score | Classification | Visual Styling | Analytical Interpretation |
| :--- | :--- | :--- | :--- |
| `Score > 80%` (Unmitigated) | **High-Probability Zone (HPZ)** | Bright Cyan (`#1de9b6`) / Bright Red (`#ff5252`) + strong dotted POC | Extreme breakout momentum paired with high relative volume; premier retest zone |
| `50% <= Score <= 80%` (Unmitigated) | **Standard Institutional OB** | Teal (`#089981`) / Crimson (`#f23645`) + dotted POC | Valid impulse-backed structure break zone |
| `Score < 50%` (Unmitigated) | **Low-Conviction OB** | Standard OB palette | Weak momentum or sub-median volume; lower reaction expectation |
| Mitigated (`OB_MODE_HISTORICAL`) | **Broken / Tested OB** | Neutral Gray (`clrGray`) + gray dotted POC; label `+2` bars right | Historical liquidity reference retained up to mitigation bar (or extended if enabled) |
| Mitigated (`OB_MODE_PRESENT`) | **Cleared OB** | Removed from chart immediately | Keeps active chart focused strictly on unmitigated zones |

### 3.2. Display, Overlap & Candle Source Modes

| Setting | Mode | Operational Behavior |
| :--- | :--- | :--- |
| `InpDisplayMode` | `OB_MODE_HISTORICAL` | Retains mitigated Order Blocks in neutral gray (`InpExtendBroken` extends the newest `<= 2` within `50` bars). |
| `InpDisplayMode` | `OB_MODE_PRESENT` | Automatically deletes mitigated Order Blocks, displaying strictly active unmitigated zones. |
| `InpHideOverlaps` | `true` / `false` | When `true`, skips creating a new OB if its range intersects any existing unmitigated OB. |
| `InpSourcePrice` | `PRICE_CLOSE_STD` .. `PRICE_WEIGHTED_STD` | Standard OHLC candles for structure & OBs; selected price for Momentum Z / MSB triggers. |
| `InpSourcePrice` | `PRICE_HA_CLOSE` .. `PRICE_HA_WEIGHTED` | Single-pass Synthetic Heikin Ashi candles for pivots, OB detection, mitigation & Momentum Z. |

---

## 4. Enterprise MTF Fast-Path & Rendering Protocol

When `InpTimeframe > Period()` (e.g., projecting `M15` or `H1` MSB & Order Blocks onto an `M5` execution chart):

1. **HTF State Machine Execution:** `OnCalculate()` verifies HTF readiness via `CDataSync::EnsureHTFDataReady(...)` (`OnTimer()` polls once per second during startup) and executes `CMSBOBToolkitCalculator` directly on the higher-timeframe `CopyRates()` history—so OB start/mitigation timestamps and MSB lines align natively with true HTF structure.
2. **Two-Pointer Data Window Projection:** Projects the 4 Data Window metrics (`Reliability (%)`, `HP-OB Count`, `Active OBs`, `Momentum Z`) onto LTF candles via an $O(N)$ linear sweep and $O(\log N)$ `ArrayBsearch()` live-block snapping.
3. **Theme-Adaptive `BlendColor()` & Asymmetric Padding:** Automatically interpolates colors toward `CHART_COLOR_BACKGROUND` (works seamlessly on both white and dark charts), spaces mitigated OB `%` labels `+2` chart bars right of box edges, and applies asymmetric pixel padding (`+5.0 px` Bull / `-2.5 px` Bear) to keep `MSB` labels visually equidistant from trendlines.
4. **250 ms DirectX Throttle & Bounded ID Cleanup:** Updates chart objects in place at most once every `250 ms` and removes expired OB/MSB objects cleanly by unique monotonic ID (`ConsumeRemovedIDs`).

---

## 5. Parameters Reference

### === Timeframe Settings ===

- **`InpTimeframe`** (*default: `PERIOD_CURRENT`*): Calculation timeframe (`PERIOD_CURRENT` or higher HTF `PERIOD_M15` to `PERIOD_MN1`).
- **`InpMaxHTFBars`** (*default: `3000`*): Maximum HTF history bars processed in MTF mode (minimum: `200`).

### === Market Structure ===

- **`InpPivotLen`** (*default: `7`*): Left/Right pivot confirmation window (minimum: `1`).
- **`InpMSBZScore`** (*default: `0.5`*): Minimum Momentum Z-Score magnitude required to validate an MSB (minimum: `0.01`).
- **`InpSourcePrice`** (*default: `PRICE_CLOSE_STD`*): Applied price & candle source (7 Standard or 7 Synthetic Heikin Ashi modes).

### === Visuals ===

- **`InpDisplayMode`** (*default: `OB_MODE_HISTORICAL`*): Selects `OB_MODE_HISTORICAL` or `OB_MODE_PRESENT`.
- **`InpExtendRightBars`** (*default: `15`*): Number of chart bars active OB boxes extend past the current candle (labels sit at `+3` bars beyond the box).
- **`InpMaxMSBLines`** (*default: `40`*): Maximum historical MSB lines/labels retained on chart (`5 .. 200`).
- **`InpInstanceID`** (*default: `1`*): Unique integer identifier allowing multiple timeframes (e.g., `M15` and `H1`) on one chart.

### === Order Blocks ===

- **`InpMaxOBs`** (*default: `10`*): Maximum tracked Order Blocks in memory (`1 .. 100`).
- **`InpExtendBroken`** (*default: `false`*): Extends up to the `2` most recently mitigated OBs (if broken within the last `50` bars).
- **`InpHideOverlaps`** (*default: `false`*): Prevents overlapping new Order Blocks over existing active zones.

### === Colors & Styling ===

- **`InpBullColor`** (`C'8,153,129'`), **`InpBearColor`** (`C'242,54,69'`), **`InpHPZBullColor`** (`C'29,233,182'`), **`InpHPZBearColor`** (`C'255,82,82'`), **`InpNeutralColor`** (`clrGray`).
- **`InpPOCStyle`** (*default: `STYLE_DOT`*), **`InpPOCWidth`** (*default: `1`*), **`InpLabelFontSize`** (*default: `8`*).

---

## 6. Quantitative Trading Playbooks

```text
┌────────────────────────────────────────────────────────────────────────┐
│                    MSB & OB TOOLKIT PRO PLAYBOOKS                      │
├────────────────────────────────────────────────────────────────────────┤
│ 1. HPZ Institutional Retest: Wait for pullback into unmitigated > 80%  │
│                              HPZ OB POC (50% dotted midline) to enter. │
│ 2. MTF Structure + LTF Entry:Run M15/H1 MSB & OB on M5 chart; enter on │
│                              LTF rejection inside HTF HPZ zone.        │
│ 3. Synthetic HA Noise Filter:Select PRICE_HA_CLOSE to isolate clean    │
│                              swing OBs without micro-wick whipsaws.    │
│ 4. Reliability Regime Check: High Reliability (> 70%) signals frequent │
│                              retests; low % warns of runaway trends.   │
└────────────────────────────────────────────────────────────────────────┘
```

### 6.1. Playbook 1: High-Probability Zone (`HPZ > 80%`) POC Retest

- **Setup:** `InpPivotLen = 7`, `InpMSBZScore = 0.5`, `InpDisplayMode = OB_MODE_PRESENT`.
- **Execution:** When price creates a Bullish MSB and stamps an HPZ Order Block (`Score > 80%`, bright teal), place limit/confirmation watches along its **dotted 50% POC midline**. Stop loss resides just below `ob.bottom`.

### 6.2. Playbook 2: Multi-Timeframe HTF OB + LTF Confirmation

- **Setup:** On an `M5` chart, attach `MSB_OB_Toolkit_Pro` with `InpTimeframe = PERIOD_M15` or `PERIOD_H1`.
- **Logic:** Trade only in the direction of the latest HTF MSB when M5 price pulls back into an active unmitigated HTF Order Block and prints a lower-timeframe reversal signal.

### 6.3. Playbook 3: Clean Swing Filtering with Synthetic Heikin Ashi

- **Setup:** Set `InpSourcePrice = PRICE_HA_CLOSE`.
- **Logic:** Smooths out erratic candle color flips around consolidations, identifying clean institutional origin blocks and preventing premature wick-only mitigations.

### 6.4. Playbook 4: Statistical Reliability & HP-OB Screening

- **Logic:** Monitor `Reliability (%)` and `HP-OB Count` in the MT5 Data Window (`Ctrl+D`). Rising `HP-OB Count` (`>= 2`) alongside `Reliability > 50%` indicates active institutional liquidity zones with high historical retest rates.

> **Risk & Testing Disclaimer:** This indicator implements pivot structure breaks, momentum normalization, and order-block heuristics strictly for analytical and research purposes. It does not guarantee profitability or risk-free trading. All strategies and automated systems built upon this indicator require thorough out-of-sample validation and forward testing; historical backtest results do not guarantee future performance.

---

## 7. Data Window Buffer Map, Object Map & Developer API

**MSB & OB Toolkit Pro** exposes **4 native `DRAW_NONE` `INDICATOR_DATA` buffers** visible in the MT5 Data Window and directly readable by Expert Advisors via `CopyBuffer()`.

### Data Window & EA Output Buffer Indexing

| Buffer Index | Data Window Label | Buffer Type | Values & Meaning |
| :---: | :--- | :---: | :--- |
| **0** | `Reliability (%)` | `INDICATOR_DATA` (`DRAW_NONE`) | Cumulative percentage of mitigated OBs (`0.00 .. 100.00`) |
| **1** | `HP-OB Count` | `INDICATOR_DATA` (`DRAW_NONE`) | Count of currently active unmitigated High-Probability OBs (`Score > 80%`) |
| **2** | `Active OBs` | `INDICATOR_DATA` (`DRAW_NONE`) | Total count of currently active unmitigated Order Blocks |
| **3** | `Momentum Z` | `INDICATOR_DATA` (`DRAW_NONE`) | 50-bar price-change Momentum Z-Score on latest closed bar |

### Deterministic Chart Object Namespace

All objects share `MSB_<ChartID>_<EnumToString(CalcTimeframe)>_<PivotLen>_<InstanceID>_`:

- Order Blocks: `OB_B_<id>` (`OBJ_RECTANGLE`), `OB_P_<id>` (`OBJ_TREND` POC dotted midline), `OB_L_<id>` (`OBJ_TEXT` quality `%` label)
- Market Structure Breaks: `MSB_L_<id>` (`OBJ_TREND`), `MSB_T_<id>` (`OBJ_TEXT` `"MSB"` label)

### Expert Advisor Integration (`iCustom`)

```mql5
//--- Create handle for MSB & OB Toolkit Pro (M15 HTF Structure on current chart)
int handle = iCustom(_Symbol, _Period, "MSB_OB_Toolkit_Pro",
                     PERIOD_M15,                 // InpTimeframe
                     3000,                       // InpMaxHTFBars
                     7,                          // InpPivotLen
                     0.5,                        // InpMSBZScore
                     PRICE_CLOSE_STD,            // InpSourcePrice
                     OB_MODE_HISTORICAL,         // InpDisplayMode
                     15,                         // InpExtendRightBars
                     40,                         // InpMaxMSBLines
                     1,                          // InpInstanceID
                     10,                         // InpMaxOBs
                     false,                      // InpExtendBroken
                     false                       // InpHideOverlaps
                     // ... color & styling parameters fall back to defaults
                    );

if(handle == INVALID_HANDLE)
  {
   Print("Critical Error: Failed to create MSB_OB_Toolkit_Pro handle.");
   return;
  }

//--- Read latest finalized Data Window analytics on Closed Bar 1
double rel[], hpz[], act[], momz[];
ArraySetAsSeries(rel,  true);
ArraySetAsSeries(hpz,  true);
ArraySetAsSeries(act,  true);
ArraySetAsSeries(momz, true);

if(CopyBuffer(handle, 0, 1, 1, rel)  == 1 &&
   CopyBuffer(handle, 1, 1, 1, hpz)  == 1 &&
   CopyBuffer(handle, 2, 1, 1, act)  == 1 &&
   CopyBuffer(handle, 3, 1, 1, momz) == 1)
  {
   double reliability = rel[0];
   int    hp_ob_count = (int)hpz[0];
   int    active_obs  = (int)act[0];
   double momentum_z  = momz[0];

   if(reliability != EMPTY_VALUE && hp_ob_count > 0 && reliability >= 50.0)
     {
      // High-probability structural zones are active with strong historical retest reliability
     }
  }
```
