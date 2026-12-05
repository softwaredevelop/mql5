# Gann HiLo Pro (v5.00)

## Institutional Non-Repainting Gann HiLo Activator with Modular Moving Average & Heikin Ashi Engine

**Enterprise Ultra Edition — Zero-Repainting Closed-Bar Integrity & Two-Pointer MTF Fast-Path for MetaTrader 5*

---

## 1. Executive Summary & Clean-Slate Architecture

**Gann HiLo Pro (v5.00)** is a modern, high-concurrency MetaTrader 5 implementation of Robert Krausz’s classic **Gann HiLo Activator**—a dynamic trailing trend-stop and regime-switching overlay built from dual Moving Averages of bar Highs and Lows.

Refactored around **`GannHiLo_Calculator.mqh` (v4.00)**, the indicator eliminates legacy closed-bar backfill repainting, guards against `EMPTY_VALUE` propagation from multi-stage filters (`TEMA`, `HMA`), integrates the modular `MovingAverage_Engine` (`SMA`, `EMA`, `SMMA`, `LWMA`, `TMA`, `DEMA`, `TEMA`, `VWMA`, `HMA`), supports single-pass **Synthetic Heikin Ashi** candles, and preserves **100% backward compatibility** for existing scripts and `_HA` subclasses:

```text
┌────────────────────────────────────────────────────────────────────────┐
│                  GANN HILO PRO ARCHITECTURAL OVERVIEW                  │
├────────────────────────────────────────────────────────────────────────┤
│ 1. Strictly Non-Repainting    • Eliminates legacy hilo_buffer[i-1]     │
│    (Closed-Bar Immutable)       backfill overwriting on live ticks     │
├────────────────────────────────────────────────────────────────────────┤
│ 2. Modular MA Engine          • Dual CMovingAverageCalculator engines  │
│    (9 Selectable MA Types)      (SMA, EMA, SMMA, LWMA, TMA, DEMA, HMA) │
├────────────────────────────────────────────────────────────────────────┤
│ 3. Single-Pass HA Pipeline    • Supports CANDLE_STANDARD and Synthetic │
│    (100% Backward Compatible)   CANDLE_HEIKIN_ASHI + legacy _HA wrapper│
├────────────────────────────────────────────────────────────────────────┤
│ 4. Zero-Pointer Stack Design  • Static global engine instance in Pro   │
│                               • 2048-element buffer capacity reserves  │
├────────────────────────────────────────────────────────────────────────┤
│ 5. 2026 MTF Fast-Path Protocol• Atomic CopyRates() + Two-Pointer Sweep │
│                               • Binary search snapping (ArrayBsearch)  │
└────────────────────────────────────────────────────────────────────────┘
```

---

## 2. Mathematical Foundations: Dual MA Envelope & Trend Hysteresis

```text
                  RAW MARKET OHLC INPUT (Standard or Heikin Ashi)
                                           │
                                           ▼
                   PrepareSourceData / PrepareSourceDataHA
                   ──> m_src_high[], m_src_low[], m_src_close[]
                                           │
                     ┌─────────────────────┴─────────────────────┐
                     ▼                                           ▼
        m_ma_high_engine (Period P)                 m_ma_low_engine (Period P)
        ──> m_hi_avg[t]                             ──> m_lo_avg[t]
                     │                                           │
                     └─────────────────────┬─────────────────────┘
                                           ▼
       Close[t] > hi_avg[t-1] ──> Trend = +1 (Bullish) ──> Output = lo_avg[t]
       Close[t] < lo_avg[t-1] ──> Trend = -1 (Bearish) ──> Output = hi_avg[t]
       Otherwise              ──> Hold Trend[t-1]
```

### 2.1. Dual Moving Average Envelope & Trend State Machine

For lookback period $P = \text{InpPeriod}$ ($P \ge 1$) and selected moving average operator $\text{MA}_P(\cdot)$:

$$\text{HiAvg}_t = \text{MA}_P(H)_t, \qquad \text{LoAvg}_t = \text{MA}_P(L)_t$$

At every valid bar $t \ge P$, the Gann HiLo state machine compares the current closing price $C_t$ against the **previous bar's** High/Low averages ($\text{HiAvg}_{t-1}, \text{LoAvg}_{t-1}$):

