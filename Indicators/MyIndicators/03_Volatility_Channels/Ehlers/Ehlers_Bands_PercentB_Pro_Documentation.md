# Ehlers Bands %B Pro (v2.12)

## Institutional Multi-Timeframe %B Oscillator Around Zero-Lag Ehlers RMS & StDev Volatility Envelopes

**Enterprise Ultra Edition — High-Concurrency Zero-Copy DSP Engine for MetaTrader 5*

---

## 1. Executive Summary & Clean-Slate Architecture

**Ehlers Bands %B Pro (v2.12)** is the dedicated normalized subwindow oscillator companion to **Ehlers Bands Pro**, quantifying exact price location within Ehlers’ low-pass volatility envelopes (`SuperSmoother` / `UltimateSmoother` centerlines with `RMS Residual` or `Classic StDev` dispersion).

Engineered on a **Zero-Copy Composition Architecture (`Ehlers_Bands_PercentB_Calculator.mqh` v1.10)**, the indicator embeds the core `CEhlersBandsCalculator` engine through a lightweight protected price accessor (`CEhlersBandsPriceAccessor`). This preserves **Single Source of Truth (SSOT)** integrity without duplicating Heikin Ashi passes or copying historical arrays on live ticks:

```text
┌────────────────────────────────────────────────────────────────────────┐
│                 EHLERS BANDS %B ARCHITECTURAL OVERVIEW                 │
├────────────────────────────────────────────────────────────────────────┤
│ 1. Zero-Copy Composition      • Embeds CEhlersBandsCalculator via      │
│                                 CEhlersBandsPriceAccessor              │
│                               • O(1) direct m_price[i] lookup on ticks │
├────────────────────────────────────────────────────────────────────────┤
│ 2. Dual Plot Engine (Plot 0)  • PB_PLOT_LINE: DRAW_COLOR_LINE          │
│                               • PB_PLOT_HISTOGRAM: DRAW_COLOR_HISTOGRAM2│
│                                 anchored symmetrically around 0.50     │
├────────────────────────────────────────────────────────────────────────┤
│ 3. Pure OnInit Level Control  • Base levels (1.0, 0.5, 0.0) in DarkGray│
│                               • Optional OB/OS levels with independent │
│                                 Overbought & Oversold colors & styles  │
├────────────────────────────────────────────────────────────────────────┤
│ 4. Single-Pass HA Support     • Supports all 7 Standard and 7 Synthetic│
│                                 Heikin Ashi price sources seamlessly   │
├────────────────────────────────────────────────────────────────────────┤
│ 5. 2026 MTF Fast-Path Protocol• Atomic single-query CopyRates() sync   │
│                               • Two-Pointer Chronological Sweep (O(N)) │
│                               • Binary search snapping (ArrayBsearch)  │
└────────────────────────────────────────────────────────────────────────┘
```

---

## 2. Mathematical Foundations: Normalized %B & Boundary Guards

```text
                  RAW MARKET OHLC INPUT (Standard or Heikin Ashi)
                                           │
                                           ▼
                   CEhlersBandsPriceAccessor (Single-Pass Price P[t])
                   ──> Upper[t], Lower[t], Centerline[t]
                                           │
                                           ▼
                       Width[t] = Upper[t] - Lower[t]
                       If Width[t] <= 1.0e-12 ──> EMPTY_VALUE
                                           │
                                           ▼
                       %B[t] = (P[t] - Lower[t]) / Width[t]
                                           │
                     ┌─────────────────────┴─────────────────────┐
                     ▼                                           ▼
            PB_PLOT_LINE                              PB_PLOT_HISTOGRAM
        (DRAW_COLOR_LINE)                       (DRAW_COLOR_HISTOGRAM2 vs 0.5)
```

### 2.1. Normalized %B Formulation

For each bar $t \ge \text{Warmup}$ (where $\text{Warmup} = \max(\text{InpSmoothPeriod}, \text{InpBandPeriod})$), the oscillator computes the unbounded normalized position of the prepared price $P_t$ inside the volatility envelope:

$$\%B_t = \frac{P_t - \text{LowerBand}_t}{\text{UpperBand}_t - \text{LowerBand}_t}$$

Key structural reference landmarks:

- **$\%B_t > 1.0$:** Price is trading strictly above the Upper Band (upper volatility breakout / overextension).
- **$\%B_t = 1.0$:** Price is exactly on the Upper Band.
- **$\%B_t = 0.5$:** Price is exactly on the Ehlers Centerline (`SuperSmoother` or `UltimateSmoother`).
- **$\%B_t = 0.0$:** Price is exactly on the Lower Band.
- **$\%B_t < 0.0$:** Price is trading strictly below the Lower Band (lower volatility breakdown / capitulation).

