# Previous Highs & Lows Pro (v1.10)

## Institutional Multi-Horizon Highs, Lows, 50% Midpoints & Percentile Liquidity Zones Overlay

**Enterprise Ultra Edition — Pine Script v6 Port with H4/Yearly Aggregation, BlendColor Gradients & EA Buffers for MetaTrader 5*

---

## 1. Executive Summary & Clean-Slate Architecture

**Previous Highs & Lows Pro (v1.10)** is a multi-horizon structural price-level overlay engineered for MetaTrader 5. Evolved from TradingView Pine Script v6 and expanded for institutional multi-timeframe analysis, it projects historical Highs, Lows, independent **50% Equilibrium Midpoints**, vertical period dividers, and **Percentile Liquidity Zones** across six horizons: **Hourly (`H1`)**, **4-Hour (`H4`)**, **Daily (`D1`)**, **Weekly (`W1`)**, **Monthly (`MN1`)**, and **Yearly (`12M`)**.

Unlike static pivot indicators, **Previous Highs & Lows Pro** combines clean in-place object management (`250 ms` DirectX render throttling, zero flicker), dynamic RGB background blending (`BlendColor`) that adapts automatically to both light and dark chart themes, `0`-index support for isolating the current forming period alone, and **5 hidden `INDICATOR_CALCULATIONS` buffers** for direct Expert Advisor consumption via `iCustom()`:

```text
┌────────────────────────────────────────────────────────────────────────┐
│            PREVIOUS HIGHS & LOWS PRO ARCHITECTURAL OVERVIEW            │
├────────────────────────────────────────────────────────────────────────┤
│ 1. 6 Horizon Frequencies      • H1, H4, D1, W1, MN1 + dynamic Yearly   │
│    (Including Yearly Agg.)      aggregation from PERIOD_MN1 candles    │
├────────────────────────────────────────────────────────────────────────┤
│ 2. Independent 50% Midpoints  • Separate InpMidShowLast depth (0..N)   │
│    (M0, M1, M2 Equilibrium)     calculated without skewing H/L zones   │
├────────────────────────────────────────────────────────────────────────┤
│ 3. Percentile Liquidity Areas • Exact linear-interpolation percentiles │
│    (Top P(100-W), Btm P(W))     strictly over [0 .. InpShowLast]       │
├────────────────────────────────────────────────────────────────────────┤
│ 4. Adaptive BlendColor Engine • Reads CHART_COLOR_BACKGROUND for smooth│
│    (Light & Dark Theme Safe)    fade gradients & pastel zone fills     │
├────────────────────────────────────────────────────────────────────────┤
│ 5. Dual Output Architecture   • Flicker-free in-place chart objects +  │
│                                 5 hidden EA buffers via CopyBuffer()   │
└────────────────────────────────────────────────────────────────────────┘
```

---

## 2. Mathematical Foundations: Aggregation, Percentiles & Color Blending

```text
   BASE TIMEFRAME RATES (H1 / H4 / D1 / W1 / MN1 or Yearly Aggregated)
                                    │
                                    ▼
       SPHLLevel[0 .. max(ShowLast, MidShowLast)]
       ├── high[i], low[i], mid[i] = 0.5 * (high[i] + low[i]), time[i]
       │
       ├──> Sort H & L strictly across [0 .. ShowLast] (hl_count elements)
       │    ├── Top Zone = [Max(H), Percentile(H, 100 - InpAreasWidth)]
       │    └── Btm Zone = [Percentile(L, InpAreasWidth), Min(L)]
       │
       └──> Render H/L Lines, Midpoint Lines, Labels (with Timestamps) & EA Buffers
```

### 2.1. Multi-Horizon Extraction & Yearly Aggregation

For index $i = 0$ (current forming period) through $i = \max(\text{InpShowLast}, \text{InpMidShowLast})$ (past closed periods), each structural record stores:

$$\text{High}_i = \max(\text{Period}_i), \qquad \text{Low}_i = \min(\text{Period}_i), \qquad \text{Mid}_i = \frac{\text{High}_i + \text{Low}_i}{2}$$

