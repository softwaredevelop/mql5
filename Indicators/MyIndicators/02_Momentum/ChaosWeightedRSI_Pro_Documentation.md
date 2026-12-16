# Chaos Weighted RSI Pro (v4.00)

## Institutional Multi-Method Fractal-Adaptive RSI, Modular Signal Smoothing & Non-Repainting Divergence Suite

**Enterprise Apex Edition — Unified Central Fractal Engine (`v2.10`), Zero-Heap & Thread-Safe DSP Engine for MetaTrader 5**

---

## 1. Executive Summary & Architecture Overview

**Chaos Weighted RSI Pro (v4.00)** is an adaptive momentum oscillator for MetaTrader 5 that modulates RSI smoothing speed in real time using the market's local **Fractal Dimension Index (FDI)** via our unified **`Fractal_Engine.mqh (v2.10)`**.

Classical fixed-period RSI responds identically during clean directional impulses and choppy mean-reverting noise, producing frequent false overbought/oversold signals in ranging markets. **Chaos Weighted RSI Pro** measures local market disorder on a normalized $[0.0, 1.0]$ scale—supporting both **Sevcik (1998) Waveform Path Length** and **John Ehlers Dual-Segment Box-Counting**—and dynamically dampens the smoothing factor $\alpha$ whenever fractal chaos rises.

```text
┌───────────────────────────────────────────────────────────────────────────────┐
│               CHAOS WEIGHTED RSI PRO 4-TIER COMPONENT ARCHITECTURE            │
├───────────────────────────────────────────────────────────────────────────────┤
│ 1. Fractal_Engine.mqh (v2.10)            • FDI_SEVCIK_CANONICAL / BROWNIAN    │
│                                          • FDI_EHLERS_CLASSIC (High/Low Box)  │
│                                          • Scale-Aware Chaos Normalization    │
├───────────────────────────────────────────────────────────────────────────────┤
│ 2. ChaosWeightedRSI_Calculator.mqh(v3.00)• Adaptive Alpha Modulation          │
│                                          • Algebraic Zero-Div RSI & 1e-12 Shield│
│                                          • Standard & Single-Pass HA Support  │
├───────────────────────────────────────────────────────────────────────────────┤
│ 3. Divergence_Engine.mqh (v2.01)         • Non-Repainting Closed-Bar Scanner  │
│                                          • Regular & Hidden Regimes           │
│                                          • Neighbor EMPTY_VALUE & Dup Guards  │
├───────────────────────────────────────────────────────────────────────────────┤
│ 4. ChaosWeightedRSI_Pro.mq5 (v4.00)      • Invariant 3-Buffer DRAW_COLOR_LINE │
│                                          • Stack-Embedded Zero-Heap Engines   │
│                                          • Two-Pointer MTF & Instance ID Guard│
└───────────────────────────────────────────────────────────────────────────────┘
```

### Supporting Core Infrastructure

- **`MovingAverage_Engine.mqh` (`v3.60`):** Modular micro-kernel facade powering the optional Signal Line with 9 validated MA algorithms (`SMA`, `EMA`, `SMMA`, `LWMA`, `TMA`, `DEMA`, `TEMA`, `VWMA`, `HMA`).
- **`HeikinAshi_Tools.mqh` (`v3.10`):** Chronological Heikin Ashi candle synthesizer supporting all 7 Standard and 7 Heikin Ashi price sources (`ENUM_APPLIED_PRICE_HA_ALL`), also supplying filtered `High`/`Low` ranges to Ehlers box-counting.
- **`DataSync_Tools.mqh` (`v1.20`):** Asynchronous higher-timeframe readiness verification (`EnsureHTFDataReady`) and timer-driven synchronization daemon (`OnTimerUpdate`).

---

## 2. Mathematical Foundations & Multi-Method Fractal DSP

