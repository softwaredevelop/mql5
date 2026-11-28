# Ehlers Channel %C Pro (v2.00)

## Institutional Multi-Timeframe %C Oscillator Around Zero-Lag Ehlers ATR Volatility Channels

**Enterprise Ultra Edition — High-Concurrency Zero-Copy DSP Engine for MetaTrader 5*

---

## 1. Executive Summary & Clean-Slate Architecture

**Ehlers Channel %C Pro (v2.00)** is the dedicated normalized subwindow oscillator companion to **Ehlers Channel Pro** (John Ehlers’ Keltner-concept volatility channel). It measures exact price location within ATR-scaled channels built around zero-lag low-pass centerlines (**SuperSmoother** and **UltimateSmoother**).

Unlike variance-based `%B` oscillators whose denominators can abruptly collapse during quiet consolidations, **`%C` normalizes price against Wilder-smoothed True Range ($2 \cdot k \cdot \text{ATR}_t$)**—producing smoother channel-breakout tracking, superior noise immunity, and native support for hybrid `Standard / Synthetic Heikin Ashi` configurations.

Engineered on a **Zero-Copy Factory-Injected Composition Architecture (`Ehlers_Channel_PercentC_Calculator.mqh` v1.00)**, the engine inherits `CEhlersChannelCalculator`'s virtual `CreateCalculators()` factory via `CEhlersChannelPriceAccessor` to inject `CEhlersSmootherPriceAccessor`. This exposes $O(1)$ direct price lookups on the single-pass prepared `m_price[]` buffer **without modifying core shared libraries and without duplicating Heikin Ashi passes**:

```text
┌────────────────────────────────────────────────────────────────────────┐
│                EHLERS CHANNEL %C ARCHITECTURAL OVERVIEW                │
├────────────────────────────────────────────────────────────────────────┤
│ 1. Zero-Copy Factory Adapter  • Overrides CreateCalculators() via      │
│                                 CEhlersChannelPriceAccessor            │
│                               • O(1) direct m_price[i] lookup on ticks │
├────────────────────────────────────────────────────────────────────────┤
│ 2. Dual Plot Engine (Plot 0)  • PC_PLOT_LINE: DRAW_COLOR_LINE          │
│                               • PC_PLOT_HISTOGRAM: DRAW_COLOR_HISTOGRAM2│
│                                 anchored symmetrically around 0.50     │
├────────────────────────────────────────────────────────────────────────┤
│ 3. Hybrid HA + ATR Support    • Independent Price Source (Std / HA)    │
│                                 and ATR Source (Standard / HA Hybrid)  │
├────────────────────────────────────────────────────────────────────────┤
│ 4. Pure OnInit Level Control  • Base levels (1.0, 0.5, 0.0) in DarkGray│
│                               • Optional OB/OS levels with independent │
│                                 Overbought & Oversold colors & styles  │
├────────────────────────────────────────────────────────────────────────┤
│ 5. 2026 MTF Fast-Path Protocol• Atomic single-query CopyRates() sync   │
│                               • Two-Pointer Chronological Sweep (O(N)) │
│                               • Binary search snapping (ArrayBsearch)  │
└────────────────────────────────────────────────────────────────────────┘
```

---

## 2. Mathematical Foundations: Normalized ATR Channel %C

```text
                  RAW MARKET OHLC INPUT (Standard or Heikin Ashi)
                                           │
                                           ▼
                   CEhlersChannelPriceAccessor (Single-Pass Price P[t])
                   ──> Centerline[t], ATR[t] ──> Upper[t], Lower[t]
                                           │
                                           ▼
                       Width[t] = Upper[t] - Lower[t] = 2 * k * ATR[t]
                       If Width[t] <= 1.0e-12 ──> EMPTY_VALUE
                                           │
                                           ▼
                       %C[t] = (P[t] - Lower[t]) / Width[t]
                                           │
                     ┌─────────────────────┴─────────────────────┐
                     ▼                                           ▼
            PC_PLOT_LINE                              PC_PLOT_HISTOGRAM
        (DRAW_COLOR_LINE)                       (DRAW_COLOR_HISTOGRAM2 vs 0.5)
```

