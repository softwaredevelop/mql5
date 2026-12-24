# ADX Pro (v4.00)

## Institutional Welles Wilder Average Directional Index & Fused DMI Suite with Heikin Ashi & Two-Pointer MTF Fast-Path

**Enterprise Apex Edition — Pipelined FMA Wilder Smoothing, State-Safe Incremental DSP & Zero-Lag MTF Engine for MetaTrader 5*

---

## 1. Executive Summary & Architecture Overview

**ADX Pro (v4.00)** is an institutional-grade trend-strength and directional momentum indicator built around J. Welles Wilder's Average Directional Index (`ADX`) and Directional Movement System (`+DI`, `-DI`).

Standard ADX implementations suffer from runtime division overhead inside smoothing loops, unguarded division-by-zero risks on flat/illiquid bars, full history recalculations on live ticks, and severe MTF slowdowns caused by per-bar `iBarShift()` calls. **ADX Pro (v4.00)** eliminates these bottlenecks using a **3-tier decoupled architecture**:

```text
┌──────────────────────────────────────────────────────────────────────────────┐
│                     ADX PRO (v4.00) 3-TIER ARCHITECTURE                      │
├───────────────────────────────────────────────────────────────────────────────┤
│ 1. DMI_Engine.mqh (v1.40)        • Fused +DM, -DM, TR & Wilder Smoothing     │
│                                  • Single-Pass Heikin Ashi Subclass (_HA)    │
│                                  • 1.0e-12 Epsilon Guard & Clean Warmup      │
├──────────────────────────────────────────────────────────────────────────────┤
│ 2. ADX_Calculator.mqh (v3.40)    • Division-Free FMA ADX Smoothing on DX     │
│                                  • State-Safe 2048-Reserved Internal DX Cache│
│                                  • Polymorphic Standard & HA Factory         │
├──────────────────────────────────────────────────────────────────────────────┤
│ 3. ADX_Pro.mq5 (v4.00 Wrapper)   • Atomic CopyRates() & Two-Pointer O(N) MTF │
│                                  • ArrayBsearch() Live-Tick RAM Snapping     │
│                                  • Explicit Levels, 0.0 Floor & 3 Native Buf │
└──────────────────────────────────────────────────────────────────────────────┘
```

### Supporting Core Infrastructure

- **`HeikinAshi_Tools.mqh` (`v3.10`):** Computes smoothed Heikin Ashi OHLC candles in a single chronological pass inside `CDMIEngine_HA::PrepareData()` without double-pass overhead.
- **`DataSync_Tools.mqh` (`v1.20`):** Manages asynchronous higher-timeframe history readiness (`EnsureHTFDataReady`) and 1-second timer-driven synchronization (`OnTimerUpdate`).

---

## 2. Mathematical Foundations & DSP Optimizations

```text
           CANDLE SOURCE: Standard OHLC or Single-Pass Heikin Ashi
                                      │
                                      ▼
               +DM[i], -DM[i], True Range TR[i] (from bar i >= 1)
                                      │
                                      ▼
         Fused Wilder Smoothing (Precomputed decay = (P - 1) / P, 1/P)
                                      │
                         ┌────────────┴────────────┐
                         ▼                         ▼
           +DI[i] = 100·(+DM_s / TR_s)    -DI[i] = 100·(-DM_s / TR_s)
                         └────────────┬────────────┘
                                      ▼
               DX[i] = 100 · |+DI[i] - (-DI[i])| / (+DI[i] + (-DI[i]))
                                      │
                                      ▼
         ADX[i] = ADX[i-1] · ((P-1)/P) + DX[i] · (1/P)   (Seeded at i = 2P-1)
```

### 2.1. Raw Directional Movement & True Range (`DMI_Engine.mqh v1.40`)

For each chronological bar $i \ge 1$ using the selected candle source (`Standard` or `Heikin Ashi`):
$$\Delta H_i = H_i - H_{i-1}, \qquad \Delta L_i = L_{i-1} - L_i$$

$$+DM_i = \begin{cases} \Delta H_i, & \text{if } \Delta H_i > \Delta L_i \text{ and } \Delta H_i > 0 \\ 0.0, & \text{otherwise} \end{cases}, \qquad -DM_i = \begin{cases} \Delta L_i, & \text{if } \Delta L_i > \Delta H_i \text{ and } \Delta L_i > 0 \\ 0.0, & \text{otherwise} \end{cases}$$

$$TR_i = \max(H_i,\; C_{i-1}) - \min(L_i,\; C_{i-1})$$

### 2.2. Fused Wilder Smoothing & Directional Indicators (`+DI`, `-DI`)

Inside `Init()`, the engine precomputes $\text{inv\_period} = \frac{1}{P}$ and $\text{decay} = \frac{P - 1}{P}$.