When `InpFrequency = PHL_FREQ_YEAR` (which lacks a native MT5 `ENUM_TIMEFRAMES` constant), `AggregateYearlyLevels()` scans `PERIOD_MN1` bars backward and groups months by `MqlDateTime.year`, reconstructing exact yearly start timestamps, highs, lows, and midpoints. Setting `InpShowLast = 0` or `InpMidShowLast = 0` isolates strictly index `0` (the active forming period).

### 2.2. Linear-Interpolation Percentile Liquidity Zones

Strictly across the `hl_count = InpShowLast + 1` periods (unaffected by `InpMidShowLast` or `InpFilterByPos`), `CalcPercentileSorted()` sorts Highs and Lows in ascending order ($v_0 \le v_1 \le \dots \le v_{K-1}$) and evaluates continuous percentile $p \in [0, 100]$:

$$\text{pos} = \frac{p}{100.0} \cdot (K - 1), \qquad \text{lo} = \lfloor \text{pos} \rfloor, \qquad \text{hi} = \lceil \text{pos} \rceil$$

$$P(p) = v_{\text{lo}} + (\text{pos} - \text{lo}) \cdot (v_{\text{hi}} - v_{\text{lo}})$$

- **Top Liquidity Zone (`AreaTop`):** Bounded between $v_{K-1} = \max(H)$ and $P_H(100 - \text{InpAreasWidth})$.
- **Bottom Liquidity Zone (`AreaBtm`):** Bounded between $P_L(\text{InpAreasWidth})$ and $v_0 = \min(L)$.
- **Zero-Period Guard:** When `hl_count < 2` (`InpShowLast = 0`), area boxes are automatically suppressed to avoid degenerate zero-height rectangles.

### 2.3. Position Filtering & RGB Background Blending

- **Position Filtering (`InpFilterByPos = true`):** Displays a historical High level $H_i$ only if $\text{Close}_{\text{current}} \le H_i$ (overhead resistance), and a historical Low level $L_i$ only if $\text{Close}_{\text{current}} \ge L_i$ (underlying support). Midpoint lines remain visible independently as bidirectional equilibrium magnets.
- **Gradient & Fill Blending (`BlendColor`):** Because MT5 `OBJ_TREND` and `OBJ_RECTANGLE` lack native alpha channels, each color channel $(R, G, B)$ is linearly interpolated toward `CHART_COLOR_BACKGROUND` using fade ratio $\alpha_i = \frac{i}{\max(1, \text{ShowLast})} \cdot \frac{\text{InpMinTransp}}{100.0}$.

---

## 3. Horizon & Feature Configuration Matrices

### 3.1. Supported Timeframe Horizons (`ENUM_PHL_FREQUENCY`)

| Setting | Base MT5 Timeframe | Aggregation Behavior | Primary Analytical Role |
| :--- | :---: | :--- | :--- |
| `PHL_FREQ_HOUR` | `PERIOD_H1` | Direct `CopyRates` | Micro intraday liquidity sweeps on M1/M5 charts |
| `PHL_FREQ_H4` | `PERIOD_H4` | Direct `CopyRates` | Session swing structure & 4-hour equilibrium tracking |
| `PHL_FREQ_DAY` | `PERIOD_D1` | Direct `CopyRates` | Classic PDH/PDL, daily 50% midpoint & range compression |
| `PHL_FREQ_WEEK` | `PERIOD_W1` | Direct `CopyRates` | Macro weekly highs/lows & institutional liquidity pools |
| `PHL_FREQ_MONTH` | `PERIOD_MN1` | Direct `CopyRates` | Major monthly structural support/resistance zones |
| `PHL_FREQ_YEAR` | `PERIOD_MN1` | Grouped by calendar year | Multi-year institutional high/low extremes & yearly 50% |

### 3.2. Visual & Filtering Controls