### 2.1. Normalized %C Formulation

For each bar $t \ge \text{Warmup}$ (where $\text{Warmup} = \max(\text{InpPeriod}, \text{InpAtrPeriod})$), the channel boundaries are:

$$\text{UpperBand}_t = \text{Centerline}_t + k \cdot \text{ATR}_t$$
$$\text{LowerBand}_t = \text{Centerline}_t - k \cdot \text{ATR}_t$$

The oscillator evaluates the unbounded normalized position of the prepared price $P_t$ inside this ATR envelope:

$$\%C_t = \frac{P_t - \text{LowerBand}_t}{\text{UpperBand}_t - \text{LowerBand}_t} = \frac{P_t - (\text{Centerline}_t - k \cdot \text{ATR}_t)}{2 \cdot k \cdot \text{ATR}_t}$$

Key structural reference landmarks:

- **$\%C_t > 1.0$:** Price is trading strictly above the Upper ATR Band (sustained ATR channel breakout).
- **$\%C_t = 1.0$:** Price touches the Upper ATR Band ($+k \cdot \text{ATR}$).
- **$\%C_t = 0.5$:** Price rests exactly on the Ehlers Centerline (`SuperSmoother` or `UltimateSmoother`).
- **$\%C_t = 0.0$:** Price touches the Lower ATR Band ($-k \cdot \text{ATR}$).
- **$\%C_t < 0.0$:** Price is trading strictly below the Lower ATR Band (downward ATR breakdown).

### 2.2. Why %C Complements %B

In standard-deviation or RMS `%B` indicators, low-volatility squeezes can compress the denominator sharply, causing small price fluctuations to trigger large `%B` swings. Because `%C` normalizes by Wilder-smoothed True Range ($2 \cdot k \cdot \text{ATR}_t$), the denominator evolves smoothly across volatility regimes—making `%C` ideal for detecting authentic range expansions and sustained trend-channel rides.

### 2.3. Degenerate Bandwidth & Zero-Division Guard

When $\text{Width}_t = \text{UpperBand}_t - \text{LowerBand}_t \le 1.0 \times 10^{-12}$ (or when any boundary equals `EMPTY_VALUE`), division is bypassed and the output emits `EMPTY_VALUE`, preventing `NaN` or `+inf` propagation. In `PC_PLOT_HISTOGRAM` mode, `BufferBase[t]` also receives `EMPTY_VALUE` on warmup and degenerate bars.

### 2.4. 0.5-Centered Histogram Synthesis (`DRAW_COLOR_HISTOGRAM2`)

Standard `DRAW_COLOR_HISTOGRAM` anchors all bars at `0.0`. **Ehlers Channel %C Pro** uses `DRAW_COLOR_HISTOGRAM2` across `BufferPC` and `BufferBase` (constant `0.5` on valid bars), projecting bullish momentum (`%C > 0.5`) upward from `0.5` and bearish pressure (`%C < 0.5`) downward from `0.5`.

---

## 3. Color Zone, Plot & ATR Mode Matrices

### 3.1. 5-Zone Thermal / Breakout Matrix (`PC_COLOR_ZONES`)

Let $T_{\text{OB}} = \text{InpOverboughtLvl}$ (default `0.80`) and $T_{\text{OS}} = \text{InpOversoldLvl}$ (default `0.20`):

| Color Index | Condition | Default Color | Quantitative Market Regime |
| :---: | :--- | :---: | :--- |
| **0** | $T_{\text{OS}} < \%C_t < T_{\text{OB}}$ | `clrDarkGray` | Equilibrium / Intra-channel consolidation |
| **1** | $T_{\text{OB}} \le \%C_t < 1.0$ | `clrMediumSeaGreen` | Bullish upper-channel pressure zone |
| **2** | $\%C_t \ge 1.0$ | `clrDodgerBlue` | Upper ATR Band Breakout / Expansion impulse |
| **3** | $0.0 < \%C_t \le T_{\text{OS}}$ | `clrCoral` | Bearish lower-channel pressure zone |
| **4** | $\%C_t \le 0.0$ | `clrCrimson` | Lower ATR Band Breakdown / Bearish impulse |

