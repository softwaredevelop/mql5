# FRAMA Pro (v1.10)

## Institutional Fractal Adaptive Moving Average (John Ehlers & Sevcik FDI), Heikin Ashi, MTF Fast-Path & D/Alpha Diagnostics

**Enterprise Apex Edition — Unified Centralized Fractal Engine (`v2.10`), Zero-Heap & Thread-Safe Filter for MetaTrader 5**

---

## 1. Executive Summary & Architecture Overview

**FRAMA Pro (v1.10)** is an adaptive trend-following moving average for MetaTrader 5 built upon John Ehlers' Fractal Adaptive Moving Average (FRAMA) and powered by our unified **Central Fractal Engine (`Fractal_Engine.mqh v2.10`)**.

Conventional moving averages suffer from an inescapable lag-versus-smoothness tradeoff because market price series are non-stationary. **FRAMA Pro** resolves this by measuring local temporal self-similarity (Fractal Dimension $D \in [1.0, 2.0]$) on every bar and dynamically modulating an exponential smoothing constant $\alpha \in [0.01, 1.0]$. In clean directional trends ($D \to 1.0$), FRAMA tracks price almost tick-for-tick ($\alpha \to 1.0$); in sideways congestion ($D \to 2.0$), bandwidth collapses ($\alpha \to 0.01$), keeping the filter flat and immune to whipsaws.

```text
┌───────────────────────────────────────────────────────────────────────────────┐
│                      FRAMA PRO 3-TIER COMPONENT ARCHITECTURE                  │
├───────────────────────────────────────────────────────────────────────────────┤
│ 1. Fractal_Engine.mqh (v2.10)     • FDI_EHLERS_CLASSIC (High/Low Box-Count)   │
│                                   • FDI_SEVCIK_BROWNIAN (D=1.50 Baseline)     │
│                                   • FDI_SEVCIK_CANONICAL (Chaos* Suite Match) │
├───────────────────────────────────────────────────────────────────────────────┤
│ 2. FRAMA_Calculator.mqh (v2.10)   • Polymorphic Standard & Single-Pass HA     │
│                                   • Ehlers Exponential Alpha exp(-4.6·(D-1))  │
│                                   • OHLC, Diagnostic & Array Calculation APIs │
├───────────────────────────────────────────────────────────────────────────────┤
│ 3. FRAMA_Pro.mq5 (v1.10 Wrapper)  • Invariant 4-Buffer Layout (Data + D/Alpha)│
│                                   • Monochrome & 3-State Slope Coloring       │
│                                   • Two-Pointer MTF Fast-Path & CDataSync     │
└───────────────────────────────────────────────────────────────────────────────┘
```

### Supporting Core Infrastructure

- **`HeikinAshi_Tools.mqh` (`v3.10`):** Synthesizes Heikin Ashi OHLC candles in a single chronological pass (`CFRAMACalculator_HA`), feeding filtered `High`/`Low` ranges directly into Ehlers box-counting and filtered prices into the EMA kernel.
- **`DataSync_Tools.mqh` (`v1.20`):** Manages asynchronous higher-timeframe history readiness (`EnsureHTFDataReady`) and timer-driven synchronization (`OnTimerUpdate`).

---

## 2. Mathematical Foundations & Ehlers Scaling Theory

```text
           PRICE SOURCE: Standard OHLC or Single-Pass Heikin Ashi (14 Modes)
                                         │
                  ┌──────────────────────┴──────────────────────┐
                  ▼                                             ▼
       Ehlers Box-Counting (Even N)                Sevcik Waveform Path Length (N)
     N1 (Half 1), N2 (Half 2), N3 (Full)           Unit-Square Euclidean Length L
                  │                                             │
                  ▼                                             ▼
      D = ln((N1 + N2) / N3) / ln(2)             D = 1 + ln(L) / ln(denom)
                  └──────────────────────┬──────────────────────┘
                                         ▼
                           Clamp D strictly to [1.0, 2.0]
                                         │
                                         ▼
                     α = clamp(exp(-4.6 · (D - 1.0)), 0.01, 1.0)
                                         │
                                         ▼
                     FRAMA[i] = α · Price[i] + (1 - α) · FRAMA[i-1]
```

### 2.1. Generalized Fractal Scaling & Why Ehlers Requires an Even Period