$$\text{Trend}_t = \begin{cases} +1, & \text{if } C_t > \text{HiAvg}_{t-1} \\ -1, & \text{if } C_t < \text{LoAvg}_{t-1} \\ \text{Trend}_{t-1}, & \text{if } \text{LoAvg}_{t-1} \le C_t \le \text{HiAvg}_{t-1} \end{cases}$$

### 2.2. Output Mapping & Non-Repainting Guarantee

$$\text{GannHiLo}_t = \begin{cases} \text{LoAvg}_t \;\;(\text{Color} = 0.0\text{ Bullish}), & \text{if } \text{Trend}_t = +1 \\ \text{HiAvg}_t \;\;(\text{Color} = 1.0\text{ Bearish}), & \text{if } \text{Trend}_t = -1 \end{cases}$$

*Elimination of Legacy Backfill Repainting:* Earlier versions overwrote `hilo_buffer[t-1] = lo_avg[t]` when a trend flip occurred. Because live ticks can cross $\text{HiAvg}_{t-1}$ and reverse before candle close, modifying `t - 1` permanently corrupted finalized history. **Gann HiLo Pro (v5.00)** writes strictly to index $t$, guaranteeing 100% immutable closed-bar values.

### 2.3. Warmup Seeding & `EMPTY_VALUE` Protection

On cold start (`prev_calculated == 0`), pre-warmup bars $0 \dots P-1$ emit `EMPTY_VALUE`, and `m_trend[i]` seeds deterministically from candle polarity (`+1.0` if $C_i \ge O_i$, else `-1.0`). Whenever an MA engine emits `EMPTY_VALUE` or `0.0` (e.g., extended warmup of `HMA` or `TEMA`), the calculation skips comparison and preserves `m_trend[i-1]` with `EMPTY_VALUE` output.

---

## 3. Regime, Candle Source & MA Comparison Matrices

### 3.1. Trend State & Color Matrix

| Color Index | Condition | Default Color | Quantitative Meaning |
| :---: | :--- | :---: | :--- |
| **0** | `m_trend[t] == +1.0` | `clrMediumSeaGreen` | **Bullish Regime:** Line plots `LoAvg[t]` beneath price as dynamic trailing support. |
| **1** | `m_trend[t] == -1.0` | `clrCrimson` | **Bearish Regime:** Line plots `HiAvg[t]` above price as dynamic trailing resistance. |

### 3.2. Candle Source & Moving Average Selection

| Setting | Option | Analytical Behavior & Use Case |
| :--- | :--- | :--- |
| `InpCandleSource` | `CANDLE_STANDARD` | Raw OHLC High, Low, and Close; fastest reaction to immediate bar breakouts. |
| `InpCandleSource` | `CANDLE_HEIKIN_ASHI` | Synthetic Heikin Ashi OHLC; filters intra-swing wick noise and reduces whipsaw flips. |
| `InpMAMethod` | `SMA` (Default) | Classic Robert Krausz Gann HiLo specification (`SMA(10)` of High/Low). |
| `InpMAMethod` | `EMA` / `LWMA` | Front-weighted responsiveness for tighter trailing stops in fast trends. |
| `InpMAMethod` | `DEMA` / `TEMA` / `HMA` | Zero-lag / low-lag envelopes for early trend reversal detection. |

---

## 4. Enterprise MTF Fast-Path Protocol

When projecting higher-timeframe Gann HiLo onto a lower-timeframe execution chart (`InpTimeframe > Period()`):

```text
  HTF Domain (e.g. H1)
  [ HTF Bar 0 ]────────────────────────>[ HTF Bar 1 ]────────────────────────>[ HTF Forming ]
        │                                     │                                     │
        ▼ (Chronological 2-Pointer Projection)▼                                     ▼
  LTF Domain (e.g. M15)
  [m15][m15][m15][m15][m15][m15][m15][m15][m15][m15][m15][m15][m15][m15][m15][m15][m15][m15]
  └───────────────────┘ └───────────────────┘ └───────────────────┘ └───────────────────────┘
     Flat Step 0           Flat Step 1           Flat Step 2           Forming Block (Live)
```