### 3.2. Plot Style, Color Logic & ATR Source Modes

| Setting | Mode | Visual / Quantitative Behavior |
| :--- | :--- | :--- |
| `InpPlotStyle` | `PC_PLOT_LINE` | Continuous colored oscillator curve (`DRAW_COLOR_LINE`). |
| `InpPlotStyle` | `PC_PLOT_HISTOGRAM` | Vertical colored bars anchored symmetrically at `0.50` (`DRAW_COLOR_HISTOGRAM2`). |
| `InpColorMode` | `PC_COLOR_ZONES` | 5-zone state classification for OB/OS pressure and ATR breakouts. |
| `InpColorMode` | `PC_COLOR_TREND_MID` | Binary regime split around the `0.50` centerline (`%C >= 0.50` Green vs `%C < 0.50` Coral). |
| `InpColorMode` | `PC_COLOR_SINGLE` | Uniform single-color curve (`InpColorSingle`). |
| `InpAtrSource` | `ATR_SOURCE_STANDARD` | True Range computed on raw market OHLC bars (ideal for real stop/range scaling). |
| `InpAtrSource` | `ATR_SOURCE_HEIKIN_ASHI` | True Range computed on Synthetic Heikin Ashi candles for smoothed channel envelopes. |

---

## 4. Enterprise MTF Fast-Path Protocol

When projecting a higher-timeframe `%C` oscillator onto a lower-timeframe execution chart (`InpTimeframe > Period()`):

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

1. **Asynchronous Readiness Daemon:** `OnTimer()` delegates once per second to `CDataSync::OnTimerUpdate(...)`; `OnCalculate()` verifies HTF readiness via `CDataSync::EnsureHTFDataReady(...)`.
2. **Atomic Bulk Copy & HTF Calculation:** On cold start or new HTF bar closure, a single `CopyRates()` retrieves up to 3,000 HTF bars, runs the `%C` calculator on the clean HTF domain, and maps results onto LTF bars via a single $O(N)$ **Two-Pointer Chronological Sweep** (zero `iBarShift()` calls).
3. **Live-Tick RAM Mocking:** Intra-bar ticks copy only the forming HTF bar (`CopyRates(..., 0, 1, htf_rate)`), recompute index `g_htf_count - 1` strictly in RAM, and update only the active forming LTF block snapped via $O(\log N)$ `ArrayBsearch()`.

---

## 5. Parameters Reference

### === Timeframe Settings ===

- **`InpTimeframe`** (*default: `PERIOD_CURRENT`*): Calculation timeframe. Use `PERIOD_CURRENT` for native execution or any higher timeframe (`PERIOD_M15` to `PERIOD_MN1`) for MTF staircase projection.

### === Smoother Centerline Settings ===

- **`InpSmootherType`** (*default: `SUPERSMOOTHER`*): Selects `SUPERSMOOTHER` (critically damped 2-pole Butterworth) or `ULTIMATESMOOTHER` (zero-lag lead-injected filter).
- **`InpPeriod`** (*default: `20`*): Cutoff smoothing period for the Centerline.
- **`InpSourcePrice`** (*default: `PRICE_CLOSE_STD`*): Input price source (7 Standard or 7 Synthetic Heikin Ashi prices).

### === Channel (ATR) Settings ===

- **`InpAtrPeriod`** (*default: `14`*): Wilder RMA period for Average True Range calculation.
- **`InpMultiplier`** (*default: `2.0`*): Multiplier applied to ATR to define Upper and Lower Channel boundaries.
- **`InpAtrSource`** (*default: `ATR_SOURCE_STANDARD`*): Selects `ATR_SOURCE_STANDARD` or `ATR_SOURCE_HEIKIN_ASHI` (hybrid mode).

### === %C Zones & Visuals ===

