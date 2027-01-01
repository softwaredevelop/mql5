# Linear Regression Channel Pro (v2.00)

Straight-Segment Ordinary Least Squares (OLS) Regression Channel with Centered 2-Pass Numerical Precision, Ghost-Free Cleanup & Cold-Start-Safe Heikin Ashi Support

**Associated Source Files:**

- Wrapper Indicator: `MQL5\Indicators\LinearRegression_Channel_Pro.mq5` (`v2.00`)
- Core Calculation Engine: `MQL5\Include\MyIncludes\LinearRegression_Calculator.mqh` (`v4.10`)
- Shared Infrastructure: `MQL5\Include\MyIncludes\HeikinAshi_Tools.mqh` (`v3.10`)

---

## 1. Executive Summary & Architecture

**Linear Regression Channel Pro** projects a straight Ordinary Least Squares (OLS) regression centerline and two parallel residual boundaries across the **most recent $N$ bars** of the active chart timeframe. Unlike a moving regression curve (which plots only the endpoint of a sliding window on each bar), the static channel renders the full best-fit linear trendline and channel envelope over the current active regression regime `[rates_total - N .. rates_total - 1]`.

The `v2.00` / Engine `v4.10` Apex Edition resolves legacy numerical, Heikin Ashi, and visual-artifact defects while preserving 100% backward compatibility across existing engine callers and 4-parameter `iCustom()` templates.

```text
┌────────────────────────────────────────────────────────────────────────┐
│            STRAIGHT-SEGMENT LINEAR REGRESSION CHANNEL (N BARS)         │
├────────────────────────────────────────────────────────────────────────┤
│                                                                        │
│   Bars [0 .. T-N-1]          Bars [T-N .. T-1] (Active Window)         │
│   (EMPTY_VALUE — hidden)     ╱  Upper  = Reg(k) + Offset               │
│                             ╱   Middle = Reg(k)  (OLS Best Fit)        │
│                            ╱    Lower  = Reg(k) - Offset               │
│                                                                        │
│   • Centered 2-Pass OLS eliminates catastrophic cancellation           │
│   • m_last_static_start clears all stale preceding bars on jump/bar+   │
│   • m_ha_valid_bars guarantees valid recursive HA state from bar 0     │
└────────────────────────────────────────────────────────────────────────┘
```

### Engine vs. Wrapper Layered Architecture

```text
┌────────────────────────────────────────────────────────────────────────┐
│                      HeikinAshi_Tools.mqh (v3.10)                      │
│          Optional CHeikinAshi_Calculator Recursive Price Feed          │
└──────────────────────────────────┬─────────────────────────────────────┘
                                   │
                                   ▼
┌────────────────────────────────────────────────────────────────────────┐
│                 LinearRegression_Calculator.mqh (v4.10)                │
│   • Headless, thread-safe, zero-static-array OLS math engine           │
│   • Centered 2-pass kernel (EvaluateWindowOLS) & precomputed Sxx       │
│   • 3 public methods: Moving, StaticChannel, State (Slope, R2, Fcast)  │
│   • Reserve-backed caches (2048) & cold-start-safe HA subclass         │
└──────────────────────────────────┬─────────────────────────────────────┘
                                   │ Outputs Middle, Upper, Lower
                                   ▼
┌────────────────────────────────────────────────────────────────────────┐
│                LinearRegression_Channel_Pro.mq5 (v2.00)                │
│   Thin native-timeframe graphical shell (0 chart objects, 0 timers)    │
├──────────────────────────────────┬─────────────────────────────────────┤
│  Buffer Layer (3 Plots)          │  Validation & Price Routing         │
│  • Buffer 0: BufferUpper         │  • ResolveAppliedPrice() exact map  │
│  • Buffer 1: BufferLower         │  • Period/Deviation/Width guards    │
│  • Buffer 2: BufferMiddle        │  • Native redraw (no ChartRedraw)   │
└──────────────────────────────────┴─────────────────────────────────────┘
```

### High-Density Deployment Profile

- Zero `static` mutable arrays inside class methods (safe for >180 concurrent indicator instances).
- Zero heap allocations on live ticks (`ArrayResize(..., rates_total, 2048)` reserve capacity).
- Constant `O(m_period)` work per tick in static-channel mode regardless of chart history depth.
- Zero graphical chart objects and zero `ChartRedraw()` calls inside `OnCalculate()`.