To measure the fractal dimension $D$ of a generalized geometric pattern, the pattern is covered with $N_1$ small boxes of size $s_1$ and $N_2$ boxes of size $s_2$. Their scaling power law is:
$$\frac{N_2}{N_1} = \left(\frac{s_1}{s_2}\right)^D \quad\implies\quad D = \frac{\ln(N_2 / N_1)}{\ln(s_1 / s_2)}$$

Because financial price bars are uniformly sampled in time, John Ehlers approximated the box count over any interval as the average vertical range slope $(\text{Highest High} - \text{Lowest Low}) / \text{Length}$. To evaluate scaling across two resolution scales without arbitrary grid fitting, Ehlers splits the full lookback window of length $N$ into **two equal, contiguous half-windows of length $N/2$**:

- **Recent Half-Window ($[i - N/2 + 1 \dots i]$):**
  $$N_1 = \frac{\max(\text{High}_{\text{recent}}) - \min(\text{Low}_{\text{recent}})}{N / 2}$$
- **Prior Half-Window ($[i - N + 1 \dots i - N/2]$):**
  $$N_2 = \frac{\max(\text{High}_{\text{prior}}) - \min(\text{Low}_{\text{prior}})}{N / 2}$$
- **Combined Full Window ($[i - N + 1 \dots i]$, length $N = 2 \cdot (N/2)$):**
  $$N_3 = \frac{\max(\text{High}_{\text{full}}) - \min(\text{Low}_{\text{full}})}{N}$$

#### Why $N$ Must Be Even (`m_eff_period`)

For the two half-segments to contain an **exact, symmetric integer number of bars** ($N/2$ each) so that the full window is strictly double the scale of each half ($s_1 / s_2 = N / (N/2) = 2$), **$N$ must be an even integer**.

- In `CFractalEngine::Init()`, when `FDI_EHLERS_CLASSIC` is active, any odd input period is automatically rounded up to the next even integer:
  $$N_{\text{eff}} = \begin{cases} N + 1, & \text{if } N \bmod 2 \neq 0 \\ N, & \text{if } N \bmod 2 = 0 \end{cases}$$
  *(For example, an input `InpPeriod = 15` executes with `m_eff_period = 16`, reflected directly in the chart shortname `FRAMA Pro Ehlers(16)`.)*
- When `FRAMA_SEVCIK_BROWNIAN` or `FRAMA_SEVCIK_CANONICAL` is selected, no half-window split is performed, so any integer `InpPeriod >= 5` (odd or even) runs unmodified.

### 2.2. Ehlers Box-Counting Dimension & ALU Logarithm Reduction

Substituting the two-scale ratio into the scaling law yields:
$$D = \frac{\ln(N_1 + N_2) - \ln(N_3)}{\ln(2)}$$

`Fractal_Engine.mqh (v2.10)` applies the algebraic identity $\ln(A) - \ln(B) = \ln(A / B)$ to cut transcendental `MathLog()` calls in half, precomputes `m_inv_eff_period`, `m_inv_half_period`, and `m_inv_ln2 = 1.0 / ln(2)` inside `Init()`, and derives `HH3`/`LL3` in $O(1)$ from the already-scanned half-extrema:
$$D = \max\left(1.0,\; \min\left(2.0,\; \ln\left(\frac{N_1 + N_2}{N_3}\right) \cdot \frac{1}{\ln(2)}\right)\right)$$

If any segment range is flat ($N_1 \le 10^{-12}$ or $N_2 \le 10^{-12}$ or $N_3 \le 10^{-12}$), the engine preserves the prior valid `prev_d` (defaulting to `1.0` at startup), eliminating `MathLog(<= 0)` domain errors.

### 2.3. Sevcik Waveform Path Length Modes (`Fractal_Engine.mqh`)

When a Sevcik mode is chosen, `CFractalEngine` projects the 1-D applied price series $P_k$ ($k = 0 \dots N-1$) onto the unit square $[0, 1] \times [0, 1]$ and computes Euclidean curve length $L$:
$$L = \sum_{k=1}^{N-1} \sqrt{\left(\frac{1}{N - 1}\right)^2 + \left(\frac{P_k - P_{k-1}}{P_{\max} - P_{\min}}\right)^2}$$

- **`FRAMA_SEVCIK_BROWNIAN` (`FDI_SEVCIK_BROWNIAN`):**
  $$D = 1.0 + \frac{\ln(L)}{\ln(N - 1)}$$
  Scale-invariant formulation where pure Brownian Random Walk converges to $D = 1.50$ regardless of window length $N$.
