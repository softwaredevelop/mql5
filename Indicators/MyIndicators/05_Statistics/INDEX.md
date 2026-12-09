# 05 — Statistics

**Group code:** `05` · **Axis:** subject

**Definition:** indicators whose subject is a **statistical relationship** — the symbol measured against a benchmark/basket, or against its own history — producing a coefficient, a slope or a test statistic rather than a price transform.

## Definition

A member answers *"how is this instrument related?"*: how much of its return a benchmark explains (beta), how much is left over (alpha), how tightly it co-moves (correlation), whether it remembers its own past (autocorrelation). The output is a **statistic with a fixed interpretation range** (ρ ∈ [−1, +1], β dimensionless, α in % or bps, t-stat, R²) that is directly comparable across symbols and time.

This is the only group whose inputs are legitimately **multi-symbol**, which makes it the basis of relative-value, hedging, pairs and factor work.

## Membership criteria

- The output is a coefficient, slope, residual, variance ratio, or test statistic.
- Interpretation is anchored to a reference: a benchmark series, a basket, or the symbol's own lagged series.
- Meaningful without a chart price axis — it is a measurement, not a level.

## Not in this group

- Momentum that merely happens to be z-standardised → `02_Momentum`
- Dispersion around the symbol's own mean, expressed as bands → `03_Volatility`
- The benchmark series itself (USD index, currency strength) → `10_Strength_Indices`
- Panels that display coefficients → `07_Panels`
- Volume-weighted relationships on the same symbol (OBV, VWAP) → `04_Volume`

## Two-tier product convention

| Tier | Pattern | Benchmark | Orientation | Purpose |
| --- | --- | --- | --- | --- |
| Generic | `<Metric>_Pro` | Arbitrary benchmark symbol or mode switch | As supplied by the user | Instrument-agnostic engine, usable on FX, indices, CFDs, stocks |
| FX-specialised | `FX_<Metric>_Pro` | Equal-Weighted G8 USD Index (EURUSD, GBPUSD, AUDUSD, NZDUSD, USDJPY, USDCHF, USDCAD) | Automatic base/quote alignment, so a short EURUSD is treated consistently against a long USD basket | Out-of-the-box FX relative-value measurement, no manual setup |

Both tiers are legitimate, coexisting products: the `FX_` prefix marks a *specialised application*, never a duplicate. Legacy `AlphaBeta_*` implementations in `Quant\` are superseded by this two-tier scheme and are to be archived.

## Members

| Indicator | Subject / Role | Technique | Output | Status | Documentation |
| --- | --- | --- | --- | --- | --- |
| `Correlation_Pro` | Co-movement with a reference symbol | Rolling Pearson, Chan O(1), MTF Fast-Path, universal / FX mode | Separate window: ρ ∈ [−1, +1], colour-zoned | `Stable` | `Correlation_Pro_Documentation.md` |
| `FX_Correlation_Pro` | Co-movement with the EW G8 USD basket | Rolling Pearson vs. EW USD index, automatic base/quote orientation | Separate window: ρ ∈ [−1, +1] | `Stable` | `FX_Correlation_Pro_Documentation.md` |
| `Beta_Pro` | Sensitivity to a reference series | Rolling OLS slope (covariance / variance), Chan O(1), MTF Fast-Path | Separate window: β with reference levels | `Stable` | `Beta_Pro_Documentation.md` |
| `FX_Beta_Pro` | Sensitivity to the EW G8 USD index | Rolling OLS slope vs. EW USD benchmark, orientation alignment, ref-level styles | Separate window: β with colour zones | `Stable` | `FX_Beta_Pro_Documentation.md` |
| `Alpha_Pro` | Excess return not explained by benchmark exposure | Rolling OLS intercept, cumulative % / bps-per-bar / t-stat IR scaling | Separate window: α, 5-zone colour line | `Stable` | `Alpha_Pro_Documentation.md` |
| `FX_Alpha_Pro` | Same, against the EW G8 USD basket | Rolling OLS intercept vs. EW USD benchmark, benchmark + direction modes | Separate window: α, 5-zone colour line | `Stable` | `FX_Alpha_Pro_Documentation.md` |
| `Autocorrelation_Pro` | Memory of the symbol's own return series | Rolling lag-k autocorrelation, Chan O(1), MTF support | Separate window: ρ(k) with zero/±levels | `Stable` | `Autocorrelation_Pro_Documentation.md` |

Common engine pattern: `MyIncludes\*_Calculator.mqh` (Chan O(1) incremental update, warm-up/seed handling, forming-bar rule) plus `DataSync_Tools.mqh` for MTF Fast-Path synchronisation and history-gap / instrument-change guards.

## FX factor model suite

`USD_Index_Pro` (`10`) → `FX_Beta_Pro` → `FX_Alpha_Pro` form one CAPM-style pipeline: the EW USD index is the factor, beta is the exposure, alpha is the residual excess return. The factor source lives in `10` because it *defines* the reference series; the relationships live here. A combined suite note (`FX_Factor_Model_Suite.md`, in `_Docs\`) is planned.

## Planned members and subgroups

Subfolders appear at **≥4 members with a common subject** (rule D3).

| Subgroup | Members |
| --- | --- |
| `Correlation` | `Correlation_Pro`, `FX_Correlation_Pro`, planned `Correlation_Matrix_Pro` |
| `Regression_AlphaBeta` | `Alpha_Pro`, `Beta_Pro`, `FX_Alpha_Pro`, `FX_Beta_Pro` |
| `Memory` | `Autocorrelation_Pro`, `Autocorrelation_MTF_Pro` |
| `Distribution` | Candidates from `Quant\`: `Entropy_Pro`, `Hurst_Exponent_Pro`, `VarianceRatio_Pro`, `VHF_Pro` |
| `Pairs` | `PairsTrading_*` (`Quant\`) — pending triage |

Split rule inside `Correlation`: keep one file with `Mode = Universal | FX` while the FX path produces the same buffer topology. Split into a separate product (e.g. `Correlation_Matrix_Pro`) only when the FX mode needs a different buffer layout.

## Boundary notes

- **`ZScore_Pro` / `ZScore_Anchored` / `ZScore_Distance_Pro`** stay here: subject = price deviation from its own mean, interpreted in sigma.
- **`Momentum_ZScore_Pro`** is `02`: the z-transform is a technique, the subject is velocity.
- **`USD_Index_Pro`** is `10`: it produces the benchmark series, not a relationship to it.
- **`LinReg_R2_Pro`, `VScore_LinReg_*`** measure fit quality → either here (R² as a statistic) or `01` (regression trend), decided per product at migration.
- **`Beta_Alpha_Dashboard_Pro`, `Correlation_Dashboard_Pro`** are `07`: they display these coefficients without computing a new statistic.

## Related groups

- `10_Strength_Indices` — supplies the benchmark/basket series consumed here.
- `07_Panels` — the display layer for these coefficients.
- `02_Momentum` — shares the rolling-statistics engine but measures velocity.