---

## 2. Mathematical Foundations

### 2.1. Applied Price Resolution (Standard & Heikin Ashi)

In MQL5, `ENUM_APPLIED_PRICE` constants occupy integer values `1..7` (`PRICE_CLOSE = 1` through `PRICE_WEIGHTED = 7`), whereas `ENUM_APPLIED_PRICE_HA_ALL` encodes Heikin Ashi variants as negative integers (`PRICE_HA_CLOSE = -1` through `PRICE_HA_WEIGHTED = -7`). `ResolveAppliedPrice()` uses an explicit `switch` table to prevent arithmetic off-by-one mismatches.

| Applied Price Type | Formula (Standard OHLC or HA OHLC) |
| :--- | :--- |
| `CLOSE` / `OPEN` / `HIGH` / `LOW` | Direct series component $C_i$, $O_i$, $H_i$, or $L_i$ |
| `MEDIAN` | $(H_i + L_i) \cdot 0.5$ |
| `TYPICAL` | $(H_i + L_i + C_i) \cdot \frac{1}{3}$ (hoisted reciprocal `0.3333333333333333`) |
| `WEIGHTED` | $(H_i + L_i + 2 \cdot C_i) \cdot 0.25$ |

### 2.2. Closed-Form X-Axis Constants

For window length $N = \text{m\_period} \ge 2$ and equally spaced local bar coordinates $k \in \{0, 1, \dots, N - 1\}$:

$$\bar{x} = \frac{N - 1}{2}, \qquad S_{xx} = \sum_{k=0}^{N-1} \left(k - \bar{x}\right)^2 = \frac{N \left(N^2 - 1\right)}{12}$$

These values (`m_mean_x`, `m_sxx`, `m_inv_sxx`, `m_inv_period`) are precomputed once inside `Init()`. Legacy protected sums (`m_sum_x`, `m_sum_x2`, `m_denom_x`) are also populated in closed form for subclass compatibility.

### 2.3. Centered 2-Pass OLS Evaluation (`EvaluateWindowOLS`)

To eliminate **catastrophic cancellation** on high-price instruments (e.g., `US500`, `XAUUSD`, `ETHUSD`) with tight local variance, all sums are centered around the window mean $\bar{y}$:

**Pass 1 — Window Mean:**

$$\bar{y} = \frac{1}{N} \sum_{k=0}^{N-1} y_{\text{win}+k}$$

**Pass 2 — Centered Covariance & Variance:**

$$dx_k = k - \bar{x}, \qquad dy_k = y_{\text{win}+k} - \bar{y}$$

$$S_{xy} = \sum_{k=0}^{N-1} dx_k \cdot dy_k, \qquad S_{yy} = \sum_{k=0}^{N-1} dy_k^2$$

**Slope & Fitted Line Value:**

$$b = \begin{cases} \dfrac{S_{xy}}{S_{xx}}, & \text{if } S_{xx} > 10^{-16} \\ 0.0, & \text{otherwise} \end{cases}, \qquad \hat{y}(k) = \bar{y} + b \cdot (k - \bar{x})$$

**Coefficient of Determination $R^2$ (Engine `CalculateState()` method):**

$$R^2 = \begin{cases} \min\!\left(1.0, \; \max\!\left(0.0, \; \dfrac{S_{xy}^2}{S_{xx} \cdot S_{yy}}\right)\right), & \text{if } S_{xx} > 10^{-16} \;\land\; S_{yy} > 10^{-16} \\ 0.0, & \text{otherwise} \end{cases}$$

### 2.4. Channel Deviation Boundaries

Residuals are evaluated directly for maximum precision even when $R^2 \to 1$:

$$r_k = dy_k - b \cdot dx_k$$

1. **`DEVIATION_STANDARD` (Scaled Population Residual Standard Deviation):**
   $$\Delta_{\text{std}} = M \cdot \sqrt{\max\!\left(0.0, \; \frac{1}{N} \sum_{k=0}^{N-1} r_k^2\right)}$$
   where $M = \text{InpDeviations} > 0$.

2. **`DEVIATION_MAXIMUM` (Unscaled Maximum Residual Envelope):**
   $$\Delta_{\max} = \max_{0 \le k \le N-1} \left( \text{abs}(r_k) \right)$$
   Note: `InpDeviations` is intentionally ignored in `DEVIATION_MAXIMUM` mode so the channel bounds every sample point inside the window.