Because $\%B_t$ naturally exceeds $1.0$ and drops below $0.0$ during band breakouts, the subwindow scale is intentionally left unbounded (no `INDICATOR_MINIMUM = 0.0` clamping).

### 2.2. Degenerate Bandwidth & Zero-Division Guard

Let $\text{Width}_t = \text{UpperBand}_t - \text{LowerBand}_t$. During flat, illiquid, or zero-variance intervals where $\text{Width}_t \le 1.0 \times 10^{-12}$ (or when any input boundary equals `EMPTY_VALUE`), division is bypassed and the oscillator emits `EMPTY_VALUE` cleanly—preventing `NaN` or `+inf` propagation. In `PB_PLOT_HISTOGRAM` mode, `BufferBase[t]` simultaneously receives `EMPTY_VALUE` to suppress false baseline spikes.

### 2.3. 0.5-Centered Histogram Synthesis (`DRAW_COLOR_HISTOGRAM2`)

Standard MT5 `DRAW_COLOR_HISTOGRAM` draws bars strictly from `0.0`, which visually skews a `0.5`-centered oscillator. **Ehlers Bands %B Pro** resolves this by binding `DRAW_COLOR_HISTOGRAM2` across `BufferPB` and `BufferBase` (constant `0.5` on valid bars), causing bullish expansion (`%B > 0.5`) to project upward from `0.5` and bearish pressure (`%B < 0.5`) to project downward from `0.5`.

---

## 3. Color Zone & Visualization Matrices

### 3.1. 5-Zone Thermal / Breakout Matrix (`PB_COLOR_ZONES`)

Let $T_{\text{OB}} = \text{InpOverboughtLvl}$ (default `0.80`) and $T_{\text{OS}} = \text{InpOversoldLvl}$ (default `0.20`):

| Color Index | Condition | Default Color | Quantitative Market Regime |
| :---: | :--- | :---: | :--- |
| **0** | $T_{\text{OS}} < \%B_t < T_{\text{OB}}$ | `clrDarkGray` | Equilibrium / Intra-channel noise |
| **1** | $T_{\text{OB}} \le \%B_t < 1.0$ | `clrMediumSeaGreen` | Bullish upper-band pressure zone |
| **2** | $\%B_t \ge 1.0$ | `clrDodgerBlue` | Upper Band Breakout / Bullish climax |
| **3** | $0.0 < \%B_t \le T_{\text{OS}}$ | `clrCoral` | Bearish lower-band pressure zone |
| **4** | $\%B_t \le 0.0$ | `clrCrimson` | Lower Band Breakdown / Bearish capitulation |

### 3.2. Color Logic & Plot Style Modes

| Setting | Mode | Visual Behavior & Analytical Use |
| :--- | :--- | :--- |
| `InpColorMode` | `PB_COLOR_ZONES` | Full 5-zone state classification highlighting OB/OS pressure and band breakouts. |
| `InpColorMode` | `PB_COLOR_TREND_MID` | Binary regime split around the `0.50` centerline (`%B >= 0.50` Green vs `%B < 0.50` Coral). |
| `InpColorMode` | `PB_COLOR_SINGLE` | Uniform single-color curve (`InpColorSingle`) for clean divergence spotting. |
| `InpPlotStyle` | `PB_PLOT_LINE` | Continuous colored oscillator curve (`DRAW_COLOR_LINE`). |
| `InpPlotStyle` | `PB_PLOT_HISTOGRAM` | Vertical colored impulse bars anchored symmetrically at the `0.50` centerline (`DRAW_COLOR_HISTOGRAM2`). |

---

## 4. Enterprise MTF Fast-Path Protocol

When projecting a higher-timeframe `%B` oscillator onto a lower-timeframe execution chart (`InpTimeframe > Period()`):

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

1. **Asynchronous Readiness Daemon:** `OnTimer()` delegates once per second to `CDataSync::OnTimerUpdate(...)`; `OnCalculate()` gates execution via `CDataSync::EnsureHTFDataReady(...)`.
2. **Atomic Bulk Copy & HTF Calculation:** On cold start or new HTF bar closure, a single `CopyRates()` retrieves up to 3,000 HTF bars, computes `%B` and color indices on the clean HTF domain, and maps them to LTF bars via a single $O(N)$ **Two-Pointer Chronological Sweep** (zero `iBarShift()` calls).
3. **Live-Tick RAM Mocking:** Intra-bar ticks fetch only the single forming HTF candle (`CopyRates(..., 0, 1, htf_rate)`), recalculate index `g_htf_count - 1` strictly in RAM, and update only the active forming LTF block located via $O(\log N)$ `ArrayBsearch()`.

---

## 5. Parameters Reference

### === Timeframe Settings ===

- **`InpTimeframe`** (*default: `PERIOD_CURRENT`*): Calculation timeframe. Use `PERIOD_CURRENT` for native execution or any higher timeframe (`PERIOD_M15` to `PERIOD_MN1`) for MTF staircase projection.