```text
           RAW PRICE SERIES: Standard (7 Modes) or Heikin Ashi (7 Modes)
                                         │
                  ┌──────────────────────┴──────────────────────┐
                  ▼                                             ▼
    Fractal Engine (Length N = InpDisorderLength)  Bar-to-Bar Delta: Δ = P[i] - P[i-1]
    • Sevcik Path Length (1-D Price)               Gain = max(Δ, 0), Loss = max(-Δ, 0)
    • Ehlers Box-Counting (High/Low, Even N)                    │
                  │                                             │
                  ▼                                             │
     Scale-Aware Chaos Ratio in [0.0, 1.0]                      │
                  │                                             │
                  ▼                                             │
     α_adj = clamp((1/P) · (1 - Chaos)^S, 0.001, 1)             │
                  └──────────────────────┬──────────────────────┘
                                         ▼
                       Adaptive EMA on AvgGain & AvgLoss
                                         │
                                         ▼
                     Algebraic Zero-Division Protected WRSI
                       (100 · AvgGain) / (AvgGain + AvgLoss)
                                         │
                  ┌──────────────────────┴──────────────────────┐
                  ▼                                             ▼
    Invariant DRAW_COLOR_LINE                     Optional 9-Model Signal Line
  (Monochrome or Bull > 50 / Bear <= 50)          (Lazy Volume Routing for VWMA)
```

### 2.1. Multi-Method Fractal Dimension & Scale-Aware Chaos Ratio (`Fractal_Engine.mqh v2.10`)

Over a sliding lookback window of length $N$ (`InpDisorderLength`, equivalent to `InpPeriod` in `FRAMA_Pro`), `CFractalEngine` computes the local Fractal Dimension $D \in [1.0, 2.0]$ using the selected `ENUM_FDI_METHOD`:

1. **Sevcik Waveform Path Length Methods (1-D Applied Price Series `m_price[]`):**
   Projects the applied price window onto the unit square $[0, 1] \times [0, 1]$ and measures Euclidean curve length $L$:
   $$L = \sum_{k=1}^{N-1} \sqrt{\left(\frac{1}{N - 1}\right)^2 + \left(\frac{P_k - P_{k-1}}{P_{\max} - P_{\min}}\right)^2}$$
   - **`FDI_SEVCIK_CANONICAL` (default):** $D = 1.0 + \dfrac{\ln(L)}{\ln(2 \cdot (N - 1))}$ — exact Sevcik (1998) formula preserving 100% legacy parity.
   - **`FDI_SEVCIK_BROWNIAN`:** $D = 1.0 + \dfrac{\ln(L)}{\ln(N - 1)}$ — scale-invariant normalization where Random Walk converges to $D = 1.50$ for any $N$.
   - **`FDI_SEVCIK_RETAIL`:** $D = 1.0 + \dfrac{\ln(L) + \ln(2)}{\ln(2 \cdot (N - 1))}$ — legacy retail approximation.

2. **John Ehlers Dual-Segment Box-Counting (`FDI_EHLERS_CLASSIC`):**
   Splits an even-length window $N_{\text{eff}}$ into two symmetric halves of length $N_{\text{eff}} / 2$ (odd `InpDisorderLength` inputs are automatically rounded up to the next even integer):
   $$N_1 = \frac{\max(H_{\text{recent}}) - \min(L_{\text{recent}})}{N_{\text{eff}} / 2}, \quad N_2 = \frac{\max(H_{\text{prior}}) - \min(L_{\text{prior}})}{N_{\text{eff}} / 2}, \quad N_3 = \frac{\max(H_{\text{full}}) - \min(L_{\text{full}})}{N_{\text{eff}}}$$
   $$D = \max\left(1.0,\; \min\left(2.0,\; \frac{\ln((N_1 + N_2) / N_3)}{\ln(2)}\right)\right)$$
   - **Zero-Copy OHLC Routing:** For Standard price sources, `ChaosWeightedRSI_Calculator` feeds the raw chart `high[]` and `low[]` arrays directly into `CalculateFDIPointHL()` with zero extra array allocations. For Heikin Ashi sources, it uses the single-pass `m_ha_high[]` and `m_ha_low[]` buffers. On flat segments ($N_1, N_2, N_3 \le 10^{-12}$), `m_dimen[]` preserves the prior valid $D$ (`prev_d`).