For each bar $k \in \{0, \dots, N-1\}$ at chart index $i = (T - N) + k$:

$$\text{Middle}[i] = \hat{y}(k), \qquad \text{Upper}[i] = \hat{y}(k) + \Delta, \qquad \text{Lower}[i] = \hat{y}(k) - \Delta$$

---

## 3. Mode & Version Comparison Matrices

### 3.1. Architecture Evolution Matrix (`v1.10 / v4.00` vs. `v2.00 / v4.10`)

| Engineering Dimension | Legacy (`v1.10` / Engine `v4.00`) | Apex Edition (`v2.00` / Engine `v4.10`) |
| :--- | :--- | :--- |
| **OLS Formulation** | Uncentered `N*SumY2 - SumY^2` (cancellation risk) | **Centered 2-pass OLS + closed-form `Sxx`** |
| **Heikin Ashi Static Cold-Start** | Read uninitialized `m_ha_*[start_prep - 1]` | **Guaranteed bar-0 seeding via `m_ha_valid_bars`** |
| **HA Single-Bar Edge Case** | Uninitialized slot when `rates_total == 1` | **Direct bar-0 HA calculation** |
| **HA Enum Mapping** | Fragile `-(int)InpSourcePrice` cast | **Explicit `ResolveAppliedPrice()` `switch` map** |
| **Stale Segment Cleanup** | Cleared only `start_prep - 1` (ghosts on jump) | **Clears full `[m_last_static_start .. start_prep - 1]`** |
| **Inner-Loop Arithmetic** | `MathPow(x, 2)` and `/ 2.0, / 3.0, / 4.0` | **Direct `res * res` and reciprocal multiplication** |
| **Heap Allocation Policy** | Unreserved `ArrayResize` | **Reserve capacity `2048` on all internal arrays** |
| **Header & Enum Guards** | Missing include guard & enum guard | **Full `#ifndef` guards + initialized constructor** |
| **Input & Pointer Safety** | Unvalidated inputs, missing `NULL` check | **Strict `INIT_PARAMETERS_INCORRECT` & `CheckPointer` guards** |

### 3.2. Channel Deviation Mode Matrix

| Mode (`ENUM_CHANNEL_MODE`) | Width Calculation | Uses `InpDeviations` | Outlier Sensitivity | Typical Use Case |
| :--- | :--- | :---: | :---: | :--- |
| `DEVIATION_STANDARD` | `M * sqrt(mean(residual^2))` | Yes (`> 0.0`) | Moderate (statistical) | Mean-reversion fades, dynamic fair-value bands |
| `DEVIATION_MAXIMUM` | `max(abs(residual))` | No (unscaled) | High (touches extremes) | Full price-envelope containment, extreme breakout detection |

### 3.3. Shared Engine Method Matrix (`CLinearRegressionCalculator`)

| Engine Method | Visual Shape | Historical Bars Updated per Tick | Repainting Behavior | Used By |
| :--- | :--- | :--- | :--- | :--- |
| `CalculateStaticChannel()` | Straight segment over last `N` bars | Last `N` bars + cleared tail | **Refits active window** (by design) | `LinearRegression_Channel_Pro.mq5` |
| `CalculateMoving()` | Continuous curved regression line | Forming bar only (`O(N)` window) | Zero repainting on closed bars | Rolling channel wrappers |
| `CalculateState()` | Slope, `R^2` `[0..1]`, endpoint forecast | Forming bar only (`O(N)` window) | Zero repainting on closed bars | Trend strength / R-Squared tools |

---

## 4. Execution, Synchronization & Refitting Protocol

`LinearRegression_Channel_Pro.mq5` operates strictly on the **native chart timeframe** (`_Period`) with no background timer and no cross-timeframe (`DataSync`) dependency.

### 4.1. Calculation Pipeline

