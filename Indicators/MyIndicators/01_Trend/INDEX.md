# 01 — Trend

**Group code:** `01` · **Axis:** subject

**Definition:** indicators whose subject is the **direction, state or reliability of a trend**, including the smoothed price path that defines it.

## Definition

A member answers *"which way, and how convincingly?"*. Typical products are a smoothed curve, a directional state (up / down / flat), a flip level, or a trend-strength reading whose scale is meaningful only relative to itself.

Trend strength belongs here even when the value is bounded (ADX-like), because the subject is trend quality, not price velocity.

## Membership criteria

- Subject = direction, trend state, trend strength, or the smoothed path itself.
- Usable as a directional filter or a trend-following signal.
- Defined without reference to a second instrument.

## Not in this group

- Bounded oscillators measuring the speed of price change → `02_Momentum`
- Envelopes, bands, range and volatility measures → `03_Volatility`
- Any statistic referenced against a benchmark or basket → `05_Statistics`
- Reference prices and zones → `06_Levels`
- Panels that display several metrics → `07_Panels`

Several trend members are mathematically smoothed oscillators (`ADX`, `TrendQuality`), yet the subject keeps them here. `MACD` is the mirror case: smoothed, but its subject is velocity → `02`.

## Subgroup labelling policy

The **Subgroup** column is a **logical label only**. No subfolder is created yet: every member currently sits flat in `01_Trend\`, while its target subgroup is recorded here so that the future move is mechanical and no indicator has to be re-classified later.

Subfolders are implemented in bulk (rule **D3**, ≥4 members with a common subject), not one by one.

## Members

| Indicator | Subgroup (planned) | Subject / Role | Technique | Output | Status | Documentation |
| --- | --- | --- | --- | --- | --- | --- |
| `FRAMA_Pro` | `Moving_Averages` | Adaptive smoothed price path / trend line | Fractal Adaptive Moving Average (Ehlers) with **dual fractal-dimension engine**: Ehlers box-counting (even period) or Sevcik FDI (`InpCalcMode`); adaptive alpha from D, HA price source, two-pointer MTF Fast-Path | Chart window: `DRAW_COLOR_LINE` (slope-coloured bull / bear / flat); Data Window diagnostics `Fractal Dim (D)` and `Adaptive Alpha` | `In development` | Documentation pending |
| `Gann_HiLo_Pro` | `Trend_Filters` | Trend direction and flip level | Gann Hi-Lo with MA-based flip logic, MTF Fast-Path, `DataSync_Tools` guard | Chart overlay: Hi-Lo trend line + directional state, EA buffers | `Stable` | `Gann_HiLo_Pro_Documentation.md` |

## Planned members per subgroup

Subfolders appear at **≥4 members with a common subject** (rule D3). Intended layout — members below are still in the legacy root unless already listed above:

| Subgroup | Intended members |
| --- | --- |
| `Moving_Averages` | `FRAMA_Pro`, `MovingAverage_Pro`, `_MTF_Pro`, `_Anchored_Pro`, `_Ribbon_Pro`, `ALMA_Pro`, `AMA_Pro`, `HMA_Pro`, `Holt_Pro`, `McGinleyDynamic_Pro`, `VIDYA_Pro`, `VWMA_Pro`, `PascalWMA_Pro`, `SineWMA_Pro`, `SymmetricWMA_Pro`, `FibonacciWMA_Pro` |
| `Trend_Filters` | `Gann_HiLo_Pro`, `Supertrend_Pro`, `Vortex_Pro` |
| `Trend_Strength` | `ADX_Pro`, `ADX_MTF_Pro`, `Aroon_Pro`, `TrendQuality_Pro`, `AMA_TrendActivity_Pro`, `VIDYA_TrendActivity_Pro` |
| `Regression_Trend` | `LinearRegression_Pro`, `LinearRegression_Slope_Pro`, `LinearRegression_Moving_Pro`, `MLRegressionTrend_Pro` |
| `Trend_Composites` | Trend `_Score` and `Ensemble_*` families |

## Boundary notes

- **ADX / TrendQuality / Aroon** look like oscillators but measure trend strength → stay in `01`. Separate-window rendering is a display choice.
- **Supertrend / Gann Hi-Lo** also emit the flip level. That level is a by-product of the trend state → stay in `01`. Only indicators whose primary product is a reusable reference price belong to `06`.
- **Linear regression:** as a trend line → `01`; as a channel → `03`.
- **`MACD`** is smoothed like a trend tool, but its subject is velocity → `02`.

### Adaptive moving averages — same subject, three techniques

`FRAMA`, Kaufman's `AMA`/KAMA and Chande's `VIDYA` all smooth price adaptively; only the adaptivity driver differs. That is a *Technique* distinction, never a reason to split groups:

| Indicator | Adaptivity driver |
| --- | --- |
| `FRAMA_Pro` | Fractal dimension D of the price path (Ehlers box-counting or Sevcik FDI) |
| `AMA_Pro` | Kaufman efficiency ratio (net move / total path) |
| `VIDYA_Pro` | Ratio of short- to long-term volatility |

A fractal dimension is dispersion-like, which makes `03_Volatility` look tempting — but the product is a smoothed path, not a volatility measurement, so the subject rule keeps FRAMA in `01`.

- **No `_Adaptive` suffix** on FRAMA: the name already means adaptive. The suffix is reserved for adaptive variants of a *different* base family (e.g. `Stochastic_Adaptive_*`).
- **Engine modes are inputs, not products:** Ehlers vs. Sevcik is `InpCalcMode`, a single file. Two files would be two products measuring the same thing.
- If a future `FRAMA_Oscillator_Pro` appears (normalised distance of price from FRAMA), the subject becomes displacement, not direction → `02_Momentum`.

## Related groups

- `02_Momentum` — velocity vs. direction.
- `03_Volatility` — the envelope that frames the trend.
- `05_Statistics` — regression slope/beta as a statistic, not a trend line.