3. **Scale-Aware Chaos Normalization (`ScaleChaos`):**
   Because `FDI_EHLERS_CLASSIC` and `FDI_SEVCIK_BROWNIAN` span the full $D \in [1.0, 2.0]$ interval (centered near $D \approx 1.50$ at Random Walk), whereas `FDI_SEVCIK_CANONICAL` concentrates Random Walk around $D \approx 1.25 \dots 1.38$, `CFractalEngine` applies method-aware scaling so none of the modes prematurely saturate at `Chaos = 1.0`:
   $$\text{Chaos} = \begin{cases} \text{clamp}(D - 1.0,\; 0.0,\; 1.0), & \text{for } \texttt{FDI\_EHLERS\_CLASSIC}\text{ and }\texttt{FDI\_SEVCIK\_BROWNIAN} \\ \text{clamp}((D - 1.0) \cdot 2.0,\; 0.0,\; 1.0), & \text{for } \texttt{FDI\_SEVCIK\_CANONICAL}\text{ and }\texttt{FDI\_SEVCIK\_RETAIL} \end{cases}$$

### 2.2. Adaptive Smoothing Modulation & ALU Power Pruning

Given base Wilder alpha $\alpha_{\text{base}} = 1 / P$ (`InpRSILength`) and sensitivity exponent $S$ (`InpSensitivity`), the adaptive smoothing rate is:
$$\alpha_{\text{adj}} = \max\left(0.001,\; \min\left(1.0,\; \alpha_{\text{base}} \cdot (1.0 - \text{Chaos})^S\right)\right)$$

- **`InpSensitivity` ($S$) Role:** $S$ acts as a **non-linear damping exponent**, not a linear blend ratio. At $S = 1.0$, damping scales linearly with $(1.0 - \text{Chaos})$; at $S > 1.0$, high-chaos noise is frozen exponentially harder; at $S < 1.0$, damping is softened toward standard RSI speed.
- **ALU Pruning (`ChaosWeightedRSI_Calculator.mqh v3.00`):** Eliminates `MathPow()` calls for $S = 1.0$ and $S = 2.0$, and guards general exponents with $(1.0 - \text{Chaos}) > 1.0 \times 10^{-12}$.

### 2.3. Adaptive EMA & Algebraic RSI Zero-Division Guard

For each bar $i \ge \text{actual\_start}$:
$$\text{AvgGain}_i = \text{AvgGain}_{i-1} + \alpha_{\text{adj}} \cdot (\text{Gain}_i - \text{AvgGain}_{i-1}), \quad\quad \text{AvgLoss}_i = \text{AvgLoss}_{i-1} + \alpha_{\text{adj}} \cdot (\text{Loss}_i - \text{AvgLoss}_{i-1})$$
$$\text{WRSI}_i = \begin{cases} \dfrac{100.0 \cdot \text{AvgGain}_i}{\text{AvgGain}_i + \text{AvgLoss}_i}, & \text{if } \text{AvgGain}_i + \text{AvgLoss}_i > 1.0 \times 10^{-12} \\ 50.0, & \text{otherwise} \end{cases}$$

---

## 3. Mode Matrices & Strict Non-Repainting Divergence Mechanics

### 3.1. Fractal Method, Coloring, Divergence & Signal MA Matrices

#### Fractal Dimension Methods (`ENUM_FDI_METHOD`) & Cross-Suite `FRAMA_Pro` Alignment

| Central Engine Enum (`ENUM_FDI_METHOD`) | Equivalent `FRAMA_Pro` Mode | Input Series | Chaos Scaling Rule | Minimum `InpDisorderLength` |
| :--- | :--- | :--- | :--- | :---: |
| `FDI_SEVCIK_CANONICAL` (`= 1`, default) | `FRAMA_SEVCIK_CANONICAL` | 1-D `Price[]` | `(D - 1.0) * 2.0` | `5` |
| `FDI_SEVCIK_BROWNIAN` (`= 0`) | `FRAMA_SEVCIK_BROWNIAN` | 1-D `Price[]` | `D - 1.0` | `5` |
| `FDI_EHLERS_CLASSIC` (`= 3`) | `FRAMA_EHLERS_CLASSIC` | `High[]` & `Low[]` | `D - 1.0` | `2` (auto-even) |
| `FDI_SEVCIK_RETAIL` (`= 2`) | *(Not exposed in FRAMA)* | 1-D `Price[]` | `(D - 1.0) * 2.0` | `5` |