- **Warmup Zone (`0 <= i < P`):** Outputs `EMPTY_VALUE` cleanly into `BufferPDI` and `BufferNDI`.
- **Baseline Seed (`i == P`):** Computes exact $P$-bar baseline sums $S_P = \sum_{j=1}^P X_j$ for $+DM$, $-DM$, and $TR$.
- **Pipelined Recursive Update (`i > P`):**
  $$S_i = S_{i-1} \cdot \text{decay} + X_i$$
- **Normalized `+DI` / `-DI` (with `1.0e-12` Epsilon Guard):**
  $$+DI_i = \begin{cases} \dfrac{100.0 \cdot (+DM_{\text{smooth}, i})}{TR_{\text{smooth}, i}}, & \text{if } TR_{\text{smooth}, i} > 1.0 \times 10^{-12} \\ 0.0, & \text{otherwise} \end{cases}$$
  $$-DI_i = \begin{cases} \dfrac{100.0 \cdot (-DM_{\text{smooth}, i})}{TR_{\text{smooth}, i}}, & \text{if } TR_{\text{smooth}, i} > 1.0 \times 10^{-12} \\ 0.0, & \text{otherwise} \end{cases}$$

### 2.3. Directional Index (`DX`) & Division-Free ADX (`ADX_Calculator.mqh v3.40`)

For each bar $i \ge P$ where `+DI` and `-DI` are valid:
$$DX_i = \begin{cases} \dfrac{100.0 \cdot |+DI_i - (-DI_i)|}{+DI_i + (-DI_i)}, & \text{if } +DI_i + (-DI_i) > 1.0 \times 10^{-12} \\ 0.0, & \text{otherwise} \end{cases}$$

- **ADX Warmup (`0 <= i < 2P - 1`):** Outputs `EMPTY_VALUE` cleanly into `BufferADX`.
- **SMA Seed (`i == 2P - 1`):** $\text{ADX}_{2P-1} = \left(\sum_{j=P}^{2P-1} DX_j\right) \cdot \frac{1}{P}$.
- **Pipelined FMA Update (`i > 2P - 1`):**
  $$\text{ADX}_i = \text{ADX}_{i-1} \cdot \text{decay} + DX_i \cdot \text{inv\_period}$$

### 2.4. State-Safe Allocation Across Live Bar Expansion

Neither `CDMIEngine` nor `CADXCalculator` wipes historical registers on `ArrayResize()` during live bar creation (`prev_calculated > 0`). All internal caches use a `2048`-element capacity reserve and strictly preserve recursive `m_smoothed_*` and `m_dx` state.

---

## 3. Mode Matrices & Trend Strength Classification

### 3.1. Candle Source Modes (`ENUM_CANDLE_SOURCE`)

| Source Enum | Engine Class | OHLC Pipeline | Analytical Profile |
| :--- | :--- | :--- | :--- |
| `CANDLE_STANDARD` (default) | `CADXCalculator` + `CDMIEngine` | Raw chart `Open`, `High`, `Low`, `Close` | Classic Wilder sensitivity to exact bar highs/lows |
| `CANDLE_HEIKIN_ASHI` | `CADXCalculator_HA` + `CDMIEngine_HA` | Single-pass `CHeikinAshi_Calculator` OHLC | Smoother directional crossovers with reduced intrabar noise |

### 3.2. ADX & DI Quantitative Regime Matrix

| ADX / DI Condition | Trend Regime | Interpretation |
| :--- | :--- | :--- |
| `ADX < InpLevelTrend` (`< 25.0`) | **Consolidation / Weak Trend** | Range-bound or directionless market; avoid breakout entries |
| `InpLevelTrend <= ADX < InpLevelExtreme` (`25.0–40.0`) | **Healthy Active Trend** | Optimal directional persistence along `+DI > -DI` (bull) or `-DI > +DI` (bear) |
| `ADX >= InpLevelExtreme` (`>= 40.0`) | **Strong Trend / Potential Exhaustion** | Extended trend momentum; tighten trailing stops if ADX hooks downward |
| `+DI > -DI` with Rising `ADX` | **Bullish Directional Expansion** | Buyers dominate directional range expansion |
| `-DI > +DI` with Rising `ADX` | **Bearish Directional Expansion** | Sellers dominate directional range expansion |

---

## 4. Multi-Timeframe (MTF) Two-Pointer Fast-Path Protocol

When `InpTimeframe > Period()`, `ADX_Pro.mq5 (v4.00)` switches automatically to the synchronized MTF Fast-Path engine (selecting a timeframe lower than the current chart period is rejected in `OnInit()` with `INIT_PARAMETERS_INCORRECT`):

