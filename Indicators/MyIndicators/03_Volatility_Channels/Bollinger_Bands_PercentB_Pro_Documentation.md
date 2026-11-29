# Bollinger Bands %B Pro (v3.00)

## Institutional Multi-Timeframe Normalized Volatility Oscillator Suite with 14 Smoothing Models & Volume Routing

**Enterprise Ultra Edition — High-Concurrency DSP Engine for MetaTrader 5*

---

## 1. Executive Summary & System Overview

**Bollinger Bands %B Pro (v3.00)** is the institutional volatility oscillator of the Professional MQL5 Suite. Built upon the decoupled **Engine-Wrapper Component Architecture**, it synthesizes John Bollinger’s classical %B formulation with modern digital signal processing (DSP), multi-timeframe synchronization, and volume-weighted liquidity routing.

While standard Bollinger Bands plot directly on price bars, **%B normalizes price location within dynamic standard deviation bands into a unified relative scale**. This enables algorithmic quantitative systems to detect overbought/oversold extremes, volatility breakouts ("walking the bands"), and structural divergence setups without absolute price scale bias:

```text
┌────────────────────────────────────────────────────────────────────────┐
│                   %B PRO ARCHITECTURAL OVERVIEW                        │
├────────────────────────────────────────────────────────────────────────┤
│ 1. Modular Centerline Filters • Baseline moving average powered by     │
│                                 MovingAverage_Engine.mqh               │
│                               • 14 Models (SMA, EMA, HMA, VWMA...)     │
├────────────────────────────────────────────────────────────────────────┤
│ 2. Volume Routing Pipeline    • Broker capability arbitration via      │
│                                 SYMBOL_VOLUME_LIMIT                    │
│                               • Real Volume (Equities/Futures) and     │
│                                 Tick Volume (Forex CFDs) support       │
├────────────────────────────────────────────────────────────────────────┤
│ 3. 2026 MTF Fast-Path Engine  • Atomic single-query CopyRates() sync   │
│                               • Two-Pointer Chronological Sweep (O(N)) │
│                               • Binary search snapping (ArrayBsearch)  │
├────────────────────────────────────────────────────────────────────────┤
│ 4. Decoupled Memory Engine    • CBollingerBandsCalculator headless core│
│                               • 2048-element capacity reservations     │
│                               • Precision normalized scaling (3 Digits)│
└────────────────────────────────────────────────────────────────────────┘
```

---

## 2. Mathematical Foundations & DSP Pipeline

```text
                  RAW PRICE INPUT: Standard / Synthetic Heikin Ashi
                                           │
                                           ▼
                                Centerline Smoothing Engine
                                 (14 Selectable MA Models)
                                           │
                                           ▼
                             Rolling Standard Deviation (σ)
                              Transcendental-Free Reciprocals
                                           │
               ┌───────────────────────────┴───────────────────────────┐
               ▼                                                       ▼
      Upper Volatility Band                                   Lower Volatility Band
     Centerline + Dev · σ                                    Centerline - Dev · σ
               │                                                       │
               └───────────────────────────┬───────────────────────────┘
                                           │
                                           ▼
                                Dynamic BandWidth (BW)
                                Upper Band - Lower Band
                                           │
                                           ▼
                             Normalized %B Value Line
                            (Price - LowerBand) / BW
```

### 2.1. Price Input Series Preparation

The calculation begins by preparing the input price series $P_t$. If a synthetic Heikin Ashi price is selected (`InpSourcePrice <= PRICE_HA_CLOSE`), prices are synthesized in-place via `CHeikinAshi_Calculator`:
$$P_t = \text{PreparePriceSeries}(\text{Open}, \text{High}, \text{Low}, \text{Close}, \text{InpSourcePrice})$$

*Mathematical Price Mapping:* Corrects the off-by-one enum offset to ensure exact alignment:
$$\text{price\_type} = (\text{InpSourcePrice} \le \text{PRICE\_HA\_CLOSE}) \;?\; (\text{ENUM\_APPLIED\_PRICE})(-(\text{int})\text{InpSourcePrice} - 1) : (\text{ENUM\_APPLIED\_PRICE})\text{InpSourcePrice}$$

*ALU Optimization:* Standard price calculations use pipelined multiplications rather than divisions:
$$\text{PRICE\_MEDIAN} = (\text{High} + \text{Low}) \times 0.5$$
$$\text{PRICE\_TYPICAL} = (\text{High} + \text{Low} + \text{Close}) \times 0.3333333333333333$$
$$\text{PRICE\_WEIGHTED} = (\text{High} + \text{Low} + 2.0 \times \text{Close}) \times 0.25$$