#### WRSI Coloring Modes (`ENUM_WRSI_COLOR_MODE`)

| Mode | Color Indexes Used | Segment Coloring Rule | Plot–Buffer Layout |
| :--- | :---: | :--- | :--- |
| `WRSI_COLOR_MONOCHROME` | `1` (`InpColorRSI`) | Uniform single color across all bars (`BufferWRSIColor = 0.0`) | Buffers `0` & `1` (`DRAW_COLOR_LINE`) |
| `WRSI_COLOR_BULL_BEAR` | `2` (`InpColorBull`, `InpColorBear`) | `0.0` (Bullish) when `WRSI > 50.0`; `1.0` (Bearish) when `WRSI <= 50.0` | Buffers `0` & `1` (`DRAW_COLOR_LINE`) |

*Architectural Note:* Plot `0` permanently uses `DRAW_COLOR_LINE` so Plot `1` (`Signal Line`) remains strictly locked to Buffer `2` regardless of color mode.

#### Divergence Filter Modes (`ENUM_DIV_FILTER_MODE`)

| Filter Enum | Active Regimes | Use Case |
| :--- | :--- | :--- |
| `DIV_FILTER_REGULAR_ONLY` | Regular Bullish & Regular Bearish | Counter-trend exhaustion & reversal setups |
| `DIV_FILTER_HIDDEN_ONLY` | Hidden Bullish & Hidden Bearish | Pullback entries aligned with macro trend continuation |
| `DIV_FILTER_BOTH` | All 4 Regimes | Comprehensive structural momentum monitoring |

#### Supported Signal MA Algorithms (`ENUM_MA_TYPE`)

| Enum Identifier | Algorithm | Volume Dependency |
| :--- | :--- | :--- |
| `SMA` | Simple Moving Average | None (5-arg array path) |
| `EMA` | Exponential Moving Average | None (5-arg array path) |
| `SMMA` | Smoothed Moving Average | None (5-arg array path) |
| `LWMA` | Linear Weighted Moving Average | None (5-arg array path) |
| `TMA` | Triangular Moving Average | None (5-arg array path) |
| `DEMA` | Double Exponential Moving Average | None (5-arg array path) |
| `TEMA` | Triple Exponential Moving Average | None (5-arg array path) |
| `VWMA` | Volume-Weighted Moving Average | Lazy real/tick volume conversion (6-arg path) |
| `HMA` | Hull Moving Average | None (5-arg array path) |

#### Mathematical Divergence Classification

| Regime | Market Context | Price Structural Action | WRSI Action | Trading Bias |
| :--- | :---: | :---: | :---: | :--- |
| **Regular Bullish** | Reversal | Lower Low: $P_2 < P_1$ | Higher Low: $O_2 > O_1$ | Long (Exhaustion) |
| **Regular Bearish** | Reversal | Higher High: $P_2 > P_1$ | Lower High: $O_2 < O_1$ | Short (Exhaustion) |
| **Hidden Bullish** | Continuation | Higher Low: $P_2 > P_1$ | Lower Low: $O_2 < O_1$ | Long (Trend Pullback) |
| **Hidden Bearish** | Continuation | Lower High: $P_2 < P_1$ | Higher High: $O_2 > O_1$ | Short (Trend Pullback) |

### 3.2. Non-Repainting Pivot Confirmation (`Divergence_Engine.mqh v2.01`)

```text
                  PIVOT FORMATION TIMELINE (Non-Repainting)
  Bar:       p - L        p (Pivot Peak)        p + R (Confirmation Bar)
               │                 │                        │
  WRSI:        ▲                 ▲                        ▲
             Lower             PEAK                     Lower
                                 └────── R Bars ──────────┘
                                      (Right Filter)
```