```text
  HTF Domain (e.g. H1)
  [ HTF Bar 0 ]────────────────────────>[ HTF Bar 1 ]────────────────────────>[ HTF Forming ]
        │                                     │                                     │
        ▼ (Chronological 2-Pointer Projection)▼                                     ▼
  LTF Domain (e.g. M5)
  [m5][m5][m5][m5][m5][m5][m5][m5][m5][m5][m5][m5][m5][m5][m5][m5][m5][m5][m5][m5][m5][m5][m5]
  └───────────────────┘ └───────────────────┘ └───────────────────┘ └───────────────────────┘
     Flat Step 0           Flat Step 1           Flat Step 2           Forming Block (Live)
```

1. **Asynchronous Sync Daemon:** `OnTimer()` executes at a 1-second interval and delegates strictly to `CDataSync::OnTimerUpdate()`. During transient history gaps, `OnCalculate()` returns `(prev_calculated > 0) ? prev_calculated : 0` to preserve existing state.
2. **Atomic Bulk HTF Sync (`Mode 2A`):** On startup or HTF bar closure, a single `CopyRates()` query synchronizes up to `MathMin(htf_bars, 3000)` HTF bars into `2048`-reserved chronological arrays. `ADX`, `+DI`, and `-DI` are computed in the HTF domain and mapped onto LTF chart bars in one $O(N)$ **Two-Pointer Chronological Sweep** with zero `iBarShift()` calls. Bars predating `h_time[0]` receive `EMPTY_VALUE`.
3. **Live-Tick RAM Mocking (`Mode 2B`):** On intra-bar ticks, only the forming HTF bar (`CopyRates(..., 0, 1, htf_rate)`) is refreshed at `live_idx = g_htf_count - 1`, and an $O(\log N)$ `ArrayBsearch()` snaps directly to the start of the active LTF block.

---

## 5. Parameters Reference

### === Timeframe Settings ===

- **`InpTimeframe`** (*default: `PERIOD_CURRENT`*): Calculation timeframe (`PERIOD_CURRENT` or any higher timeframe `>= Period()`).

### === ADX Core Settings ===

- **`InpPeriodADX`** (*default: `14`*, *min: `1`*): Lookback smoothing period ($P$) for DMI and ADX.
- **`InpCandleSource`** (*default: `CANDLE_STANDARD`*): Input OHLC source (`CANDLE_STANDARD` or `CANDLE_HEIKIN_ASHI`).

### === Indicator Levels ===

- **`InpLevelTrend`** (*default: `25.0`*, *min: `0.0`*): Trend strength threshold line (must be `< InpLevelExtreme`).
- **`InpLevelExtreme`** (*default: `40.0`*, *must be `> InpLevelTrend`*): Strong trend / exhaustion threshold line.
- **`InpLevelColor`** (*default: `clrSilver`*): Horizontal level lines color.
- **`InpLevelStyle`** (*default: `STYLE_DOT`*): Horizontal level lines style.

### === Visual Settings ===

- **`InpColorADX`** / **`InpStyleADX`** / **`InpWidthADX`** (*defaults: `clrDodgerBlue`, `STYLE_SOLID`, `2`*): Visual styling for the main `ADX` line (Buffer `0`).
- **`InpColorPDI`** / **`InpStylePDI`** / **`InpWidthPDI`** (*defaults: `clrOliveDrab`, `STYLE_SOLID`, `1`*): Visual styling for the `+DI` line (Buffer `1`).
- **`InpColorNDI`** / **`InpStyleNDI`** / **`InpWidthNDI`** (*defaults: `clrTomato`, `STYLE_SOLID`, `1`*): Visual styling for the `-DI` line (Buffer `2`).

---

## 6. Quantitative Trading Playbooks

```text
┌────────────────────────────────────────────────────────────────────────┐
│                         ADX PRO TRADING PLAYBOOKS                      │
├────────────────────────────────────────────────────────────────────────┤
│ 1. DI Cross + ADX > 25 Gate:   Enter +DI/-DI crossovers only when ADX  │
│                                confirms active trend (>= 25.0) & rising│
│ 2. Exhaustion Hook (> 40):     Tighten trailing stops when ADX > 40.0  │
│                                rolls over downward after climax moves. │
│ 3. Consolidation Breakout:     Monitor ADX bottoming below 20–25 before│
│                                curling up with a decisive DI spread.   │
│ 4. MTF Trend Regime Filter:    Gate M5/M15 entries by H1/H4 ADX > 25   │
│                                and aligned +DI/-DI dominance.          │
└────────────────────────────────────────────────────────────────────────┘
```

### 6.1. Playbook 1: DI Crossover Confirmed by Rising ADX (`>= 25.0`)

- **Setup:** Standard or Heikin Ashi mode (`InpPeriodADX = 14`).
- **Execution:** Trigger a long setup only when `+DI` crosses above `-DI` on a closed bar while `ADX >= InpLevelTrend` (`25.0`) and `ADX[1] > ADX[2]` (mirrored for shorts when `-DI > +DI`). Filtering out crosses below `25.0` prevents false signals inside range-bound chop.