1. **Chronological Enforcement:** `ArraySetAsSeries(..., false)` is executed on `time[]`, `open[]`, `high[]`, `low[]`, and `close[]` before any calculation call.
2. **Cold-Start / History-Shrink Guard:** When `prev_calculated <= 0` or `prev_calculated > rates_total`, all three indicator buffers are initialized to `EMPTY_VALUE` and `g_calculator.ResetState()` resets `m_last_static_start = -1` (and `m_ha_valid_bars = 0` in Heikin Ashi mode).
3. **Ghost-Free Window Shift:** On every call, `CalculateStaticChannel()` computes `start_prep = rates_total - m_period`. If the window has advanced past `m_last_static_start`, every index in `[m_last_static_start .. start_prep - 1]` is cleared to `EMPTY_VALUE`, preventing orphaned trail points even after multi-bar reconnect jumps.
4. **Cold-Start-Safe Heikin Ashi Update:** `CLinearRegressionCalculator_HA::PreparePriceSeries()` tracks `m_ha_valid_bars`. Whenever `old_ha_sz == 0`, `m_ha_valid_bars <= 0`, or `rates_total < m_ha_valid_bars`, recursion restarts from bar `0`. Otherwise, `ha_start` is clamped to `<= m_ha_valid_bars - 1` so `CHeikinAshi_Calculator` never reads an uncomputed previous bar.

### 4.2. Live-Window Refitting Notice (Critical for Backtesting & EAs)

By mathematical definition, a **straight-segment regression channel** recomputes the best-fit line and residual width across the entire active window `[rates_total - N .. rates_total - 1]` as each new tick and bar arrives. Consequently, historical values inside the active segment (`shift 1 .. N-1`) adjust dynamically to reflect the latest price sample. Only the current-bar projection (`shift = 0` in `iCustom()`) and closed-bar endpoint value represent the live regime at that moment in time.

---

## 5. Parameters Reference

The first 4 input parameters preserve exact names, types, and ordering from `v1.10` so legacy templates and 4-argument `iCustom()` calls remain 100% compatible.

### `=== Regression Settings ===`

| Parameter | Type | Default | Range / Validation |
| :--- | :--- | :--- | :--- |
| `InpRegressionPeriod` | `int` | `100` | Must be `>= 2`; otherwise `INIT_PARAMETERS_INCORRECT`. |
| `InpSourcePrice` | `ENUM_APPLIED_PRICE_HA_ALL` | `PRICE_CLOSE_STD` | Standard `PRICE_*_STD` or Heikin Ashi `PRICE_HA_*` (`-1` to `-7`). |
| `InpChannelMode` | `ENUM_CHANNEL_MODE` | `DEVIATION_STANDARD` | `DEVIATION_STANDARD` (scaled) or `DEVIATION_MAXIMUM` (unscaled envelope). |
| `InpDeviations` | `double` | `2.0` | Must be `> 0.0` when `DEVIATION_STANDARD` is active; ignored in `DEVIATION_MAXIMUM`. |

### `=== Visual Settings ===`

| Parameter | Type | Default | Range / Validation |
| :--- | :--- | :--- | :--- |
| `InpColorUpper` | `color` | `clrDodgerBlue` | Upper channel boundary color (Buffer 0). |
| `InpColorLower` | `color` | `clrDodgerBlue` | Lower channel boundary color (Buffer 1). |
| `InpColorMiddle` | `color` | `clrRed` | Regression centerline color (Buffer 2). |
| `InpStyleBands` | `ENUM_LINE_STYLE` | `STYLE_DOT` | Line style shared by Upper and Lower bands. |
| `InpStyleMiddle` | `ENUM_LINE_STYLE` | `STYLE_SOLID` | Line style of the Regression centerline. |
| `InpWidthBands` | `int` | `1` | Must be within `1` to `5`. |
| `InpWidthMiddle` | `int` | `2` | Must be within `1` to `5`. |

---

## 6. Quantitative Trading Playbooks & Risk Disclaimer

```text
┌────────────────────────────────────────────────────────────────────────┐
│              LINEAR REGRESSION CHANNEL TRADING PLAYBOOKS               │
├────────────────────────────────────────────────────────────────────────┤
│ 1. Channel Mean Reversion:  Fade closed-bar rejections at +/-2.0 sigma │
│                             back toward the OLS regression centerline. │
│ 2. Breakout Regime Shift:   Confirm sustained closes outside the       │
│                             maximum or 2.0-sigma envelope.             │
│ 3. HA Noise-Filtered Slope: Apply PRICE_HA_CLOSE or PRICE_HA_TYPICAL   │
│                             to dampen wick noise on volatile FX/metals.│
└────────────────────────────────────────────────────────────────────────┘
```

### 6.1. Statistical Mean Reversion (Balanced Regimes)