### === Ehlers Bands Core Settings ===

- **`InpCenterlineType`** (*default: `SUPERSMOOTHER`*): `SUPERSMOOTHER` or `ULTIMATESMOOTHER`.
- **`InpSmoothPeriod`** (*default: `20`*): Centerline cutoff smoothing period.
- **`InpBandsMode`** (*default: `BANDS_RMS_RESIDUAL`*): `BANDS_RMS_RESIDUAL` (tight trend-tracking residual) or `BANDS_CLASSIC_STDEV` (standard deviation around current filter).
- **`InpBandPeriod`** (*default: `20`*): Dispersion lookback period.
- **`InpMultiplier`** (*default: `2.0`*): Volatility envelope multiplier.
- **`InpSourcePrice`** (*default: `PRICE_CLOSE_STD`*): Applied price source (7 Standard or 7 Synthetic Heikin Ashi modes).

### === %B Zones & Visuals ===

- **`InpPlotStyle`** (*default: `PB_PLOT_LINE`*): Selects `PB_PLOT_LINE` (`DRAW_COLOR_LINE`) or `PB_PLOT_HISTOGRAM` (`DRAW_COLOR_HISTOGRAM2` centered at `0.5`).
- **`InpColorMode`** (*default: `PB_COLOR_ZONES`*): Selects `PB_COLOR_ZONES`, `PB_COLOR_TREND_MID`, or `PB_COLOR_SINGLE`.
- **`InpOverboughtLvl`** (*default: `0.80`*): Overbought zone threshold (must satisfy `0.50 <= InpOverboughtLvl <= 1.00`).
- **`InpOversoldLvl`** (*default: `0.20`*): Oversold zone threshold (must satisfy `0.00 <= InpOversoldLvl <= 0.50` and `InpOversoldLvl < InpOverboughtLvl`).
- **`InpLineStyle`** (*default: `STYLE_SOLID`*): Stroke style for `%B` curve.
- **`InpLineWidth`** (*default: `2`*): Line thickness / histogram bar width.
- **`InpColorSingle`** (*default: `clrDodgerBlue`*): Color used when `InpColorMode = PB_COLOR_SINGLE`.
- **`InpColorNeutral`** (*default: `clrDarkGray`*): Zone color for equilibrium (`Color Index 0`).
- **`InpColorBullZone`** (*default: `clrMediumSeaGreen`*): Zone color for bullish pressure (`Color Index 1`).
- **`InpColorBullBreak`** (*default: `clrDodgerBlue`*): Zone color for upper band breakout (`Color Index 2`).
- **`InpColorBearZone`** (*default: `clrCoral`*): Zone color for bearish pressure (`Color Index 3`).
- **`InpColorBearBreak`** (*default: `clrCrimson`*): Zone color for lower band breakdown (`Color Index 4`).

### === Overbought / Oversold Level Lines ===

*(Base levels `1.0`, `0.5`, and `0.0` are always managed cleanly in `OnInit()` as `clrDarkGray`, `STYLE_DOT`.)*

- **`InpShowOBOSLevels`** (*default: `true`*): Toggles rendering of the `InpOverboughtLvl` and `InpOversoldLvl` horizontal reference lines.
- **`InpOBLevelColor`** (*default: `clrMediumSeaGreen`*): Independent color for the Overbought level line.
- **`InpOSLevelColor`** (*default: `clrCoral`*): Independent color for the Oversold level line.
- **`InpOBOSStyle`** (*default: `STYLE_DOT`*): Line style for both OB and OS reference levels.

---

## 6. Quantitative Trading Playbooks

```text
┌────────────────────────────────────────────────────────────────────────┐
│                     EHLERS BANDS %B PLAYBOOKS                          │
├────────────────────────────────────────────────────────────────────────┤
│ 1. RMS Band-Walk Momentum:   %B holds >= 0.80 (or >= 1.0) in RMS mode  │
│                              signals sustained directional impulse.    │
│ 2. Exhaustion Snapback:      %B spikes > 1.0 then closes back < 0.80   │
│                              (or < 0.0 then > 0.20) -> Mean reversion. │
│ 3. Midline (0.50) Pullback:  In bullish trend, %B dips into 0.35..0.50 │
│                              and reclaims >= 0.50 -> Trend entry.      │
│ 4. MTF Macro Regime Filter:  Permit M15 longs only while H4 %B > 0.50. │
└────────────────────────────────────────────────────────────────────────┘
```

### 6.1. Playbook 1: RMS Band-Walk Continuation