| Feature | Behavior When Enabled | Behavior When Disabled / `0` |
| :--- | :--- | :--- |
| `InpShowLast` (`N >= 0`) | Draws current (`0`, dashed) + `N` closed High/Low levels (`1..N`, solid). | `0` isolates strictly current forming High/Low (suppresses area boxes). |
| `InpShowMidLines` / `InpMidShowLast` | Draws 50% Midpoint lines labeled `M0..Mk` (`M0` dashed, `1..k` `InpMidStyle`). | Cleanly removes all `ML_*` and `MT_*` objects from the chart. |
| `InpFilterByPos` | Hides breached Highs below price and breached Lows above price. | Displays full historical High/Low ladder regardless of price location. |
| `InpShowAreas` | Renders Top & Bottom percentile `OBJ_RECTANGLE` liquidity bands behind candles. | Cleanly removes `AreaTop` and `AreaBtm` objects. |

---

## 4. Asynchronous Synchronization, Throttling & Object Lifecycle

1. **Asynchronous HTF Readiness (`CDataSync`):** `OnCalculate()` gates execution via `CDataSync::EnsureHTFDataReady(_Symbol, base_tf, req_bars)`. When attaching a higher horizon (e.g., `Week` or `Year` on an `M15` chart), `OnTimer()` polls once per second and triggers immediate rendering once broker history arrives.
2. **In-Place Upsert & Stale Cleanup:** Instead of deleting and recreating all chart objects on every tick, `RenderChartVisuals()` updates coordinates in place (`ObjectMove`) and removes only filtered or out-of-range indices (`RemoveOwnedObject`).
3. **250 ms DirectX Render Throttle:** Chart object updates and `ChartRedraw(0)` are throttled to at most once every `250 ms` via `GetTickCount64()`, keeping UI threads responsive across 14+ simultaneous windows.
4. **Multi-Instance Namespace Isolation:** All chart objects share `PHL_<ChartID>_<Frequency>_<ShowLast>_<InstanceID>_`, allowing multiple horizons (e.g., `H4` Instance 1 + `D1` Instance 2 + `W1` Instance 3) on the exact same chart without collisions.

---

## 5. Parameters Reference

### === Previous Highs & Lows Core Settings ===

- **`InpShowLast`** (*default: `4`*): Number of closed historical periods to display in addition to current period `0` (`0` = current period only).
- **`InpFrequency`** (*default: `PHL_FREQ_DAY`*): Horizon frequency (`PHL_FREQ_HOUR`, `PHL_FREQ_H4`, `PHL_FREQ_DAY`, `PHL_FREQ_WEEK`, `PHL_FREQ_MONTH`, `PHL_FREQ_YEAR`).
- **`InpAreasWidth`** (*default: `20.0`*): Percentile band width in percent (`0.0 .. 100.0`). Top area spans `[Max, P(100 - Width)]`; Bottom area spans `[P(Width), Min]`.
- **`InpFilterByPos`** (*default: `false`*): When `true`, filters out Highs below `close` and Lows above `close`.
- **`InpInstanceID`** (*default: `1`*): Unique integer identifier allowing multiple horizons simultaneously on the same chart.

### === Midpoint (50%) Equilibrium Lines ===

- **`InpShowMidLines`** (*default: `true`*): Toggles 50% High-Low midpoint lines.
- **`InpMidShowLast`** (*default: `2`*): Independent midpoint depth (`0` = current period only, `1` = current + previous, etc.).
- **`InpMidColor`** (*default: `clrDodgerBlue`*): Base color for midpoint lines and `M0..Mk` labels.
- **`InpMidStyle`** (*default: `STYLE_DOT`*): Line style for historical closed period midpoints (`index 0` uses `STYLE_DASH`).

### === Style & Visuals ===

- **`InpShowPrevHighs`** (*default: `true`*) / **`InpPrevHighColor`** (*default: `C'242,54,69'`*): Visibility and color for High lines and labels.
- **`InpShowPrevLows`** (*default: `true`*) / **`InpPrevLowColor`** (*default: `C'8,153,129'`*): Visibility and color for Low lines and labels.
- **`InpMinTransp`** (*default: `80.0`*): Maximum fade percentage (`0 .. 100`) toward chart background for the oldest period index.
- **`InpShowVLines`** (*default: `true`*) / **`InpVLineColor`** (*default: `clrGray`*): Toggles vertical period boundary dividers.
- **`InpShowAreas`** (*default: `true`*), **`InpTopAreaColor`**, **`InpBtmAreaColor`**, **`InpAreaTransp`** (*default: `80.0`*): Controls top/bottom percentile zone rectangles.
- **`InpLabelOffsetBars`** (*default: `1`*) / **`InpFontSize`** (*default: `8`*): Label horizontal bar offset and `Trebuchet MS` font size.