- **`InpPlotStyle`** (*default: `PC_PLOT_LINE`*): Selects `PC_PLOT_LINE` (`DRAW_COLOR_LINE`) or `PC_PLOT_HISTOGRAM` (`DRAW_COLOR_HISTOGRAM2` centered at `0.5`).
- **`InpColorMode`** (*default: `PC_COLOR_ZONES`*): Selects `PC_COLOR_ZONES`, `PC_COLOR_TREND_MID`, or `PC_COLOR_SINGLE`.
- **`InpOverboughtLvl`** (*default: `0.80`*): Overbought zone threshold (`0.50 <= InpOverboughtLvl <= 1.00`).
- **`InpOversoldLvl`** (*default: `0.20`*): Oversold zone threshold (`0.00 <= InpOversoldLvl <= 0.50` and `InpOversoldLvl < InpOverboughtLvl`).
- **`InpLineStyle`** (*default: `STYLE_SOLID`*): Stroke style for `%C` curve.
- **`InpLineWidth`** (*default: `2`*): Line thickness / histogram bar width.
- **`InpColorSingle`** (*default: `clrDodgerBlue`*): Color used when `InpColorMode = PC_COLOR_SINGLE`.
- **`InpColorNeutral`** (*default: `clrDarkGray`*): Zone color for equilibrium (`Color Index 0`).
- **`InpColorBullZone`** (*default: `clrMediumSeaGreen`*): Zone color for bullish pressure (`Color Index 1`).
- **`InpColorBullBreak`** (*default: `clrDodgerBlue`*): Zone color for upper ATR band breakout (`Color Index 2`).
- **`InpColorBearZone`** (*default: `clrCoral`*): Zone color for bearish pressure (`Color Index 3`).
- **`InpColorBearBreak`** (*default: `clrCrimson`*): Zone color for lower ATR band breakdown (`Color Index 4`).

### === Overbought / Oversold Level Lines ===

*(Base reference levels `1.0`, `0.5`, and `0.0` are initialized cleanly in `OnInit()` as `clrDarkGray`, `STYLE_DOT`.)*

- **`InpShowOBOSLevels`** (*default: `true`*): Toggles rendering of the `InpOverboughtLvl` and `InpOversoldLvl` horizontal reference lines.
- **`InpOBLevelColor`** (*default: `clrMediumSeaGreen`*): Independent color for the Overbought level line.
- **`InpOSLevelColor`** (*default: `clrCoral`*): Independent color for the Oversold level line.
- **`InpOBOSStyle`** (*default: `STYLE_DOT`*): Line style for both OB and OS reference levels.

---

## 6. Quantitative Trading Playbooks

```text
┌────────────────────────────────────────────────────────────────────────┐
│                     EHLERS CHANNEL %C PLAYBOOKS                        │
├────────────────────────────────────────────────────────────────────────┤
│ 1. ATR Breakout Impulse:     %C crosses >= 1.0 (or <= 0.0) confirms    │
│                              price escaping the +/- k*ATR envelope.    │
│ 2. Hybrid HA Trend Ride:     HA Close + Standard ATR keeps %C >= 0.50  │
│                              throughout clean directional trends.      │
│ 3. Overextension Snapback:   %C spikes > 1.25 then closes back < 0.80  │
│                              -> Mean reversion back toward 0.50.       │
│ 4. MTF Macro Regime Filter:  Permit M15 longs only while H4 %C > 0.50. │
└────────────────────────────────────────────────────────────────────────┘
```

### 6.1. Playbook 1: ATR Channel Breakout Momentum

- **Setup:** `InpSmootherType = ULTIMATESMOOTHER`, `InpPeriod = 20`, `InpAtrPeriod = 14`, `InpMultiplier = 2.0`.
- **Logic:** Because ATR measures real bar-to-bar volatility without standard-deviation ballooning, a closed bar crossing `%C >= 1.0` (`clrDodgerBlue`) indicates a genuine volatility breakout beyond $2 \times \text{ATR}$. Hold trend exposure as long as `%C` remains above `0.50`.

### 6.2. Playbook 2: Hybrid HA Trend Continuity

- **Setup:** `InpSourcePrice = PRICE_HA_CLOSE`, `InpAtrSource = ATR_SOURCE_STANDARD`, `InpPlotStyle = PC_PLOT_HISTOGRAM`.
- **Logic:** Synthetic Heikin Ashi close suppresses microstructure whipsaws while standard ATR preserves objective market volatility scaling. Sustained green histogram bars above `0.50` capture multi-leg swing trends with minimal false exits.