- **Setup:** A moderately sloped or flat `DEVIATION_STANDARD` (`2.0`) channel encapsulates cleanly oscillating price action.
- **Execution:** Wait for price to tag or pierce the Upper/Lower band and confirm reversal back inside the channel on a closed bar. Target the Regression centerline (`Buffer 2`), placing an explicit Stop Loss beyond the rejection extreme.

### 6.2. Structural Breakout & Trend Continuation

- **Setup:** Use `DEVIATION_MAXIMUM` (or `DEVIATION_STANDARD` at `2.0–2.5`) to mark the current window's statistical ceiling and floor.
- **Execution:** A decisive closed-bar acceptance beyond the boundary indicates potential regime transition rather than mean reversion. Avoid fading against sharp slope expansion; wait for a pullback test or confirm trend linearity using the engine's `CalculateState()` ($R^2$ and Slope) in downstream strategies.

### 6.3. Heikin Ashi Smoothed Regime Framing

- Switch `InpSourcePrice` to `PRICE_HA_CLOSE` or `PRICE_HA_TYPICAL` when trading wick-heavy instruments (e.g., gold, crypto, or lower-timeframe FX). The `v2.00` engine guarantees exact recursive HA initialization from bar `0` for distortion-free centerline alignment.

### Out-of-Sample Testing & Risk Disclaimer

This indicator and its companion code snippet implement deterministic statistical calculations for analytical and educational use only. **No profitability, predictive accuracy, or risk-free outcome is promised or implied.** Any trading rule built around regression channels must undergo rigorous out-of-sample testing, walk-forward validation (accounting carefully for static-window refitting in Strategy Tester), realistic transaction-cost modeling (spread, commission, slippage), and disciplined risk management with explicit Stop Loss protection. Past performance and historical backtests do not guarantee future results.

---

## 7. Buffer / Object Map & `iCustom()` EA Integration Snippet

### 7.1. Indicator Buffer Allocation

> **Important Buffer Ordering:** Unlike middle-first channel indicators, `BufferMiddle` is assigned to **Buffer 2** (not Buffer 0).

| Buffer Index | Identifier | Buffer Type | Visual Plot | Content Description |
| :---: | :--- | :--- | :--- | :--- |
| `0` | `BufferUpper` | `INDICATOR_DATA` | Plot 1 (`DRAW_LINE`) | Upper channel boundary (`EMPTY_VALUE` prior to `rates_total - N`). |
| `1` | `BufferLower` | `INDICATOR_DATA` | Plot 2 (`DRAW_LINE`) | Lower channel boundary (`EMPTY_VALUE` prior to `rates_total - N`). |
| `2` | `BufferMiddle` | `INDICATOR_DATA` | Plot 3 (`DRAW_LINE`) | OLS regression centerline (`EMPTY_VALUE` prior to `rates_total - N`). |

**Chart Objects:** None. `LinearRegression_Channel_Pro` creates zero chart objects.

**Public Engine API (`LinearRegression_Calculator.mqh v4.10`):**

- `Init(period, mode, deviations)` / `Init(period)`
- `ResetState()`
- `CalculateStaticChannel(rates_total, open, high, low, close, price_type, middle_buf, upper_buf, lower_buf)`
- `CalculateMoving(rates_total, prev_calculated, open, high, low, close, price_type, middle_buf, upper_buf, lower_buf)`
- `CalculateState(rates_total, prev_calculated, open, high, low, close, price_type, out_slope, out_r2, out_forecast)`

### 7.2. Reference `iCustom()` EA Integration Snippet (Read-Only Telemetry)

This snippet reads the live endpoint (`shift = 0`) and prior point (`shift = 1`) from the current chart timeframe using the backward-compatible 4-argument parameter list. No trade orders are sent.

