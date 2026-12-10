# Momentum Z-Score Pro (v1.00)

## Institutional Standardized Price-Change Velocity & Climax Oscillator

**Enterprise Ultra Edition — 7-Zone Super-Thermal Palette, Synthetic Heikin Ashi & Chan O(1) Engine for MetaTrader 5*

---

## 1. Executive Summary & Clean-Slate Architecture

**Momentum Z-Score Pro (v1.00)** is a standardized impulse and exhaustion oscillator measuring how many standard deviations ($\sigma$) the current $K$-bar price change ($\Delta P_t = P_t - P_{t-K}$) deviates from its rolling $N$-bar historical mean.

Whereas **VWAP V-Score** measures *price location* relative to a session equilibrium (mean-reversion overextension), **Momentum Z-Score** measures the **first derivative of price (bar-to-bar velocity / breakout impulse)**. This makes it equally effective for filtering authentic Market Structure Breaks (`|Z| > 0.5`), detecting directional flow expansion (`>= +1.5`), and spotting climax exhaustion spikes (`>= +2.5` or `<= -2.5`).

Engineered around **`Momentum_ZScore_Calculator.mqh` (v1.00)**, it embeds single-pass **Synthetic Heikin Ashi** routing, exact 2-pass centered closed-bar statistics, **Chan’s $O(1)$ Parallel Variance Identity** on live ticks, and a full **Two-Pointer MTF Fast-Path**:

```text
┌────────────────────────────────────────────────────────────────────────┐
│               MOMENTUM Z-SCORE PRO ARCHITECTURAL OVERVIEW              │
├────────────────────────────────────────────────────────────────────────┤
│ 1. Zero-Drift Chan O(1)       • Exact 2-pass centered closed-bar math  │
│    (Zero Per-Tick Loops)        • Chan (N-1)+1 identity on live ticks    │
├────────────────────────────────────────────────────────────────────────┤
│ 2. Configurable Velocity Step • InpMomStep = 1 (Bar-to-bar change) or  │
│    & Rolling Window             K > 1 (Multi-bar impulse waves)        │
├────────────────────────────────────────────────────────────────────────┤
│ 3. 7-Zone Super-Thermal       • Symmetrical Sigma palette (§15.3) from │
│    Color Classification         clrMidnightBlue (>= +2.5) to clrDarkRed│
├────────────────────────────────────────────────────────────────────────┤
│ 4. Single-Pass HA Pipeline    • Supports all 7 Standard & 7 Synthetic  │
│                                 Heikin Ashi applied price sources      │
├────────────────────────────────────────────────────────────────────────┤
│ 5. 2026 MTF Fast-Path Protocol• Atomic CopyRates() + Two-Pointer Sweep │
│                                 + ArrayBsearch live-block snapping     │
└────────────────────────────────────────────────────────────────────────┘
```

---

## 2. Mathematical Foundations: Velocity Normalization & Chan $O(1)$

```text
                  RAW MARKET OHLC INPUT (Standard or Heikin Ashi)
                                           │
                                           ▼
                   Single-Pass Price Preparation P[t]
                   ──> Price Change: ΔP[t] = P[t] - P[t - K]   (K = InpMomStep)
                                           │
                                           ▼
        Closed Bars: Exact 2-Pass Population Mean & StDev over N deltas
        Live Ticks:  Chan O(1) Parallel Update using anchored (N-1) state
                                           │
                                           ▼
                  Z[t] = (ΔP[t] - Mean) / StDev   (EMPTY_VALUE if σ <= 1e-12)
```

### 2.1. Price-Change Velocity & Population Z-Score

For step offset $K = \text{InpMomStep}$ ($K \ge 1$) and rolling lookback $N = \text{InpZPeriod}$ ($N \ge 3$), the first valid Z-Score index is $\text{first\_z} = K + N - 1$. Bars $0 \dots \text{first\_z}-1$ emit `EMPTY_VALUE`.

At every bar $t \ge K$:

$$\Delta P_t = P_t - P_{t - K}$$

Over the rolling window $[\Delta P_{t - N + 1}, \dots, \Delta P_t]$:

$$\mu_t = \frac{1}{N} \sum_{j=0}^{N-1} \Delta P_{t - j}, \qquad \sigma_t = \sqrt{\frac{1}{N} \sum_{j=0}^{N-1} (\Delta P_{t - j} - \mu_t)^2}$$

$$Z_t = \begin{cases} \dfrac{\Delta P_t - \mu_t}{\sigma_t}, & \text{if } \sigma_t > 10^{-12} \\ \text{EMPTY\_VALUE}, & \text{otherwise} \end{cases}$$

### 2.2. Zero-Drift Chan $O(1)$ Live-Tick Identity

When a new bar opens, the engine caches the exact centered moments over the $N - 1$ finalized deltas ($\bar{x}_{N-1}$ and $S_{xx}$). On live intra-bar ticks, $Z_{\text{live}}$ updates in strict $O(1)$ time with zero floating-point cancellation drift:

$$\delta = \Delta P_{\text{live}} - \bar{x}_{N-1}, \qquad \mu_{\text{live}} = \bar{x}_{N-1} + \frac{\delta}{N}$$

$$\text{VarSum}_{\text{live}} = S_{xx} + \frac{N - 1}{N}\, \delta^2, \qquad \sigma_{\text{live}} = \sqrt{\frac{\text{VarSum}_{\text{live}}}{N}}$$

$$Z_{\text{live}} = \frac{\Delta P_{\text{live}} - \mu_{\text{live}}}{\sigma_{\text{live}}}$$

---

## 3. Super-Thermal Palette & Configuration Matrices

### 3.1. Symmetrical 7-Zone Super-Thermal Sigma Palette (`MZ_COLOR_THERMAL`)

Let $L_F = \text{InpLevelFlow}$ (`1.50`), $L_C = \text{InpLevelClimax}$ (`2.00`), and $L_E = \text{InpLevelExtreme}$ (`2.50`):

| Color Index | Condition | Default Color | Quantitative Market Meaning |
| :---: | :--- | :---: | :--- |
| **0** | $-L_F < Z_t < +L_F$ (or `EMPTY_VALUE`) | `clrDarkGray` | Equilibrium / Normal bar-to-bar noise |
| **1** | $+L_F \le Z_t < +L_C$ | `clrLightSkyBlue` | Bullish flow expansion (strong upward thrust) |
| **2** | $+L_C \le Z_t < +L_E$ | `clrDeepSkyBlue` | Bullish climax impulse |
| **3** | $Z_t \ge +L_E$ | `clrMidnightBlue` | Extreme bullish exhaustion / climax spike |
| **4** | $-L_C < Z_t \le -L_F$ | `clrCoral` | Bearish flow expansion (strong downward thrust) |
| **5** | $-L_E < Z_t \le -L_C$ | `clrOrangeRed` | Bearish climax impulse |
| **6** | $Z_t \le -L_E$ | `clrDarkRed` | Extreme bearish capitulation spike |

### 3.2. Plot Style, Color Logic & Step Modes

| Setting | Mode | Visual & Analytical Behavior |
| :--- | :--- | :--- |
| `InpPlotStyle` | `MZ_PLOT_HISTOGRAM` | Zero-centered 7-color impulse bars (`DRAW_COLOR_HISTOGRAM`, omits redundant `0.0` level). |
| `InpPlotStyle` | `MZ_PLOT_LINE` | Continuous 7-color curve (`DRAW_COLOR_LINE`, includes `0.0` reference line). |
| `InpColorMode` | `MZ_COLOR_THERMAL` | Full 7-zone Super-Thermal classification across `Flow / Climax / Extreme`. |
| `InpColorMode` | `MZ_COLOR_SIGN` | Binary split: Positive (`Color Index 2`) vs Negative (`Color Index 5`). |
| `InpColorMode` | `MZ_COLOR_SINGLE` | Uniform single-color curve (`InpColorSingle`). |
| `InpMomStep` | `1` vs `K > 1` | `1` measures immediate 1-bar velocity (matching `MSB_OB_Toolkit_Pro`); `K = 3..5` measures multi-bar wave bursts. |

---

## 4. Enterprise MTF Fast-Path Protocol

When projecting higher-timeframe Momentum Z-Score onto a lower-timeframe execution chart (`InpTimeframe > Period()`):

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