---

## 6. Quantitative Trading Playbooks

```text
┌────────────────────────────────────────────────────────────────────────┐
│                 PREVIOUS HIGHS & LOWS PRO PLAYBOOKS                    │
├────────────────────────────────────────────────────────────────────────┤
│ 1. PDH / PDL Liquidity Sweep:  Price wicks above Prev1 High (index 1)  │
│                                and closes back below -> Fade to M1/PDL.│
│ 2. 50% Equilibrium Magnet:     Failed breakouts or mid-session pullbacks│
│                                gravitate cleanly toward M0 / M1 (50%). │
│ 3. Percentile Liquidity Zone:  Multi-day clusters inside AreaTop/AreaBtm│
│                                mark institutional supply/demand walls. │
│ 4. Multi-Horizon Stacking:     Attach H4 (ID=1) + D1 (ID=2) + W1 (ID=3)│
│                                to map nested fractal market structure. │
└────────────────────────────────────────────────────────────────────────┘
```

### 6.1. Playbook 1: Previous Day High/Low Liquidity Sweep (`PHL_FREQ_DAY`)

- **Setup:** `InpFrequency = PHL_FREQ_DAY`, `InpShowLast = 2`, `InpShowMidLines = true`, `InpMidShowLast = 1`.
- **Logic:** When intraday price pierces `Prev1 High` (label `1`) with an elongated rejection wick and closes back inside yesterday’s range on M15, liquidity above `PDH` has been swept; target `M1` (yesterday’s 50% midpoint) or `M0` (today’s 50% midpoint).

### 6.2. Playbook 2: 4-Hour (`H4`) + Daily (`D1`) Nested Structure

- **Setup:** Attach Instance 1 (`PHL_FREQ_H4`, `InpShowLast = 2`, `InpInstanceID = 1`) and Instance 2 (`PHL_FREQ_DAY`, `InpShowLast = 4`, `InpInstanceID = 2`) simultaneously.
- **Logic:** Overlapping `H4` and `D1` levels or converging `M0`/`M1` 50% midpoints create high-confluence intraday inflection zones.

### 6.3. Playbook 3: Percentile Liquidity Zone Rejection (`AreaTop` / `AreaBtm`)

- **Setup:** `InpShowLast = 4`, `InpAreasWidth = 20.0`, `InpShowAreas = true`.
- **Logic:** `AreaTop` highlights the upper 20th-percentile cluster of the last 5 periods’ highs; `AreaBtm` highlights the lower 20th-percentile cluster of lows. Strong momentum rejections out of these shaded liquidity pools signal institutional absorption.

### 6.4. Playbook 4: Active Session Range Isolation (`InpShowLast = 0`)

- **Setup:** Set `InpShowLast = 0`, `InpMidShowLast = 0`, `InpFrequency = PHL_FREQ_DAY`.
- **Logic:** Keeps the chart completely clean—drawing strictly today’s developing High, Low, and 50% Midpoint (`0` and `M0`).

> **Risk & Testing Disclaimer:** This indicator computes historical price-structure coordinates and percentiles strictly for analytical and research purposes. It does not guarantee profitability or risk-free trading. All strategies and automated systems built upon this indicator require thorough out-of-sample validation and forward testing; historical backtest results do not guarantee future performance.

---

## 7. Buffer Map, Graphical Object Map & Developer API

Although **Previous Highs & Lows Pro** draws directly via chart objects (`#property indicator_plots 0`), it exposes **5 hidden `INDICATOR_CALCULATIONS` buffers** updated on `rates_total - 1` for zero-overhead Expert Advisor integration via `iCustom()`.