- **Setup:** `InpBandsMode = BANDS_RMS_RESIDUAL`, `InpPlotStyle = PB_PLOT_HISTOGRAM`.
- **Logic:** Because RMS bands remain tight during steady trends, sustained closes with `%B >= 0.80` (Green/Blue bars) confirm healthy trend persistence rather than overbought exhaustion. Exit or trail stops only when bars drop back into the gray equilibrium zone (`%B < 0.50`).

### 6.2. Playbook 2: Volatility Exhaustion Reversal

- **Setup:** `InpMultiplier = 2.5` or `2.0` (`BANDS_CLASSIC_STDEV` in ranging regimes).
- **Logic:** When `%B` prints an extreme excursion beyond `1.0` (`clrDodgerBlue`) followed by a closed bar dropping back below `InpOverboughtLvl` (`0.80`), momentum exhaustion is confirmed; target the `0.50` centerline. Mirror logic applies below `0.0` (`clrCrimson`) reclaiming `0.20`.

### 6.3. Playbook 3: Equilibrium (`0.50`) Pullback Continuation

- **Setup:** `InpColorMode = PB_COLOR_TREND_MID`.
- **Logic:** Following a strong `%B >= 0.80` expansion impulse, wait for a controlled pullback toward `0.50` (centerline touch) without breaking deeply below `0.30`. Re-enter in the dominant direction on the first closed bar reclaiming `%B >= 0.50`.

### 6.4. Playbook 4: Multi-Timeframe Macro Step Alignment

- **Setup:** Attach an H4-configured `Ehlers_Bands_PercentB_Pro` (`InpTimeframe = PERIOD_H4`) on an M15 execution chart.
- **Rule:** Restrict M15 long entries to regimes where `BufferPB_H4 > 0.50`, and short entries to regimes where `BufferPB_H4 < 0.50`.

> **Risk & Testing Disclaimer:** This indicator implements mathematical volatility normalization logic strictly for analytical and research purposes. It does not guarantee profitability or risk-free trading. All strategies and automated setups built upon this indicator require thorough out-of-sample validation and forward testing; historical backtest results do not guarantee future performance.

---

## 7. Indicator Buffer Map & Developer API

**Ehlers Bands %B Pro** exposes 3 internal buffers bound to 1 plot. Regardless of visual plot style, **Buffer `0` always stores the canonical `%B` value**, ensuring stable EA integration.

### Output Buffer Indexing

| Buffer Index | Identifier | Mode: `PB_PLOT_LINE` | Mode: `PB_PLOT_HISTOGRAM` | Description |
| :---: | :--- | :---: | :---: | :--- |
| **0** | `BufferPB` | `INDICATOR_DATA` | `INDICATOR_DATA` | Normalized `%B` oscillator value (`EMPTY_VALUE` on warmup/degenerate bars) |
| **1** | `BufferPBColor` / `BufferBase` | `INDICATOR_COLOR_INDEX` | `INDICATOR_DATA` (`0.5`) | Color index (`0..4`) in Line mode; `0.5` histogram anchor in Histogram2 mode |
| **2** | `BufferBase` / `BufferPBColor` | `INDICATOR_CALCULATIONS` | `INDICATOR_COLOR_INDEX` | Inactive calculation buffer in Line mode; Color index (`0..4`) in Histogram2 mode |

*All buffers strictly preserve non-series chronological indexing internally (`ArraySetAsSeries = false`), with the live bar at `rates_total - 1`.*

### Expert Advisor / Scanner Integration (`iCustom`)

```mql5
//--- Create handle for Native or MTF Ehlers Bands %B Pro
int handle = iCustom(_Symbol, _Period, "Ehlers_Bands_PercentB_Pro",
                     PERIOD_CURRENT,             // InpTimeframe
                     SUPERSMOOTHER,              // InpCenterlineType
                     20,                         // InpSmoothPeriod
                     BANDS_RMS_RESIDUAL,         // InpBandsMode
                     20,                         // InpBandPeriod
                     2.0,                        // InpMultiplier
                     PRICE_CLOSE_STD             // InpSourcePrice
                     // ... visual parameters fall back to defaults
                    );

if(handle == INVALID_HANDLE)
  {
   Print("Critical Error: Failed to create Ehlers_Bands_PercentB_Pro handle.");
   return;
  }

//--- Read latest finalized (closed bar) %B values
double pb_val[];
ArraySetAsSeries(pb_val, true);

if(CopyBuffer(handle, 0, 1, 2, pb_val) == 2)
  {
   double pb_curr = pb_val[0]; // Closed bar (Bar 1)
   double pb_prev = pb_val[1]; // Previous closed bar (Bar 2)

   if(pb_curr != EMPTY_VALUE && pb_prev != EMPTY_VALUE)
     {
      // Example Strategy: Upper Band Breakout confirmation
      if(pb_prev < 1.0 && pb_curr >= 1.0)
        {
         // %B crossed above Upper Band (1.0) on closed bar
        }
     }
  }
```
