# 02 — Momentum

**Group code:** `02` · **Axis:** subject

**Definition:** indicators whose subject is the **speed and magnitude of price change** — impulse, overbought/oversold pressure, velocity of the move — regardless of the normalisation technique used to express it.

## Definition

A member measures *how fast* price moves, not *where* it goes (`01`) and not *how far it normally travels* (`03`). The value is a momentum reading: bounded (0..100, −100..+100), centred on zero, or standardised in sigma units.

The subject rule outranks the shape of the output. A momentum series that is z-standardised, percentile-ranked or divided by ATR is still momentum → it stays in `02`, and the normalisation is recorded in the **Technique** column.

## Membership criteria

- Subject = price-change velocity, impulse strength, or overbought/oversold pressure.
- Derived from the difference or rate of change of price, or of a price-derived series.
- Consumable as a timing/entry signal or a momentum filter.

## Not in this group

- Direction or trend state → `01_Trend`
- Band/channel geometry and volatility regime → `03_Volatility`
- Volume or traded-value flow (OBV, MFI, VWAP, RVOL) → `04_Volume`
- Coefficients against a benchmark (correlation, beta, alpha, autocorrelation) → `05_Statistics`
- Reference prices → `06_Levels`

## Members

| Indicator | Subject / Role | Technique | Output | Status | Documentation |
| --- | --- | --- | --- | --- | --- |
| `Momentum_ZScore_Pro` | Standardised price-change velocity (momentum z-score) | Rolling mean/StDev of price change, Chan O(1) update, configurable momentum step, optional Synthetic HA source, MTF Fast-Path | Separate window: 7-zone coloured histogram / line (`DRAW_COLOR_HISTOGRAM`), EA buffers | `In development` | Documentation pending |

## Why z-scoring does not reclassify

`Momentum_ZScore_Pro` uses the same statistical machinery as the `05` family (rolling mean, rolling StDev, Chan O(1)). The technique is shared; the subject is not. It measures the standardised velocity of price, therefore `02`. Discoverability is handled by this table and by cross-references in `05_Statistics\INDEX.md` — not by co-locating families in one folder.

## Planned members and subgroups

Subfolders appear at **≥4 members with a common subject** (rule D3).

| Subgroup | Intended members (currently in the legacy root) |
| --- | --- |
| `Momentum_Core` | `RSI_Pro`, `StochasticFast_Pro`, `StochasticSlow_Pro`, `StochRSI_Fast_Pro`, `StochRSI_Slow_Pro`, `CCI_Pro`, `CMO_Pro`, `WPR_Pro`, `TSI_Pro`, `FisherTransform_Pro`, `SMI_Pro`, `DSS_Bressert_Pro`, `UltimateOscillator_Pro`, `MACD_Pro` |
| `Momentum_Standardized` | `Momentum_ZScore_Pro` and future sigma-scaled momentum members |
| `Momentum_Adaptive` | `VIDYA_RSI_Pro`, `VIDYA_Adaptive_RSI_Pro`, `CutlerRSI_Pro`, `Laguerre_RSI_Adaptive_Pro`, `ChaosWeightedRSI_Pro`, `ChaosWeightedStochastic_Pro`, `Stochastic_Adaptive_on_DMI_Pro`, `DMIStochastic_Pro` |
| `Momentum_Composites` | `Stochastic_CMO_Slow_Pro`, `TDI_Pro`, `TDI_CMO_Pro`, `TSI_Combo_Pro`, `*_on_<base>` composites, momentum `_Score` / `Ensemble_*` families |
| `Momentum_Forms` | `RSI_Oscillator`, `RSI_PercentB`, `CCI_Oscillator_Pro`, `CCI_PercentB_Pro`, `CutlerRSI_Oscillator_Pro`, `MACD_Chart_Overlay` |

## Boundary notes

- **`ZScore_Distance_Pro`** (`05`) measures price *deviation* from its own mean — a positional statistic. `Momentum_ZScore_Pro` measures the z-score of price *change*. Same maths, different subject.
- **`Velocity_Pro` / `Velocity_MTF_Pro`** also measure price-change velocity, so by subject they belong to `02`. Open decision: if `Velocity_Pro` is already normalised, it and `Momentum_ZScore_Pro` must not remain two products. Intended split is raw magnitude (bps/bar) vs standardised (±z); merge if they produce the same numbers.
- **`MACD_Chart_Overlay`** renders momentum in the main chart window. Rendering is a display attribute → subject wins, stays in `02`.
- **`MFI_Pro`** is a momentum formula weighted by volume → subject is flow → `04_Volume`.

## Related groups

- `01_Trend` — direction filter paired with a momentum trigger.
- `05_Statistics` — shared rolling engine, used here as a technique only.
- `07_Panels` — momentum panels and score readouts.