### 6.3. Playbook 3: Extreme Channel Overextension Fade

- **Setup:** `InpColorMode = PC_COLOR_ZONES`, `InpMultiplier = 2.0` or `2.5`.
- **Logic:** In range-bound regimes, excursions beyond `%C > 1.20` followed by a closed bar dropping back beneath `InpOverboughtLvl` (`0.80`) signal exhaustion; target the `0.50` equilibrium midline. Symmetric logic applies below `0.0` reclaiming `0.20`.

### 6.4. Playbook 4: Multi-Timeframe Macro Step Alignment

- **Setup:** Attach an H4-configured `Ehlers_Channel_PercentC_Pro` (`InpTimeframe = PERIOD_H4`) on an M15 execution chart.
- **Rule:** Allow M15 long entries strictly when `BufferPC_H4 > 0.50`, and short entries strictly when `BufferPC_H4 < 0.50`.

> **Risk & Testing Disclaimer:** This indicator implements mathematical volatility normalization logic strictly for analytical and research purposes. It does not guarantee profitability or risk-free trading. All strategies and automated setups built upon this indicator require thorough out-of-sample validation and forward testing; historical backtest results do not guarantee future performance.

---

## 7. Indicator Buffer Map & Developer API

**Ehlers Channel %C Pro** exposes 3 internal buffers bound to 1 plot. Regardless of visual plot style, **Buffer `0` always stores the canonical `%C` value**, ensuring stable EA integration.

### Output Buffer Indexing

| Buffer Index | Identifier | Mode: `PC_PLOT_LINE` | Mode: `PC_PLOT_HISTOGRAM` | Description |
| :---: | :--- | :---: | :---: | :--- |
| **0** | `BufferPC` | `INDICATOR_DATA` | `INDICATOR_DATA` | Normalized `%C` oscillator value (`EMPTY_VALUE` on warmup/degenerate bars) |
| **1** | `BufferPCColor` / `BufferBase` | `INDICATOR_COLOR_INDEX` | `INDICATOR_DATA` (`0.5`) | Color index (`0..4`) in Line mode; `0.5` histogram anchor in Histogram2 mode |
| **2** | `BufferBase` / `BufferPCColor` | `INDICATOR_CALCULATIONS` | `INDICATOR_COLOR_INDEX` | Inactive calculation buffer in Line mode; Color index (`0..4`) in Histogram2 mode |

*All buffers strictly preserve non-series chronological indexing internally (`ArraySetAsSeries = false`), with the live bar at `rates_total - 1`.*

### Expert Advisor / Scanner Integration (`iCustom`)

```mql5
//--- Create handle for Native or MTF Ehlers Channel %C Pro
int handle = iCustom(_Symbol, _Period, "Ehlers_Channel_PercentC_Pro",
                     PERIOD_CURRENT,             // InpTimeframe
                     SUPERSMOOTHER,              // InpSmootherType
                     20,                         // InpPeriod
                     PRICE_CLOSE_STD,            // InpSourcePrice
                     14,                         // InpAtrPeriod
                     2.0,                        // InpMultiplier
                     ATR_SOURCE_STANDARD         // InpAtrSource
                     // ... visual parameters fall back to defaults
                    );

if(handle == INVALID_HANDLE)
  {
   Print("Critical Error: Failed to create Ehlers_Channel_PercentC_Pro handle.");
   return;
  }

//--- Read latest finalized (closed bar) %C values
double pc_val[];
ArraySetAsSeries(pc_val, true);

if(CopyBuffer(handle, 0, 1, 2, pc_val) == 2)
  {
   double pc_curr = pc_val[0]; // Closed bar (Bar 1)
   double pc_prev = pc_val[1]; // Previous closed bar (Bar 2)

   if(pc_curr != EMPTY_VALUE && pc_prev != EMPTY_VALUE)
     {
      // Example Strategy: Upper ATR Channel Breakout confirmation
      if(pc_prev < 1.0 && pc_curr >= 1.0)
        {
         // %C crossed above Upper ATR Band (1.0) on closed bar
        }
     }
  }
```