1. **Asynchronous Readiness Daemon:** `OnTimer()` delegates once per second to `CDataSync::OnTimerUpdate(...)`; `OnCalculate()` verifies HTF readiness via `CDataSync::EnsureHTFDataReady(...)` and returns `prev_calculated` on transient live gaps.
2. **Atomic Bulk Copy & Two-Pointer Sweep:** On startup or HTF bar closure, a single `CopyRates()` pulls up to 3,000 HTF bars, executes `CGannHiLoCalculator` on the HTF domain, and maps results onto LTF candles via an $O(N)$ linear sweep.
3. **Live-Tick RAM Snapping:** Intra-bar ticks fetch only the single forming HTF candle (`CopyRates(..., 0, 1, htf_rate)`), recalculate `live_idx = g_htf_count - 1` in $O(1)$ time, and vector-assign only the active forming LTF block located via $O(\log N)$ `ArrayBsearch()`.

---

## 5. Parameters Reference

### === Timeframe Settings ===

- **`InpTimeframe`** (*default: `PERIOD_CURRENT`*): Calculation timeframe (`PERIOD_CURRENT` or higher HTF `PERIOD_M15` to `PERIOD_MN1`).

### === Gann HiLo Core Settings ===

- **`InpPeriod`** (*default: `10`*): Lookback period for both High and Low moving averages (minimum enforced: `1`).
- **`InpMAMethod`** (*default: `SMA`*): Moving average algorithm from `ENUM_MA_TYPE` (`SMA`, `EMA`, `SMMA`, `LWMA`, `TMA`, `DEMA`, `TEMA`, `VWMA`, `HMA`).
- **`InpCandleSource`** (*default: `CANDLE_STANDARD`*): Selects `CANDLE_STANDARD` or `CANDLE_HEIKIN_ASHI`.

### === Visual Settings ===

- **`InpColorBull`** (*default: `clrMediumSeaGreen`*): Bullish trailing support line color (`Color Index 0`).
- **`InpColorBear`** (*default: `clrCrimson`*): Bearish trailing resistance line color (`Color Index 1`).
- **`InpLineStyle`** (*default: `STYLE_SOLID`*): Line stroke style.
- **`InpLineWidth`** (*default: `2`*): Line thickness.

---

## 6. Quantitative Trading Playbooks

```text
┌────────────────────────────────────────────────────────────────────────┐
│                       GANN HILO PRO PLAYBOOKS                          │
├────────────────────────────────────────────────────────────────────────┤
│ 1. Classic Flip Entry:       Enter Long on closed-bar transition from  │
│                              Bear (1.0) -> Bull (0.0); Short on flip.  │
│ 2. Dynamic Trailing Stop:    Trail active Long Stop Loss cleanly along │
│                              LoAvg (Green); Short Stop along HiAvg.    │
│ 3. HA Noise-Free Swing:      Combine CANDLE_HEIKIN_ASHI + EMA(10) to   │
│                              hold multi-day trends through wick noise. │
│ 4. MTF Staircase Trailing:   Project H1/H4 Gann HiLo onto M15 chart    │
│                              for macro trend direction & stop levels.  │
└────────────────────────────────────────────────────────────────────────┘
```

### 6.1. Playbook 1: Closed-Bar Trend Flip & Trailing Stop

- **Setup:** Classic `InpPeriod = 10`, `InpMAMethod = SMA`, `InpCandleSource = CANDLE_STANDARD`.
- **Execution:** Enter Long when `BufferColor` flips from `1.0` (Red) to `0.0` (Green) on a finalized closed bar. Trail your protective stop loss just beneath `BufferGannHiLo` (`LoAvg`)—exiting when a bar closes back below the line and flips `BufferColor` to `1.0`.

### 6.2. Playbook 2: Smoothed Swing Retention (`CANDLE_HEIKIN_ASHI`)

- **Setup:** `InpCandleSource = CANDLE_HEIKIN_ASHI`, `InpPeriod = 10` or `14`, `InpMAMethod = EMA`.
- **Logic:** Because Synthetic Heikin Ashi highs/lows and closes dampen isolated spike wicks, the activator stays on the right side of sustained directional swings without premature stop-outs.