### 6.2. Playbook 2: Trend Exhaustion & Profit Protection (`>= 40.0`)

- **Logic:** When an extended impulse drives `ADX` above `InpLevelExtreme` (`40.0`) and `ADX` begins hooking downward (`ADX[1] < ADX[2]`), directional momentum is peaking. Tighten trailing stops or scale out partial profits before mean reversion sets in.

### 6.3. Playbook 3: Heikin Ashi Noise Reduction on Lower Timeframes

- Set `InpCandleSource = CANDLE_HEIKIN_ASHI` on `M5`/`M15` charts to smooth transient wick spikes in `+DM`/`-DM`/`TR`, reducing whipsaw `+DI`/`-DI` crossovers while retaining full sensitivity to sustained directional thrusts.

### 6.4. Playbook 4: Multi-Timeframe Directional Regime Gate

- Attach an **H1** or **H4 `ADX_Pro`** (`InpTimeframe = PERIOD_H1`) onto an **M15** execution chart.
- Permit intraday long breakouts only while $\text{ADX}_{\text{H1}} \ge 25.0$ and $+\text{DI}_{\text{H1}} > -\text{DI}_{\text{H1}}$.

### Risk & Validation Disclaimer

This indicator and its playbooks implement deterministic technical-analysis calculations only. They do **not** guarantee profitability or risk-free trading. Any strategy built around `ADX_Pro` requires thorough historical backtesting, walk-forward / out-of-sample validation across target symbols and sessions, and strict stop-loss and position-sizing risk management prior to live deployment. Backtest results do not guarantee future performance.

---

## 7. Indicator Buffer Map & Developer API

### Output Buffer Indexing

All 3 buffers are bound as `INDICATOR_DATA` in strict chronological ordering (`ArraySetAsSeries = false`), where `rates_total - 1` is the currently forming live bar and `rates_total - 2` is the latest finalized closed bar. The subwindow baseline is locked to `0.0` (`INDICATOR_MINIMUM = 0.0`) with `2`-digit precision.

| Buffer Index | Identifier | Buffer Type | Warmup Cutoff (Native) | Description |
| :---: | :--- | :--- | :---: | :--- |
| **0** | `BufferADX` | `INDICATOR_DATA` | `0 .. 2*P - 2` = `EMPTY_VALUE` | Average Directional Index (`>= 0.0`) |
| **1** | `BufferPDI` | `INDICATOR_DATA` | `0 .. P - 1` = `EMPTY_VALUE` | Positive Directional Indicator (`+DI`, `0.0` to `100.0`) |
| **2** | `BufferNDI` | `INDICATOR_DATA` | `0 .. P - 1` = `EMPTY_VALUE` | Negative Directional Indicator (`-DI`, `0.0` to `100.0`) |

### Expert Advisor / Scanner Integration (`iCustom`)

```mql5
//--- Create handle for Native or MTF ADX_Pro (v4.00)
int handle = iCustom(_Symbol, _Period, "ADX_Pro",
                     PERIOD_CURRENT,   // 1. InpTimeframe
                     14,               // 2. InpPeriodADX
                     CANDLE_STANDARD   // 3. InpCandleSource (CANDLE_STANDARD / CANDLE_HEIKIN_ASHI)
                     // Level & visual inputs use defaults
                    );

if(handle == INVALID_HANDLE)
  {
   Print("Critical Error: Failed to create ADX_Pro handle.");
   return;
  }

//--- Verify sufficient calculated bars before reading buffers
if(BarsCalculated(handle) < 40)
   return;

double adx_val[], pdi_val[], ndi_val[];
ArraySetAsSeries(adx_val, true);
ArraySetAsSeries(pdi_val, true);
ArraySetAsSeries(ndi_val, true);

//--- Read latest two finalized closed bars (shift 1 and 2)
if(CopyBuffer(handle, 0, 1, 2, adx_val) == 2 &&
   CopyBuffer(handle, 1, 1, 2, pdi_val) == 2 &&
   CopyBuffer(handle, 2, 1, 2, ndi_val) == 2)
  {
   double adx_curr = adx_val[0], adx_prev = adx_val[1];
   double pdi_curr = pdi_val[0], ndi_curr = ndi_val[0];

   if(adx_curr != EMPTY_VALUE && adx_prev != EMPTY_VALUE &&
      pdi_curr != EMPTY_VALUE && ndi_curr != EMPTY_VALUE)
     {
      // Example Trend Gate: Active rising trend (ADX >= 25.0) with bullish DI dominance
      if(adx_curr >= 25.0 && adx_curr > adx_prev && pdi_curr > ndi_curr)
        {
         // Forward validated trend signal to EA execution layer (with Stop Loss & risk checks)
        }
     }
  }
```