### 2.2. Centerline Moving Average

The centerline represents the central tendency baseline of the asset:
$$\text{Centerline}_t = \mathcal{M}_{\text{type}}(P, \text{Period})_t$$
Where $\mathcal{M}_{\text{type}}$ represents any of the 14 supported algorithms (`InpMAType`).

### 2.3. Rolling Standard Deviation ($\sigma$)

Standard deviation measures market dispersion around the moving average:
$$\sigma_t = \sqrt{\frac{1}{P} \sum_{j=0}^{P-1} (P_{t-j} - \text{Centerline}_t)^2}$$
*ALU Optimization:* Divisions inside the loop are replaced with a hoisted reciprocal multiplier:
$$\sigma_t = \sqrt{\left(\sum_{j=0}^{P-1} \text{diff}^2\right) \times \text{inv\_period}}, \quad\quad \text{where } \text{inv\_period} = \frac{1.0}{P}$$

### 2.4. Dynamic Volatility Envelopes & BandWidth

The upper and lower bands expand and contract dynamically based on market volatility:
$$\text{UpperBand}_t = \text{Centerline}_t + D \cdot \sigma_t$$
$$\text{LowerBand}_t = \text{Centerline}_t - D \cdot \sigma_t$$
$$\text{BandWidth}_t = \text{UpperBand}_t - \text{LowerBand}_t = 2 \cdot D \cdot \sigma_t$$
Where $D$ represents the standard deviation multiplier (`InpDeviation`).

### 2.5. Normalized %B Derivation

%B quantifies exactly where the current price trades relative to the dynamic band boundaries:
$$\%B_t = \begin{cases}
\frac{P_t - \text{LowerBand}_t}{\text{BandWidth}_t} & \text{if } \text{BandWidth}_t > 0 \\
0.5 & \text{if } \text{BandWidth}_t = 0
\end{cases}$$

### 2.6. Structural Reference Levels

```text
  %B Level   Market Interpretation
  ────────   ───────────────────────────────────────────────────────────────
  > 1.0      Price trading ABOVE the Upper Band (Bullish Volatility Breakout)
  = 1.0      Price EXACTLY AT the Upper Band
  = 0.5      Price EXACTLY AT the Centerline (Equilibrium Fair Value)
  = 0.0      Price EXACTLY AT the Lower Band
  < 0.0      Price trading BELOW the Lower Band (Bearish Volatility Breakdown)
```

---

## 3. The 14 Centerline Smoothing Models Matrix

The centerline moving average can be configured using any of the 14 modular algorithms:

| Identifier | Algorithm Name | Smoothing Kernel Type | Phase Lag | Optimal Market Role in %B |
| :--- | :--- | :---: | :---: | :--- |
| **`SMA`** | Simple Moving Average | Arithmetic Mean | High | John Bollinger's classical default standard. |
| **`EMA`** | Exponential Moving Average | First-Order IIR Filter | Medium | Responsive trend baseline; quicker reaction. |
| **`SMMA`** | Smoothed MA (Wilder's RMA) | Infinite Recursive Smoothing | Very High | Ultra-stable long-term volatility baseline. |
| **`LWMA`** | Linear Weighted Moving Average | Linear Arithmetic Weights | Low | Front-loaded reaction to price turns. |
| **`TMA`** | Triangular Moving Average | Cascaded SMA Convolution | Ultra-High | Eliminates high-frequency market ripples. |
| **`DEMA`** | Double Exponential MA | Second-Order Zero-Lag | Very Low | Reduces 50% of classical EMA phase lag. |
| **`TEMA`** | Triple Exponential MA | Third-Order Zero-Lag | Near-Zero | High-frequency microstructure reaction. |
| **`VWMA`** | Volume-Weighted MA | Volume-Proportional Weights | Dynamic | Institutional liquidity confirmation. |
| **`HMA`** | Hull Moving Average | Square-Root WMA Composite | Near-Zero | Crisp trend turns without whipsaw noise. |
| **`ZLEMA`** | Zero-Lag Exponential MA | De-Lagged Momentum Injection | Low | Ehlers zero-lag tracking; early crossings. |
| **`MCGINLEY`** | McGinley Dynamic | 4th-Power Self-Adjusting | Adaptive | Hugs market selloffs; damps false spikes. |
| **`EHMA`** | Exponential Hull MA | Recursive IIR Hull Composite | Low | Smoother, recursive alternative to HMA. |
| **`MEDIAN_MA`**| Median Moving Average | Order-Statistic Median | Medium | 100% immune to bad prints and price spikes. |
| **`SWMA`** | Sine-Weighted MA | Half-Cycle Sine Kernel | Medium | Symmetric, bias-free center smoothing. |

---

## 4. Enterprise MTF Fast-Path Protocol

When configuring higher-timeframe %B overlays on lower-timeframe execution charts (`InpTimeframe > Period()`), the engine eliminates legacy MTF architectural bottlenecks:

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

### 4.1. Atomic Single-Query Rates Synchronization
Legacy indicators call multiple `Copy*` functions in chained sequences. This causes non-atomic race conditions during volatile live ticks.

`Bollinger_Bands_PercentB` executes a single atomic `CopyRates()` query:
```mql5
MqlRates htf_bulk_rates[];
if(CopyRates(_Symbol, g_calc_timeframe, 0, g_htf_count, htf_bulk_rates) != g_htf_count)
   return 0;
```
All OHLCV arrays are updated in cache simultaneously in nanoseconds.

### 4.2. Two-Pointer Chronological Sweep ($O(N)$ Projection)
Instead of executing an $O(N \cdot M)$ loop calling `iBarShift()` on every chart candle, the engine sweeps chronologically forward using two moving pointers:
```mql5
int htf_ptr = 0;
datetime oldest_htf = h_time[0];

for(int i = 0; i < rates_total; i++)
  {
   datetime t = time[i];
   if(t < oldest_htf)
     {
      BufferPercentB[i] = EMPTY_VALUE;
      continue;
     }

   while(htf_ptr + 1 < g_htf_count && h_time[htf_ptr + 1] <= t)
      htf_ptr++;

   BufferPercentB[i] = h_res_pb[htf_ptr];
  }
```

### 4.3. Live-Tick RAM Mocking & Binary Snapping
During live market ticks where the HTF bar has not closed:
1. Only the active forming candle in RAM (`live_idx = g_htf_count - 1`) is updated.
2. The engine recalculates bar `live_idx` locally.
3. An $O(\log N)$ binary search (`ArrayBsearch`) locates the first LTF bar of the forming HTF block:
   ```mql5
   int first_bar = ArrayBsearch(time, htf_time_current);
   ```
4. Values are direct-vector assigned across the forming block. **Zero `iBarShift()` API calls occur on live ticks.**

---

## 5. Parameters Reference

### === Timeframe Settings ===
* **`InpTimeframe`** (*default: `PERIOD_CURRENT`*): Timeframe of calculation. Set to `PERIOD_CURRENT` for standard zero-lag execution, or choose any higher timeframe (`PERIOD_M15` through `PERIOD_MN1`) to project a synchronized staircase MTF baseline.

### === Bollinger Bands Core Settings ===
* **`InpPeriod`** (*default: `20`*): Lookback smoothing period for the Centerline Moving Average and Standard Deviation calculation.
* **`InpDeviation`** (*default: `2.0`*): Standard deviation multiplier ($D$) for the volatility envelope boundaries.
* **`InpMAType`** (*default: `SMA`*): Moving average algorithm used for the Centerline baseline (Selectable across all 14 models, including VWMA and HMA).
* **`InpSourcePrice`** (*default: `PRICE_CLOSE_STD`*): Input price source. Supports all 7 Standard applied prices and all 7 filtered Heikin Ashi prices (`PRICE_HA_CLOSE` through `PRICE_HA_WEIGHTED`).

### === Visual Settings ===
* **`InpColorPercentB`** (*default: `clrTeal`*): Line color for the %B value line.
* **`InpStylePercentB`** (*default: `STYLE_SOLID`*): Line style for the %B value line.
* **`InpWidthPercentB`** (*default: `1`*): Line thickness for the %B value line.

---

## 6. Quantitative Trading Playbooks

```text
┌────────────────────────────────────────────────────────────────────────┐
│                        %B TRADING PLAYBOOKS                            │
├────────────────────────────────────────────────────────────────────────┤
│ 1. Walking the Bands:          %B holding sustained values > 1.0       │
│                                confirms aggressive momentum expansion. │
│ 2. W-Bottom Reversal:          Price makes Lower Low while %B makes    │
│                                Higher Low above 0.0 -> Long Trigger.   │
│ 3. M-Top Reversal:             Price makes Higher High while %B makes  │
│                                Lower High below 1.0 -> Short Trigger.  │
│ 4. MTF Volatility Regime:      Only take M5 long continuation setups   │
│                                when H1 %B is holding above 0.5.        │
└────────────────────────────────────────────────────────────────────────┘
```

### 6.1. Playbook 1: Walking the Bands (Momentum Breakout)
* **Market Context:** Explosive volatility expansion following a period of consolidation.
* **Bullish Mechanism:** In strong uptrends, price does not reverse at the Upper Band; instead, it "walks the bands". %B surges above $1.0$ and sustains readings between $0.8$ and $1.2$.
* **Quantitative Rule:** Do not short a market simply because $\%B > 1.0$. Use sustained readings above $1.0$ as momentum continuation confirmation.

### 6.2. Playbook 2: W-Bottom (Double Bottom Reversal Divergence)
* **Mechanism:** John Bollinger's signature reversal pattern:
  1. **First Low:** Price plunges outside the Lower Band ($\%B < 0.0$).
  2. **Reaction Rally:** Price bounces toward the Centerline ($\%B \approx 0.5$).
  3. **Second Low:** Price tests or breaks the absolute price low, but **holds inside the Lower Band** ($\%B > 0.0$).
* **Execution:** A bullish divergence between Price and %B at the second low triggers a high-probability long entry upon %B crossing back above $0.5$.

### 6.3. Playbook 3: M-Top (Double Top Reversal Divergence)
* **Mechanism:** The bearish counterpart to the W-Bottom:
  1. **First High:** Price spikes outside the Upper Band ($\%B > 1.0$).
  2. **Reaction Pullback:** Price drops toward the Centerline ($\%B \approx 0.5$).
  3. **Second High:** Price tests or makes a new price peak, but **fails to reach the Upper Band** ($\%B < 1.0$).
* **Execution:** Bearish divergence triggers a short entry upon %B breaking back below $0.5$.

### 6.4. Playbook 4: Multi-Timeframe Volatility Step Alignment
* Attach an **H1-calculated Bollinger Bands %B Pro** onto an **M5 execution chart**.
* **Quantitative Execution Rule:**
  $$\text{If } \text{BufferPercentB}_{\text{H1 Step}} > 0.5 \implies \text{Long Orders Allowed Only}$$
  $$\text{If } \text{BufferPercentB}_{\text{H1 Step}} < 0.5 \implies \text{Short Orders Allowed Only}$$
* Prevents intraday traders from fighting higher-timeframe mean-reversion drift and institutional momentum.

---

## 7. Indicator Buffer Map & Developer API

The indicator outputs its values through a single native `INDICATOR_DATA` buffer, maintaining sub-millisecond data query performance for Expert Advisors and multi-asset scanners.

### Output Buffer Indexing

| Buffer Index | Identifier | Plot Type | Default Color | Value Range | Description |
| :---: | :---: | :---: | :---: | :---: | :--- |
| **0** | `BufferPercentB` | `DRAW_LINE` | `clrTeal` | Unbounded (Typically $-0.5 \dots 1.5$) | Relative position of price to volatility bands |

*Buffers strictly maintain non-series chronological ordering (`ArraySetAsSeries = false`), where the latest live bar resides at index `rates_total - 1`.*

### Expert Advisor / Scanner Integration (`iCustom`)

Example MQL5 snippet demonstrating how to read %B values from an automated trading robot:

```mql5
//--- Create handle for Native or MTF Bollinger Bands %B Pro
int handle = iCustom(_Symbol, _Period, "Bollinger_Bands_PercentB",
                     PERIOD_CURRENT,         // InpTimeframe
                     20,                     // InpPeriod
                     2.0,                    // InpDeviation
                     SMA,                    // InpMAType (ENUM_MA_TYPE)
                     PRICE_CLOSE_STD         // InpSourcePrice (ENUM_APPLIED_PRICE_HA_ALL)
                     // ... remaining visual parameters fall back to defaults
                    );

if(handle == INVALID_HANDLE)
  {
   Print("Critical Error: Failed to create Bollinger_Bands_PercentB handle.");
   return;
  }

//--- Read the latest finalized (closed bar) values
double pb_val[];
ArraySetAsSeries(pb_val, true);

if(CopyBuffer(handle, 0, 1, 2, pb_val) == 2)
  {
   double pb_curr = pb_val[0];    // Closed bar (Bar 1)
   double pb_prev = pb_val[1];    // Prior closed bar (Bar 2)

   // Example Strategy: Bullish Volatility Breakout (> 1.0)
   if(pb_prev <= 1.0 && pb_curr > 1.0)
     {
      // Open Long Momentum Breakout Order...
     }

   // Example Strategy: Bearish Reversion (< 0.5)
   if(pb_prev >= 0.5 && pb_curr < 0.5)
     {
      // Close Long / Open Short Mean Reversion Order...
     }
  }
```