### 6.3. Playbook 3: Zero-Lag Early Reversal (`HMA` / `TEMA`)

- **Setup:** `InpMAMethod = HMA` or `TEMA`, `InpPeriod = 14`.
- **Logic:** Cuts phase lag compared to `SMA`, tightening the trailing stop quickly once momentum exhausts.

### 6.4. Playbook 4: Multi-Timeframe Regime Gating

- **Setup:** Attach an H4-configured `Gann_HiLo_Pro` (`InpTimeframe = PERIOD_H4`) onto an M15 chart.
- **Rule:** Only take M15 long setups while `Bid > BufferGannHiLo_H4` (`BufferColor_H4 == 0.0`), and short setups while `Bid < BufferGannHiLo_H4` (`BufferColor_H4 == 1.0`).

> **Risk & Testing Disclaimer:** This indicator implements mathematical moving-average trend-following logic strictly for analytical and research purposes. It does not guarantee profitability or risk-free trading. All strategies, trailing-stop rules, and automated systems built upon this indicator require thorough out-of-sample validation and forward testing; historical backtest results do not guarantee future performance.

---

## 7. Indicator Buffer Map & Developer API

**Gann HiLo Pro** outputs 2 native buffers bound to 1 plot, formatted to symbol `_Digits`.

### Output Buffer Indexing

| Buffer Index | Identifier | Buffer Type | Values & Meaning |
| :---: | :--- | :---: | :--- |
| **0** | `BufferGannHiLo` | `INDICATOR_DATA` | Active Gann HiLo level (`LoAvg` in Bullish state, `HiAvg` in Bearish state; `EMPTY_VALUE` during warmup) |
| **1** | `BufferColor` | `INDICATOR_COLOR_INDEX` | `0.0` = Bullish Support (Green), `1.0` = Bearish Resistance (Red) |

### Backward-Compatible Engine API (`GannHiLo_Calculator.mqh` v4.00)

All legacy interfaces remain 100% intact for downstream scripts and subclasses:

- `CGannHiLoCalculator::Init(int period, ENUM_MA_TYPE ma_type)` $\rightarrow$ preserved.
- `CGannHiLoCalculator_HA` subclass $\rightarrow$ preserved (`m_candle_source = CANDLE_HEIKIN_ASHI`).
- `CGannHiLoCalculator::Calculate(rates_total, prev_calculated, open, high, low, close, hilo_buffer, color_buffer)` $\rightarrow$ preserved.
- `virtual bool PrepareSourceData(int, int, const double&, ...)` $\rightarrow$ preserved for subclass overrides.

### Expert Advisor / Quantitative Integration (`iCustom`)

```mql5
//--- Create handle for Native or MTF Gann HiLo Pro
int handle = iCustom(_Symbol, _Period, "Gann_HiLo_Pro",
                     PERIOD_CURRENT,             // InpTimeframe
                     10,                         // InpPeriod
                     SMA,                        // InpMAMethod
                     CANDLE_STANDARD             // InpCandleSource
                     // ... visual parameters fall back to defaults
                    );

if(handle == INVALID_HANDLE)
  {
   Print("Critical Error: Failed to create Gann_HiLo_Pro handle.");
   return;
  }

//--- Read latest finalized (closed bar) Gann HiLo level & Trend Color Index
double hilo_val[], hilo_col[];
ArraySetAsSeries(hilo_val, true);
ArraySetAsSeries(hilo_col, true);

if(CopyBuffer(handle, 0, 1, 2, hilo_val) == 2 &&
   CopyBuffer(handle, 1, 1, 2, hilo_col) == 2)
  {
   double level_curr = hilo_val[0]; // Closed bar (Bar 1)
   double trend_curr = hilo_col[0]; // 0.0 = Bullish, 1.0 = Bearish
   double trend_prev = hilo_col[1]; // Previous closed bar (Bar 2)

   if(level_curr != EMPTY_VALUE)
     {
      // Example Strategy: Closed-bar Bullish Flip (Bearish 1.0 -> Bullish 0.0)
      if(trend_prev == 1.0 && trend_curr == 0.0)
        {
         // Execute Long Entry with Stop Loss reference at level_curr
        }
     }
  }
```