1. **Asynchronous Readiness Daemon:** `OnTimer()` delegates once per second to `CDataSync::OnTimerUpdate(...)`; `OnCalculate()` gates execution via `CDataSync::EnsureHTFDataReady(...)` and returns `prev_calculated` on transient live gaps.
2. **Atomic Bulk Copy & Two-Pointer Sweep:** On startup or HTF bar closure, a single `CopyRates()` pulls up to 3,000 HTF bars, computes `CMomentumZScoreCalculator` on the HTF domain, and projects Z-Score values onto LTF candles via an $O(N)$ linear sweep.
3. **Live-Tick RAM Snapping:** Intra-bar ticks fetch only the single forming HTF bar (`CopyRates(..., 0, 1, htf_rate)`), recompute `live_idx` via Chan’s $O(1)$ formula, and vector-assign only the active forming LTF block located via $O(\log N)$ `ArrayBsearch()`.

---

## 5. Parameters Reference

### === Timeframe Settings ===

- **`InpTimeframe`** (*default: `PERIOD_CURRENT`*): Calculation timeframe (`PERIOD_CURRENT` or higher HTF `PERIOD_M15` to `PERIOD_MN1`).

### === Momentum Z-Score Core Settings ===

- **`InpZPeriod`** (*default: `50`*): Rolling mean and population StDev lookback window (minimum: `3`).
- **`InpMomStep`** (*default: `1`*): Price-change step offset $K$ (minimum: `1`; `1` = bar-to-bar velocity).
- **`InpSourcePrice`** (*default: `PRICE_CLOSE_STD`*): Applied price source (7 Standard or 7 Synthetic Heikin Ashi modes).

### === Visual Settings & 7-Zone Thresholds (Sigma) ===

- **`InpPlotStyle`** (*default: `MZ_PLOT_HISTOGRAM`*): Selects `MZ_PLOT_HISTOGRAM` or `MZ_PLOT_LINE`.
- **`InpColorMode`** (*default: `MZ_COLOR_THERMAL`*): Selects `MZ_COLOR_THERMAL`, `MZ_COLOR_SIGN`, or `MZ_COLOR_SINGLE`.
- **`InpLevelFlow`** (*default: `1.50`*): Flow expansion threshold (`> 0`).
- **`InpLevelClimax`** (*default: `2.00`*): Climax threshold (`> InpLevelFlow`).
- **`InpLevelExtreme`** (*default: `2.50`*): Extreme exhaustion threshold (`> InpLevelClimax`).
- **`InpLineStyle`**, **`InpLineWidth`**, **`InpColorSingle`**, **`InpColorNeutral`**, **`InpColorBullFlow`**, **`InpColorBullClimax`**, **`InpColorBullExt`**, **`InpColorBearFlow`**, **`InpColorBearClimax`**, **`InpColorBearExt`**: Complete color and stroke customization.

### === Reference Level Lines ===

- **`InpShowRefLevels`** (*default: `true`*): Displays `+/-InpLevelFlow` and `+/-InpLevelClimax` lines (plus `0.0` in Line mode).
- **`InpLevelColor`**, **`InpLevelStyle`**: Color and style of reference lines.

---

## 6. Quantitative Trading Playbooks

```text
┌────────────────────────────────────────────────────────────────────────┐
│                   MOMENTUM Z-SCORE PRO PLAYBOOKS                       │
├────────────────────────────────────────────────────────────────────────┤
│ 1. Breakout Impulse Gate:   Require |Z| >= 0.5 or >= 1.5 (Flow) to     │
│                             confirm structure breaks are not fakeouts. │
│ 2. Exhaustion Climax Fade:  Extreme spikes >= +2.5 (MidnightBlue) or   │
│                             <= -2.5 (DarkRed) into HTF S/R often pause.│
│ 3. Multi-Bar Wave Thrust:   Set InpMomStep = 3 or 5 to measure multi-  │
│                             candle impulse waves rather than 1-bar spikes│
│ 4. MTF HTF Impulse Context: Monitor H1 Momentum Z on an M15 chart to   │
│                             spot institutional hourly expansion bars.  │
└────────────────────────────────────────────────────────────────────────┘
```

### 6.1. Playbook 1: Breakout Impulse Verification