1. **Closed-Bar Immutability:** `CDivergenceEngine::ProcessBar()` enforces `closed_limit = rates_total - 2` and skips any bar already processed (`current_bar <= m_last_processed_bar`). Forming bars (`rates_total - 1`) are never scanned.
2. **Asymmetric Plateau-Safe Fractal Radius:** Candidate pivots at $p = \text{current\_bar} - R$ require non-`EMPTY_VALUE` neighbors across $L$ (`InpPivotLeftBars`) left bars and $R$ (`InpPivotRightBars`) right bars, using strict left comparison and non-strict right comparison to prevent duplicate plateau triggers.
3. **Distance Bounds:** Consecutive pivots of matching polarity are paired only if $\text{InpMinDistance} \le (p_2 - p_1) \le \text{InpMaxDistance}$.
4. **Zero-Flicker In-Place Rendering:** `DrawDivergenceLine()` updates `OBJ_TREND` lines via `ObjectMove()` across both the WRSI subwindow (`Osc_`) and main chart (`Price_`), invoking `ChartRedraw(0)` only when `drew_any == true`.

---

## 4. Multi-Timeframe (MTF) Fast-Path & Multi-Instance Isolation Protocol

### 4.1. Two-Pointer MTF Fast-Path Engine

Setting `InpTimeframe > Period()` activates the synchronized MTF pipeline (timeframes lower than the current chart period are rejected in `OnInit()` with `INIT_PARAMETERS_INCORRECT`):

1. **Timer-Driven Background Sync:** `OnTimer()` calls `CDataSync::OnTimerUpdate()` every 1 second; transient history gaps return `(prev_calculated > 0) ? prev_calculated : 0`.
2. **Atomic Bulk HTF Sync (`Mode 2A`):** On startup or HTF bar closure, one `CopyRates()` call loads up to `MathMin(htf_bars, 3000)` HTF bars into pre-reserved chronological arrays (`2048` capacity reserve). WRSI, Signal MA, and HTF divergences are evaluated in the HTF domain and projected onto LTF bars in a single $O(N)$ forward sweep without `iBarShift()`.
3. **Incremental HTF Divergence Tracking:** Tracks `g_first_htf_time` so normal HTF bar closures scan only the latest closed bars (`g_htf_count - 2`).
4. **Live-Tick RAM Mocking (`Mode 2B`):** Intra-bar ticks refresh only the forming HTF candle (`CopyRates(..., 0, 1, htf_rate)`) at `live_idx = g_htf_count - 1`, using $O(\log N)$ `ArrayBsearch()` to update the active LTF block.

### 4.2. Multi-Instance Isolation & Subwindow Auto-Location

1. **Deterministic Namespace (`g_prefix`):**
   - `g_prefix`: `CWRSI_<ChartID>_<CalcTimeframe>_<InpRSILength>_<eff_fdi>_<(int)InpFDIMethod>_<InpInstanceID>_`
   - `g_indicator_shortname`: `Chaos Weighted RSI[ [Ehlers|Brownian|Retail]][ HA][ [<TF>]](<RSILen>,<eff_fdi>)[ #<InpInstanceID>]`
   - Including both `(int)InpFDIMethod` and `InpInstanceID` guarantees that parallel comparison windows (for example, `FDI_EHLERS_CLASSIC` vs `FDI_SEVCIK_CANONICAL`) never collide even if `InpInstanceID` is left identical.
2. **Exact Subwindow Resolution (`GetSubwindow()`):** Uses zero-parameter `ChartWindowFind()` first, falling back to `ChartWindowFind(0, g_indicator_shortname)`.

---

## 5. Parameters Reference

### === Timeframe Settings ===

- **`InpTimeframe`** (*default: `PERIOD_CURRENT`*): Calculation timeframe (`PERIOD_CURRENT` or any timeframe `>= Period()`).
- **`InpInstanceID`** (*default: `1`*, *min: `1`*): Unique instance identifier for isolating multiple indicators on one chart.

### === RSI & Chaos Settings ===

