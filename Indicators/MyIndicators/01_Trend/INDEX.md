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

## Members

| Indicator | Subject / Role | Technique | Output | Status | Documentation |
| --- | --- | --- | --- | --- | --- |
| `Gann_HiLo_Pro` | Trend direction and flip level | Gann Hi-Lo with MA-based flip logic, MTF Fast-Path, `DataSync_Tools` guard | Chart overlay: Hi-Lo trend line + directional state, EA buffers | `Stable` | `Gann_HiLo_Pro_Documentation.md` |

## Planned members and subgroups

Subfolders appear at **≥4 members with a common subject** (rule D3). Intended layout:

| Subgroup | Intended members (currently in the legacy root) |
| --- | --- |
| `Moving_Averages` | `MovingAverage_Pro`, `_MTF_Pro`, `_Anchored_Pro`, `_Ribbon_Pro`, `ALMA_Pro`, `AMA_Pro`, `HMA_Pro`, `Holt_Pro`, `McGinleyDynamic_Pro`, `VIDYA_Pro`, `VWMA_Pro`, `PascalWMA_Pro`, `SineWMA_Pro`, `SymmetricWMA_Pro`, `FibonacciWMA_Pro` |
| `Trend_Filters` | `Supertrend_Pro`, `Gann_HiLo_Pro`, `Vortex_Pro` |
| `Trend_Strength` | `ADX_Pro`, `ADX_MTF_Pro`, `Aroon_Pro`, `TrendQuality_Pro`, `AMA_TrendActivity_Pro`, `VIDYA_TrendActivity_Pro` |
| `Regression_Trend` | `LinearRegression_Pro`, `LinearRegression_Slope_Pro`, `LinearRegression_Moving_Pro`, `MLRegressionTrend_Pro` |
| `Trend_Composites` | Trend `_Score` and `Ensemble_*` families |

## Boundary notes

- **ADX / TrendQuality / Aroon** look like oscillators but measure trend strength → stay in `01`. Separate-window rendering is a display choice.
- **Supertrend / Gann Hi-Lo** also emit the flip level. That level is a by-product of the trend state → stay in `01`. Only indicators whose primary product is a reusable reference price belong to `06`.
- **Linear regression:** as a trend line → `01`; as a channel → `03`.
- **`MACD`** is smoothed like a trend tool, but its subject is velocity → `02`.

## Related groups

- `02_Momentum` — velocity vs. direction.
- `03_Volatility` — the envelope that frames the trend.
- `05_Statistics` — regression slope/beta as a statistic, not a trend line.