- **Setup:** `InpZPeriod = 50`, `InpMomStep = 1`, `InpSourcePrice = PRICE_CLOSE_STD`.
- **Logic:** When price crosses a major structural pivot (`Previous Highs & Lows` or `MSB & OB Toolkit`), verify that Momentum Z exceeds `+0.50` to `+1.50` (`clrLightSkyBlue`). Breakouts printing near `0.0` (gray) lack velocity backing and frequently fail back into the range.

### 6.2. Playbook 2: Climax Exhaustion & Mean-Reversion Warning

- **Logic:** Isolated bars spiking past `>= +2.50` (`clrMidnightBlue`) or `<= -2.50` (`clrDarkRed`) directly into an unmitigated Higher-Timeframe Order Block or Daily High/Low represent statistical velocity exhaustion—signaling profit-taking or counter-trend reversal watches rather than late breakout chasing.

### 6.3. Playbook 3: Multi-Bar Thrust Filtering (`InpMomStep > 1`)

- **Setup:** Set `InpMomStep = 4`, `InpZPeriod = 50`.
- **Logic:** Measures 4-bar cumulative impulse displacement normalized by recent 4-bar volatility, highlighting sustained directional waves on noisy intraday charts.

### 6.4. Playbook 4: Synthetic Heikin Ashi Impulse Smoothing

- **Setup:** Set `InpSourcePrice = PRICE_HA_CLOSE`.
- **Logic:** Dampens erratic candle-to-candle noise, isolating clean directional acceleration bursts.

> **Risk & Testing Disclaimer:** This indicator implements statistical price-change Z-Score normalization strictly for analytical and research purposes. It does not guarantee profitability or risk-free trading. All strategies and automated systems built upon this indicator require thorough out-of-sample validation and forward testing; historical backtest results do not guarantee future performance.

---

## 7. Indicator Buffer Map & Developer API

**Momentum Z-Score Pro** outputs 2 native buffers bound to 1 plot, formatted to 3 decimal places (`INDICATOR_DIGITS = 3`).

### Output Buffer Indexing

| Buffer Index | Identifier | Buffer Type | Values & Meaning |
| :---: | :--- | :---: | :--- |
| **0** | `BufferMomZ` | `INDICATOR_DATA` | Standardized price-change Z-Score (`EMPTY_VALUE` during warmup or zero StDev) |
| **1** | `BufferMomZColor` | `INDICATOR_COLOR_INDEX` | `0`=Neutral, `1`=BullFlow, `2`=BullClimax, `3`=BullExt, `4`=BearFlow, `5`=BearClimax, `6`=BearExt |

*All buffers strictly preserve non-series chronological ordering internally (`ArraySetAsSeries = false`), with the live bar at `rates_total - 1`.*

### Expert Advisor / Quantitative Integration (`iCustom`)

```mql5
//--- Create handle for Native or MTF Momentum Z-Score Pro
int handle = iCustom(_Symbol, _Period, "Momentum_ZScore_Pro",
                     PERIOD_CURRENT,             // InpTimeframe
                     50,                         // InpZPeriod
                     1,                          // InpMomStep
                     PRICE_CLOSE_STD,            // InpSourcePrice
                     MZ_PLOT_HISTOGRAM,          // InpPlotStyle
                     MZ_COLOR_THERMAL,           // InpColorMode
                     1.50,                       // InpLevelFlow
                     2.00,                       // InpLevelClimax
                     2.50                        // InpLevelExtreme
                     // ... visual parameters fall back to defaults
                    );

if(handle == INVALID_HANDLE)
  {
   Print("Critical Error: Failed to create Momentum_ZScore_Pro handle.");
   return;
  }

//--- Read latest finalized (closed bar) Momentum Z-Score
double z_val[];
ArraySetAsSeries(z_val, true);

if(CopyBuffer(handle, 0, 1, 2, z_val) == 2)
  {
   double z_curr = z_val[0]; // Closed bar (Bar 1)

   if(z_curr != EMPTY_VALUE)
     {
      // Example Strategy Filter: Strong bullish flow expansion without extreme exhaustion
      if(z_curr >= 1.50 && z_curr < 2.50)
        {
         // High-conviction upward velocity impulse confirmed
        }
     }
  }
```