### Hidden EA Calculation Buffer Indexing

| Buffer Index | Identifier | Buffer Type | Values & Meaning (`rates_total - 1`) |
| :---: | :--- | :---: | :--- |
| **0** | `BufferPrev1High` | `INDICATOR_CALCULATIONS` | Previous closed period High (`g_levels[1].high`, or `g_levels[0].high` if `ShowLast == 0`) |
| **1** | `BufferPrev1Low` | `INDICATOR_CALCULATIONS` | Previous closed period Low (`g_levels[1].low`, or `g_levels[0].low` if `ShowLast == 0`) |
| **2** | `BufferTopZoneP` | `INDICATOR_CALCULATIONS` | Top liquidity zone lower boundary (`P(100 - InpAreasWidth)`) |
| **3** | `BufferBtmZoneP` | `INDICATOR_CALCULATIONS` | Bottom liquidity zone upper boundary (`P(InpAreasWidth)`) |
| **4** | `BufferPrev1Mid` | `INDICATOR_CALCULATIONS` | Previous closed period 50% Midpoint (`g_levels[1].mid`, or `g_levels[0].mid` if `ShowLast == 0`) |

### Deterministic Chart Object Namespace

All objects share `PHL_<ChartID>_<EnumToString(InpFrequency)>_<InpShowLast>_<InpInstanceID>_`:

- Highs: `HL_<i>` (`OBJ_TREND`) and `HT_<i>` (`OBJ_TEXT`, text `<i>`, timestamp tooltip)
- Lows: `LL_<i>` (`OBJ_TREND`) and `LT_<i>` (`OBJ_TEXT`, text `<i>`, timestamp tooltip)
- Midpoints: `ML_<i>` (`OBJ_TREND`) and `MT_<i>` (`OBJ_TEXT`, text `M<i>`, timestamp tooltip)
- Dividers: `VL_<i>` (`OBJ_VLINE`)
- Liquidity Areas: `AreaTop` and `AreaBtm` (`OBJ_RECTANGLE`, `OBJPROP_BACK = true`)

### Expert Advisor Integration (`iCustom`)

```mql5
//--- Create handle for Previous Highs & Lows Pro (Daily Horizon, Last 4 + 2 Midpoints)
int handle = iCustom(_Symbol, _Period, "Previous_Highs_Lows_Pro",
                     4,                          // InpShowLast
                     PHL_FREQ_DAY,               // InpFrequency
                     20.0,                       // InpAreasWidth
                     false,                      // InpFilterByPos
                     1,                          // InpInstanceID
                     true,                       // InpShowMidLines
                     2                           // InpMidShowLast
                     // ... visual parameters fall back to defaults
                    );

if(handle == INVALID_HANDLE)
  {
   Print("Critical Error: Failed to create Previous_Highs_Lows_Pro handle.");
   return;
  }

//--- Read Previous Day High, Low, 50% Midpoint & Liquidity Zone Boundaries
double pdh[], pdl[], top_p[], btm_p[], pdm[];
ArraySetAsSeries(pdh,   true);
ArraySetAsSeries(pdl,   true);
ArraySetAsSeries(top_p, true);
ArraySetAsSeries(btm_p, true);
ArraySetAsSeries(pdm,   true);

if(CopyBuffer(handle, 0, 0, 1, pdh)   == 1 &&
   CopyBuffer(handle, 1, 0, 1, pdl)   == 1 &&
   CopyBuffer(handle, 2, 0, 1, top_p) == 1 &&
   CopyBuffer(handle, 3, 0, 1, btm_p) == 1 &&
   CopyBuffer(handle, 4, 0, 1, pdm)   == 1)
  {
   double prev_day_high = pdh[0];
   double prev_day_low  = pdl[0];
   double prev_day_mid  = pdm[0];
   double top_zone_edge = top_p[0];
   double btm_zone_edge = btm_p[0];

   if(prev_day_high != EMPTY_VALUE && prev_day_low != EMPTY_VALUE)
     {
      // Use prev_day_high, prev_day_low, prev_day_mid & liquidity zone edges in EA logic
     }
  }
```