- **`InpRSILength`** (*default: `14`*, *min: `2`*): Base Wilder lookback period ($P$) before chaos dampening.
- **`InpFDIMethod`** (*default: `FDI_SEVCIK_CANONICAL`*): Fractal dimension calculation engine (`FDI_SEVCIK_CANONICAL`, `FDI_SEVCIK_BROWNIAN`, `FDI_EHLERS_CLASSIC`, or `FDI_SEVCIK_RETAIL`).
- **`InpDisorderLength`** (*default: `20`*, *min: `2` for Ehlers, `5` for Sevcik*): Lookback window ($N$) for the Fractal Dimension calculation (equivalent to `FRAMA_Pro` `InpPeriod`; auto-rounded to even in Ehlers mode).
- **`InpSensitivity`** (*default: `1.0`*, *must be `> 0.0`*): Non-linear damping exponent ($S$) controlling how strongly chaos slows smoothing.
- **`InpPriceSource`** (*default: `PRICE_CLOSE_STD`*): Applied price source (`ENUM_APPLIED_PRICE_HA_ALL`), supporting 7 Standard and 7 Heikin Ashi prices (`PRICE_HA_CLOSE` through `PRICE_HA_WEIGHTED`).
- **`InpHistoryBars`** (*default: `1000`*, *min: `0`*): Maximum historical bars calculated on initial load (`0` = full chart history). Earlier bars receive `EMPTY_VALUE`.

### === Signal Line Settings & Visuals ===

- **`InpShowSignal`** (*default: `false`*): Toggles visibility and computation of the Signal Line (Plot `1` / Buffer `2`).
- **`InpSignalPeriod`** (*default: `9`*, *min: `1`*): Smoothing period for the Signal MA.
- **`InpSignalType`** (*default: `EMA`*): Signal MA algorithm (`SMA`, `EMA`, `SMMA`, `LWMA`, `TMA`, `DEMA`, `TEMA`, `VWMA`, `HMA`).
- **`InpColorSignal`** (*default: `clrMagenta`*): Signal line color.
- **`InpStyleSignal`** (*default: `STYLE_SOLID`*): Signal line style.
- **`InpWidthSignal`** (*default: `2`*): Signal line thickness.

### === Divergence Engine Settings ===

- **`InpEnableDivergence`** (*default: `true`*): Master toggle for the closed-bar divergence scanner.
- **`InpDivMode`** (*default: `DIV_FILTER_BOTH`*): Regime filter (`DIV_FILTER_REGULAR_ONLY`, `DIV_FILTER_HIDDEN_ONLY`, `DIV_FILTER_BOTH`).
- **`InpPivotLeftBars`** (*default: `5`*, *min: `1`*): Left confirmation bars ($L$) required for an oscillator pivot.
- **`InpPivotRightBars`** (*default: `3`*, *min: `1`*): Right confirmation bars ($R$) required before non-repainting registration.
- **`InpMinDistance`** (*default: `5`*, *min: `2`*): Minimum bar separation between paired pivots.
- **`InpMaxDistance`** (*default: `120`*, *must be `> InpMinDistance`*): Maximum bar separation between paired pivots.
- **`InpDrawSubwindowLines`** (*default: `true`*): Draws divergence trendlines across WRSI pivots in the indicator subwindow.
- **`InpDrawMainChartLines`** (*default: `true`*): Draws corresponding divergence trendlines across price `High`/`Low` pivots on the main chart.

### === Divergence Visual Settings ===

- **`InpColorRegBull`** (*default: `clrMediumSeaGreen`*): Regular Bullish divergence line color.
- **`InpColorRegBear`** (*default: `clrCrimson`*): Regular Bearish divergence line color.
- **`InpColorHidBull`** (*default: `clrDodgerBlue`*): Hidden Bullish divergence line color.
- **`InpColorHidBear`** (*default: `clrOrangeRed`*): Hidden Bearish divergence line color.
- **`InpDivLineWidth`** (*default: `1`*): Divergence trendline thickness.
- **`InpDivLineStyle`** (*default: `STYLE_DOT`*): Divergence trendline style.

### === Visual Settings (Core WRSI Line) ===

- **`InpColorMode`** (*default: `WRSI_COLOR_MONOCHROME`*): Line coloring mode (`WRSI_COLOR_MONOCHROME` or `WRSI_COLOR_BULL_BEAR`).
- **`InpColorRSI`** (*default: `clrDodgerBlue`*): Monochrome line color.
- **`InpColorBull`** (*default: `clrMediumSeaGreen`*): Bullish line color (`WRSI > 50.0`).
- **`InpColorBear`** (*default: `clrCrimson`*): Bearish line color (`WRSI <= 50.0`).
- **`InpStyleRSI`** (*default: `STYLE_SOLID`*): WRSI line style.
- **`InpWidthRSI`** (*default: `2`*): WRSI line thickness.