- **`FRAMA_SEVCIK_CANONICAL` (`FDI_SEVCIK_CANONICAL`):**
  $$D = 1.0 + \frac{\ln(L)}{\ln(2 \cdot (N - 1))}$$
  Exact Sevcik (1998) formulation matching `ChaosWeightedRSI_Pro` and `ChaosWeightedStochastic_Pro` for cross-indicator diagnostics.

### 2.4. Log-Normal Adaptive Alpha & IIR Filter Kernel

Following Ehlers' log-normal mapping, the instantaneous EMA smoothing factor $\alpha$ is computed identically across all three modes:
$$\alpha = \max\left(0.01,\; \min\left(1.0,\; \exp(-4.6 \cdot (D - 1.0))\right)\right)$$

- At $D = 1.0$ (straight-line trend): $\alpha = \exp(0) = 1.000$ (zero lag; $\text{FRAMA}_i = P_i$).
- At $D = 2.0$ (space-filling congestion): $\alpha = \exp(-4.6) \approx 0.01005 \to 0.010$ (heavy smoothing comparable to a ~200-period SMA).

The recursive IIR update is:
$$\text{FRAMA}_i = \alpha \cdot P_i + (1.0 - \alpha) \cdot \text{FRAMA}_{i-1}$$

During the initial warmup (`0 <= i < m_eff_period - 1`), the internal state register `m_frama[i]` is seeded directly with `m_price[i]` (matching Ehlers' `If CurrentBar < N + 1 then Filt = Price`), while output buffers emit `EMPTY_VALUE` until the first complete $N_{\text{eff}}$-bar window finishes at `i = m_eff_period - 1`.

### 2.5. Exact Heikin Ashi Applied-Price Mapping

Negative `ENUM_APPLIED_PRICE_HA_ALL` values (`PRICE_HA_CLOSE = -1` through `PRICE_HA_WEIGHTED = -7`) are mapped to standard `ENUM_APPLIED_PRICE` constants via:
$$\text{price\_type} = -(\text{int})(\text{InpSourcePrice}) - 1 \quad (\text{when } \text{InpSourcePrice} \le -1)$$
In `CFRAMACalculator_HA`, `CHeikinAshi_Calculator` computes HA OHLC candles once per bar, supplying both the HA `High`/`Low` bounds (for `FRAMA_EHLERS_CLASSIC`) and the selected HA applied price without double-pass filtering.

---

## 3. Mode Matrices & Adaptive Filter Mechanics

### 3.1. Unified Fractal Dimension Method Mapping (`ENUM_FRAMA_CALC_MODE` to `ENUM_FDI_METHOD`)

`FRAMA_Calculator.mqh (v2.10)` maps its 3 user-selectable `ENUM_FRAMA_CALC_MODE` options 1:1 onto the unified `ENUM_FDI_METHOD` constants in `Fractal_Engine.mqh (v2.10)` (which also maintains `#define` aliases for legacy callers):

| FRAMA Mode (`ENUM_FRAMA_CALC_MODE`) | Central Engine Method (`ENUM_FDI_METHOD`) | Input Series | Period Rule | Random Walk Baseline ($D$ / $\alpha$) | Primary Advantage |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `FRAMA_EHLERS_CLASSIC` | `FDI_EHLERS_CLASSIC` (`= 3`) | `High[]` & `Low[]` (OHLC) | Even integer (`>= 2`, auto-even) | $D \approx 1.50$ / $\alpha \approx 0.100$ | True Ehlers specification; captures intrabar wick volatility |
| `FRAMA_SEVCIK_BROWNIAN` | `FDI_SEVCIK_BROWNIAN` (`= 0`) | 1-D `Price[]` | Any integer (`>= 5`) | $D = 1.50$ / $\alpha = 0.100$ | Scale-invariant across any $N$; ideal for 1-D array signals |
| `FRAMA_SEVCIK_CANONICAL` | `FDI_SEVCIK_CANONICAL` (`= 1`) | 1-D `Price[]` | Any integer (`>= 5`) | $D \approx 1.398$ at $N=16$ / $\alpha \approx 0.160$ | Identical FDI engine to `ChaosWeightedRSI` & `ChaosWeightedStoch` |

### 3.2. Line Coloring Modes (`ENUM_FRAMA_COLOR_MODE`)

| Color Mode Enum | Color Indexes | Color Mapping Logic | Plot–Buffer Assignment |
| :--- | :---: | :--- | :--- |
| `FRAMA_COLOR_SLOPE` | `3` | `0.0` = Flat (`InpColorFlat`), `1.0` = Rising (`FRAMA[i] > FRAMA[i-1]`), `2.0` = Falling (`FRAMA[i] < FRAMA[i-1]`) | Buffers `0` & `1` (`DRAW_COLOR_LINE`) |
| `FRAMA_COLOR_MONOCHROME` | `1` | Uniform `0.0` (`InpColorMono`) across all valid bars | Buffers `0` & `1` (`DRAW_COLOR_LINE`) |

### 3.3. Adaptive Response Reference Table

| Fractal Dimension ($D$) | Market Structure Regime | Resulting $\alpha = \exp(-4.6 \cdot (D - 1))$ | Equivalent EMA Period ($\frac{2}{\alpha} - 1$) |
| :---: | :--- | :---: | :---: |
| **$1.00$** | Pure linear impulse | `1.000` | `1.0` (Zero lag) |
| **$1.25$** | Strong directional trend | `0.317` | `5.3` |
| **$1.50$** | Unbiased Random Walk | `0.100` | `19.0` |
| **$1.75$** | Mean-reverting chop | `0.032` | `62.0` |
| **$2.00$** | Extreme congestion | `0.010` | `199.0` (Flat lock) |

---

## 4. Multi-Timeframe (MTF) Two-Pointer Fast-Path Protocol

When `InpTimeframe > Period()`, `FRAMA_Pro.mq5` activates the synchronized 2026 MTF Fast-Path engine (selecting a timeframe lower than the current chart period is rejected in `OnInit()` with `INIT_PARAMETERS_INCORRECT`):

```text
  HTF Domain (e.g. H4)
  [ HTF Bar 0 ]────────────────────────>[ HTF Bar 1 ]────────────────────────>[ HTF Forming ]
        │                                     │                                     │
        ▼ (Chronological 2-Pointer Projection)▼                                     ▼
  LTF Domain (e.g. M15)
  [m15][m15][m15][m15][m15][m15][m15][m15][m15][m15][m15][m15][m15][m15][m15][m15][m15][m15]
  └───────────────────┘ └───────────────────┘ └───────────────────┘ └─────────────────────┘
     Flat Step 0           Flat Step 1           Flat Step 2          Forming Block (Live)
```

1. **Background Sync Daemon:** `OnTimer()` executes at a 1-second interval and delegates strictly to `CDataSync::OnTimerUpdate()`. During transient data gaps, `OnCalculate()` returns `(prev_calculated > 0) ? prev_calculated : 0` to preserve existing state.
2. **Atomic Bulk HTF Sync (`Mode 2A`):** On startup or HTF bar closure, one `CopyRates()` query loads up to `MathMin(htf_bars, 3000)` HTF bars into pre-reserved chronological caches (`2048` capacity reserve). FRAMA, Fractal Dimension `D`, and Adaptive `Alpha` are computed in the HTF domain and projected onto LTF bars in a single $O(N)$ forward sweep without `iBarShift()`. Bars older than `h_time[0]` receive `EMPTY_VALUE`.
3. **Live-Tick RAM Mocking (`Mode 2B`):** Intra-bar ticks refresh only the forming HTF bar (`CopyRates(..., 0, 1, htf_rate)`) at `live_idx = g_htf_count - 1` and locate the forming LTF block start with $O(\log N)$ `ArrayBsearch()`.

---

## 5. Parameters Reference

### === Timeframe Settings ===

- **`InpTimeframe`** (*default: `PERIOD_CURRENT`*): Calculation timeframe (`PERIOD_CURRENT` or any timeframe `>= Period()`).

### === FRAMA Core Settings ===

- **`InpCalcMode`** (*default: `FRAMA_EHLERS_CLASSIC`*): Fractal dimension computation model (`FRAMA_EHLERS_CLASSIC`, `FRAMA_SEVCIK_BROWNIAN`, or `FRAMA_SEVCIK_CANONICAL`).
- **`InpPeriod`** (*default: `16`*, *min: `2` for Ehlers, `5` for Sevcik*): Lookback period $N$. Automatically rounded up to the next even integer when `FRAMA_EHLERS_CLASSIC` is selected with an odd number. Equivalent to `InpDisorderLength` in the `ChaosWeighted*` suite.
- **`InpSourcePrice`** (*default: `PRICE_MEDIAN_STD`*): Applied price source (`ENUM_APPLIED_PRICE_HA_ALL`). Defaults to `PRICE_MEDIAN_STD` (`(H+L)/2`) per Ehlers' original specification, and supports all 7 Standard and 7 Heikin Ashi applied prices.

### === Visual Settings ===

- **`InpColorMode`** (*default: `FRAMA_COLOR_SLOPE`*): Selects `FRAMA_COLOR_SLOPE` (Bull/Bear/Flat slope coloring) or `FRAMA_COLOR_MONOCHROME`.
- **`InpColorMono`** (*default: `clrDodgerBlue`*): Line color when `FRAMA_COLOR_MONOCHROME` is active.
- **`InpColorBull`** (*default: `clrMediumSeaGreen`*): Line color when FRAMA slope is rising (`FRAMA[i] > FRAMA[i-1]`).
- **`InpColorBear`** (*default: `clrCrimson`*): Line color when FRAMA slope is falling (`FRAMA[i] < FRAMA[i-1]`).
- **`InpColorFlat`** (*default: `clrGray`*): Line color when slope is neutral/flat.
- **`InpLineStyle`** (*default: `STYLE_SOLID`*): FRAMA line style.
- **`InpLineWidth`** (*default: `2`*): FRAMA line thickness.

---

## 6. Quantitative Trading Playbooks

```text
┌────────────────────────────────────────────────────────────────────────┐
│                         FRAMA PRO TRADING PLAYBOOKS                    │
├────────────────────────────────────────────────────────────────────────┤
│ 1. Congestion Flat-Lock:      Avoid trend entries when FRAMA flattens  │
│                               and Fractal Dim (D) holds above 1.60.    │
│ 2. Breakout Slope Ignition:   Enter directional breakouts as D drops   │
│                               below 1.35 and Alpha expands (> 0.20).   │
│ 3. Cross-Suite Chaos Sync:    Use Sevcik-Canonical mode to pair main   │
│                               chart FRAMA with ChaosWeightedRSI/Stoch. │
│ 4. MTF Dynamic Support/Resist:Project H4/D1 FRAMA onto M15/H1 charts   │
│                               for institutional pullback trails.       │
└────────────────────────────────────────────────────────────────────────┘
```

### 6.1. Playbook 1: Breakout Ignition via Data Window `D` & `Alpha`

- **Setup:** During range compression, FRAMA turns horizontal (`InpColorFlat`) while `BufferDimen` (`Fractal Dim (D)`) hovers near `1.55–1.85` and `BufferAlpha` remains suppressed below `0.08`.
- **Trigger:** When price breaks range structure cleanly, `D` drops sharply below `1.35`, `Alpha` accelerates above `0.20`, and price closes cleanly beyond FRAMA with a `Bull`/`Bear` slope flip.

### 6.2. Playbook 2: Cross-Suite Calibration with `ChaosWeighted*` Oscillators

- Set `InpCalcMode = FRAMA_SEVCIK_CANONICAL` and match `InpPeriod` to `InpDisorderLength` (`20`) of `ChaosWeightedRSI_Pro` or `ChaosWeightedStochastic_Pro` (configured with `FDI_SEVCIK_CANONICAL`), or match both to Ehlers (`FRAMA_EHLERS_CLASSIC` + `FDI_EHLERS_CLASSIC`).
- Both main-chart trend filtering and subwindow oscillator damping now operate on the exact same Fractal Dimension curve, enabling unified regime-gating rules in automated EAs.

### 6.3. Playbook 3: Multi-Timeframe Dynamic Trailing Baseline

- Attach an **H4** or **D1** `FRAMA_Pro` onto an **H1** execution chart.
- Because FRAMA freezes tightly during consolidation ($\alpha \to 0.01$) and catches up rapidly during trend expansion ($\alpha \to 1.0$), the stepped HTF line acts as an adaptive support/resistance shelf for trailing protective stops.

### 6.4. Playbook 4: Heikin Ashi Noise-Filtered Trend Following

- Select `InpSourcePrice = PRICE_HA_MEDIAN` or `PRICE_HA_CLOSE` to compute both box-counting `High`/`Low` ranges and filter inputs on single-pass smoothed Heikin Ashi candles—reducing false slope flips on volatile lower timeframes.

### Risk & Validation Disclaimer

This indicator and its playbooks implement deterministic signal-processing filters only. They do **not** guarantee profitability or risk-free trading. Any strategy incorporating `FRAMA_Pro` must undergo thorough historical backtesting, out-of-sample / walk-forward validation across target symbols and sessions, and strict stop-loss and position-sizing risk controls prior to live deployment. Backtest results do not guarantee future performance.

---

## 7. Indicator Buffer Map & Developer API

### Output Buffer Indexing

All 4 buffers use strict chronological ordering (`ArraySetAsSeries = false`), where `rates_total - 1` is the currently forming bar and `rates_total - 2` is the latest finalized closed bar. Warmup bars contain `EMPTY_VALUE`.

| Buffer Index | Identifier | Buffer Type | Plot Mapping | Description |
| :---: | :--- | :--- | :--- | :--- |
| **0** | `BufferFRAMA` | `INDICATOR_DATA` | Plot `0` (`DRAW_COLOR_LINE`) | FRAMA filtered price line (`_Digits + 2` precision) |
| **1** | `BufferFRAMAColor` | `INDICATOR_COLOR_INDEX` | Plot `0` Color Index | `0.0` = Flat/Mono, `1.0` = Bullish Slope, `2.0` = Bearish Slope |
| **2** | `BufferDimen` | `INDICATOR_DATA` | Plot `1` (`DRAW_NONE`) | Diagnostic Fractal Dimension $D \in [1.0, 2.0]$ (Data Window / EA) |
| **3** | `BufferAlpha` | `INDICATOR_DATA` | Plot `2` (`DRAW_NONE`) | Diagnostic Adaptive Alpha $\alpha \in [0.01, 1.0]$ (Data Window / EA) |

### Expert Advisor / Scanner Integration (`iCustom`)

Note that **`Buffer 1` holds `INDICATOR_COLOR_INDEX`**, while **`Buffer 2` (`D`)** and **`Buffer 3` (`Alpha`)** expose real-time fractal regime diagnostics directly to EAs without affecting chart scaling:

```mql5
//--- Create handle for FRAMA_Pro (v1.10)
int handle = iCustom(_Symbol, _Period, "FRAMA_Pro",
                     PERIOD_CURRENT,        // 1. InpTimeframe
                     FRAMA_EHLERS_CLASSIC,  // 2. InpCalcMode (ENUM_FRAMA_CALC_MODE)
                     16,                    // 3. InpPeriod
                     PRICE_MEDIAN_STD,      // 4. InpSourcePrice (ENUM_APPLIED_PRICE_HA_ALL)
                     FRAMA_COLOR_SLOPE      // 5. InpColorMode (remaining visual inputs use defaults)
                    );

if(handle == INVALID_HANDLE)
  {
   Print("Critical Error: Failed to create FRAMA_Pro handle.");
   return;
  }

//--- Ensure sufficient calculated bars before querying buffers
if(BarsCalculated(handle) < 30)
   return;

double frama_val[], dimen_val[], alpha_val[];
ArraySetAsSeries(frama_val, true);
ArraySetAsSeries(dimen_val, true);
ArraySetAsSeries(alpha_val, true);

//--- Read latest two finalized closed bars (shift 1 and 2)
//--- Buffer 0 = FRAMA, Buffer 2 = Fractal Dimension (D), Buffer 3 = Adaptive Alpha
if(CopyBuffer(handle, 0, 1, 2, frama_val) == 2 &&
   CopyBuffer(handle, 2, 1, 2, dimen_val) == 2 &&
   CopyBuffer(handle, 3, 1, 2, alpha_val) == 2)
  {
   double frama_curr = frama_val[0];
   double frama_prev = frama_val[1];
   double dimen_curr = dimen_val[0];
   double alpha_curr = alpha_val[0];

   if(frama_curr != EMPTY_VALUE && frama_prev != EMPTY_VALUE &&
      dimen_curr != EMPTY_VALUE && alpha_curr != EMPTY_VALUE)
     {
      // Example Signal: Bullish FRAMA slope confirmed by low-fractal regime (D < 1.40)
      if(frama_curr > frama_prev && dimen_curr < 1.40 && alpha_curr > 0.15)
        {
         // Forward validated regime signal to EA execution layer (with Stop Loss & risk checks)
        }
     }
  }
```