```mql5
//+------------------------------------------------------------------+
//|                                   EA_LinReg_Channel_Interface.mq5|
//|                                          Copyright 2026, xxxxxxxx|
//+------------------------------------------------------------------+
#property copyright   "Copyright 2026, xxxxxxxx"
#property version     "1.00"
#property description "Read-only iCustom() integration example for LinearRegression_Channel_Pro v2.00."

//--- Shared enums (ENUM_CHANNEL_MODE & ENUM_APPLIED_PRICE_HA_ALL)
#include <MyIncludes\LinearRegression_Calculator.mqh>

//--- EA Inputs
input group "=== LinReg Channel Parameters ==="
input int                       InpRegPeriod  = 100;                // Regression Window Period
input ENUM_APPLIED_PRICE_HA_ALL InpRegPrice   = PRICE_CLOSE_STD;    // Applied Price Source
input ENUM_CHANNEL_MODE         InpRegMode    = DEVIATION_STANDARD; // Deviation Mode
input double                    InpRegDev     = 2.0;                // Deviation Multiplier

//--- Global Indicator Handle
int g_linreg_handle = INVALID_HANDLE;

//+------------------------------------------------------------------+
//| Expert initialization function                                   |
//+------------------------------------------------------------------+
int OnInit()
  {
   if(InpRegPeriod < 2 || (InpRegMode == DEVIATION_STANDARD && InpRegDev <= 0.0))
     {
      Print("EA Error: Invalid LinReg Channel input parameters.");
      return INIT_PARAMETERS_INCORRECT;
     }

   if(g_linreg_handle != INVALID_HANDLE)
      IndicatorRelease(g_linreg_handle);

   // Pass first 4 core parameters (visual inputs default automatically)
   g_linreg_handle = iCustom(_Symbol,
                             _Period,
                             "LinearRegression_Channel_Pro",
                             InpRegPeriod,
                             InpRegPrice,
                             InpRegMode,
                             InpRegDev);

   if(g_linreg_handle == INVALID_HANDLE)
     {
      PrintFormat("EA Error: Failed to create LinearRegression_Channel_Pro handle. Error Code: %d",
                  GetLastError());
      return INIT_FAILED;
     }

   return INIT_SUCCEEDED;
  }

//+------------------------------------------------------------------+
//| Expert deinitialization function                                 |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
  {
   if(g_linreg_handle != INVALID_HANDLE)
     {
      IndicatorRelease(g_linreg_handle);
      g_linreg_handle = INVALID_HANDLE;
     }
  }

//+------------------------------------------------------------------+
//| Helper: Read Upper (0), Lower (1), and Middle (2) at shift       |
//+------------------------------------------------------------------+
bool ReadChannelAtShift(const int shift, double &upper, double &lower, double &middle)
  {
   upper  = EMPTY_VALUE;
   lower  = EMPTY_VALUE;
   middle = EMPTY_VALUE;

   if(g_linreg_handle == INVALID_HANDLE || BarsCalculated(g_linreg_handle) <= shift)
      return false;

   double u_buf[1], l_buf[1], m_buf[1];
   if(CopyBuffer(g_linreg_handle, 0, shift, 1, u_buf) < 1 ||
      CopyBuffer(g_linreg_handle, 1, shift, 1, l_buf) < 1 ||
      CopyBuffer(g_linreg_handle, 2, shift, 1, m_buf) < 1)
      return false;

   if(u_buf[0] == EMPTY_VALUE || l_buf[0] == EMPTY_VALUE || m_buf[0] == EMPTY_VALUE)
      return false;

   upper  = u_buf[0];
   lower  = l_buf[0];
   middle = m_buf[0];
   return true;
  }

//+------------------------------------------------------------------+
//| Expert tick function (read-only telemetry; no order execution)   |
//+------------------------------------------------------------------+
void OnTick()
  {
   double u0, l0, m0;
   double u1, l1, m1;

   if(!ReadChannelAtShift(0, u0, l0, m0) || !ReadChannelAtShift(1, u1, l1, m1))
      return;

   double close_arr[1];
   if(CopyClose(_Symbol, _Period, 0, 1, close_arr) < 1)
      return;

   const double price = close_arr[0];
   const double width = u0 - l0;
   const double pos_pct = (width > 1.0e-12) ? ((price - l0) / width) * 100.0 : 50.0;
   const double slope_per_bar = m0 - m1;

   Comment(StringFormat("LinReg Channel Pro v2.00 Telemetry:\n"
                        "Upper (Buf 0):  %.*f\n"
                        "Middle (Buf 2): %.*f (Slope/bar: %.*f)\n"
                        "Lower (Buf 1):  %.*f\n"
                        "Price Position: %.1f%% of channel width",
                        _Digits, u0,
                        _Digits, m0, _Digits + 2, slope_per_bar,
                        _Digits, l0,
                        pos_pct));
  }
//+------------------------------------------------------------------+
```