---

## 6. Quantitative Trading Playbooks

```text
┌────────────────────────────────────────────────────────────────────────┐
│                CHAOS WEIGHTED RSI PRO TRADING PLAYBOOKS                │
├────────────────────────────────────────────────────────────────────────┤
│ 1. Chop-Immune Regime Filter:   Dampened WRSI resists 50-cross whipsaws│
│                                 during high-FDI range compressions.    │
│ 2. Cross-Suite FRAMA Sync:      Match InpFDIMethod & InpDisorderLength │
│                                 with FRAMA_Pro for unified regime logic│
│ 3. Structural Divergences:      Use Regular (exhaustion) at 70/30 or   │
│                                 Hidden (continuation) on trend pullbacks.│
│ 4. MTF Macro Regime Gating:     Filter LTF setups using HTF WRSI > 50  │
│                                 (Bullish) or HTF WRSI <= 50 (Bearish). │
└────────────────────────────────────────────────────────────────────────┘
```

### 6.1. Playbook 1: Chop-Resistant Trend Persistence

- **Behavior:** During high-chaos sideways chop, $(1 - \text{Chaos})^S$ shrinks $\alpha_{\text{adj}}$, keeping WRSI muted near equilibrium and avoiding premature `70`/`30` extremes. Once a clean impulse begins, fractal dimension falls toward `1.0`, $\alpha_{\text{adj}}$ expands back toward `1/P`, and WRSI breaks decisively across `50.0` (highlighted visually in `WRSI_COLOR_BULL_BEAR` mode).

### 6.2. Playbook 2: Cross-Suite Synchronization with `FRAMA_Pro`

- Pair `ChaosWeightedRSI_Pro` (`InpFDIMethod = FDI_EHLERS_CLASSIC`, `InpDisorderLength = 20`) with `FRAMA_Pro` (`InpCalcMode = FRAMA_EHLERS_CLASSIC`, `InpPeriod = 20`) — or pair both under `Sevcik Brownian` / `Sevcik Canonical`.
- Enter momentum signals (`WRSI` crossing `Signal Line` or `50.0`) only when `FRAMA_Pro` confirms matching trend slope (`Bull`/`Bear`) and low fractal dimension (`D < 1.45`).

### 6.3. Playbook 3: Non-Repainting Dual-Chart Divergences

- **Reversal (`DIV_FILTER_REGULAR_ONLY` or `BOTH`):** Wait for bar $p + \text{InpPivotRightBars}$ to close and paint a Regular Bullish or Bearish trendline on both the WRSI subwindow and main price chart; confirm entry with a Signal Line cross.
- **Continuation (`DIV_FILTER_HIDDEN_ONLY` or `BOTH`):** Use Hidden Divergences with higher `InpPivotLeftBars` / `InpPivotRightBars` values (e.g., `10–20`) to time trend-resumption pullbacks.

### 6.4. Playbook 4: Multi-Timeframe Macro Bias Filter

- Attach an **H1 `ChaosWeightedRSI_Pro`** (`InpTimeframe = PERIOD_H1`, `InpInstanceID = 2`) to an **M5/M15** execution chart.
- Permit long trades only while $\text{BufferWRSI}_{\text{H1}} > 50.0$, and short trades only while $\text{BufferWRSI}_{\text{H1}} \le 50.0$.

### Risk & Validation Disclaimer

This indicator and the accompanying playbooks implement deterministic signal-processing and geometric calculations only. They do **not** guarantee profitability or risk-free trading. Every trading strategy derived from `ChaosWeightedRSI_Pro` requires thorough historical backtesting, walk-forward / out-of-sample validation across target symbols and sessions, and strict stop-loss and position-sizing risk controls prior to live capital deployment. Backtest results do not guarantee future performance.

---

## 7. Indicator Buffer Map, Chart Object Namespace & Developer API

### Output Buffer Indexing

All buffers use chronological ordering (`ArraySetAsSeries = false`), with the currently forming bar at `rates_total - 1` and the latest closed bar at `rates_total - 2`.

| Buffer Index | Identifier | Buffer Type | Plot Mapping | Description |
| :---: | :--- | :--- | :--- | :--- |
| **0** | `BufferWRSI` | `INDICATOR_DATA` | Plot `0` (`DRAW_COLOR_LINE`) | Chaos-Weighted RSI value (`0.0` to `100.0`, or `EMPTY_VALUE`) |
| **1** | `BufferWRSIColor` | `INDICATOR_COLOR_INDEX` | Plot `0` Color Index | `0.0` = Monochrome / Bullish (`> 50.0`), `1.0` = Bearish (`<= 50.0`) |
| **2** | `BufferSignal` | `INDICATOR_DATA` | Plot `1` (`DRAW_LINE` / `DRAW_NONE`) | Optional Signal MA (`EMPTY_VALUE` when `InpShowSignal == false`) |

### Chart Object Namespace (`g_prefix`)

- **Prefix Format:** `CWRSI_<ChartID>_<CalcTimeframe>_<InpRSILength>_<eff_fdi>_<(int)InpFDIMethod>_<InpInstanceID>_`
- **Subwindow Lines:** `<g_prefix>Osc_<RegBull|RegBear|HidBull|HidBear>_<PivotUnixTime>`
- **Main Chart Lines:** `<g_prefix>Price_<RegBull|RegBear|HidBull|HidBear>_<PivotUnixTime>`

### Expert Advisor / Scanner Integration (`iCustom`)

Note that **`InpFDIMethod` is the 4th input parameter** (between `InpRSILength` and `InpDisorderLength`), and **`Buffer 1` is reserved for `INDICATOR_COLOR_INDEX`**, so EAs query **`Buffer 0`** (`WRSI`) and **`Buffer 2`** (`Signal`):

```mql5
//--- Create handle for ChaosWeightedRSI_Pro (v4.00)
int handle = iCustom(_Symbol, _Period, "ChaosWeightedRSI_Pro",
                     PERIOD_CURRENT,        // 1.  InpTimeframe
                     1,                     // 2.  InpInstanceID
                     14,                    // 3.  InpRSILength
                     FDI_SEVCIK_CANONICAL,  // 4.  InpFDIMethod (ENUM_FDI_METHOD)
                     20,                    // 5.  InpDisorderLength
                     1.0,                   // 6.  InpSensitivity
                     PRICE_CLOSE_STD,       // 7.  InpPriceSource
                     1000,                  // 8.  InpHistoryBars
                     true,                  // 9.  InpShowSignal (must be true to populate Buffer 2)
                     9,                     // 10. InpSignalPeriod
                     EMA                    // 11. InpSignalType (ENUM_MA_TYPE)
                     // Remaining divergence & visual inputs use defaults
                    );

if(handle == INVALID_HANDLE)
  {
   Print("Critical Error: Failed to create ChaosWeightedRSI_Pro handle.");
   return;
  }

//--- Ensure sufficient calculated bars before querying buffers
if(BarsCalculated(handle) < 50)
   return;

double wrsi_val[], signal_val[];
ArraySetAsSeries(wrsi_val,   true);
ArraySetAsSeries(signal_val, true);

//--- Read latest two finalized closed bars (shift 1 and 2) from Buffer 0 (WRSI) and Buffer 2 (Signal)
if(CopyBuffer(handle, 0, 1, 2, wrsi_val)   == 2 &&
   CopyBuffer(handle, 2, 1, 2, signal_val) == 2)
  {
   double wrsi_curr = wrsi_val[0];
   double wrsi_prev = wrsi_val[1];
   double sig_curr  = signal_val[0];
   double sig_prev  = signal_val[1];

   if(wrsi_curr != EMPTY_VALUE && wrsi_prev != EMPTY_VALUE &&
      sig_curr  != EMPTY_VALUE && sig_prev  != EMPTY_VALUE)
     {
      // Example Signal: Closed-bar bullish crossover above 50.0 regime filter
      if(wrsi_prev <= sig_prev && wrsi_curr > sig_curr && wrsi_curr > 50.0)
        {
         // Forward validated signal to EA execution module (with Stop Loss & risk checks)
        }
     }
  }
```
