# 03 — Volatility

**Group code:** `03` · **Axis:** subject

**Definition:** indicators whose subject is **price dispersion** — how far price typically travels — expressed as bands, channels, band width or a volatility regime state.

## Definition

A member answers *"what is the normal travel range right now, and where is price inside it?"*. Products are envelope geometry (upper/lower bounds, width, position inside the envelope) or an explicit volatility regime flag. Volatility is measured from price dispersion (StDev, ATR, true range, high-low range, regression residuals) or from a dispersion proxy produced by a smoothing filter.

## Membership criteria

- Subject = variability, range, dispersion, or envelope geometry.
- The product includes bounds (bands, channels, envelopes) or an explicit volatility state.
- Envelopes are calculated from the instrument's own price series only.

## Not in this group

- Direction of the smoothed path → `01_Trend`
- Bounded momentum oscillators → `02_Momentum`
- Volume / traded-value measurements → `04_Volume`
- Levels from calendar periods, structure or a benchmark basket → `06_Levels`
- Statistics against another instrument → `05_Statistics`
- A single line without an envelope (regression line, moving average) → `01_Trend`

## Subgroup labelling policy

The **Subgroup** column is a **logical label only**. The one existing subfolder (`Ehlers\`) predates this policy and is being dissolved (see below); no new subfolder is created until the labels justify it in bulk (rule **D3**, ≥4 members with a common subject).

**`Envelopes` is one subgroup, not two.** The words *bands* (Bollinger-style, MA-centred) and *channel* (trend-anchored, Keltner / Donchian / regression-centred) describe the same product shape: dispersion expressed as geometry around price. The difference is naming convention in the indicator names, not taxonomy.

## Members

| Indicator | Subgroup (planned) | Subject / Role | Technique | Output | Status | Documentation |
| --- | --- | --- | --- | --- | --- | --- |
| `Bollinger_Bands_Pro` | `Envelopes` | Dispersion bands around a moving average | SMA + k·StDev envelope, MTF, EA buffers | Chart: upper / middle / lower bands | `Stable` | `Bollinger_Bands_Pro_Documentation.md` |
| `Bollinger_Bands_PercentB` | `Band_Position` | Position of price inside the bands | %B normalisation of the Bollinger envelope | Separate window: 0..1 (0..100) band position | `Stable` | `Bollinger_Bands_PercentB_Pro_Documentation.md` |
| `KeltnerChannel_Pro` | `Envelopes` | Range envelope based on average true range | EMA + k·ATR envelope | Chart: upper / middle / lower channel | `Stable` | `KeltnerChannel_Pro_Documentation.md` |
| `LinearRegression_Channel_Pro` | `Envelopes` | Dispersion around the regression fit — channel geometry for the most recent N bars | Centered OLS over `InpRegressionPeriod`, bands at ±`InpDeviations` × residual StDev (or unscaled "Maximum" mode), static non-repainting segment, HA source, first 4 inputs kept `iCustom`-compatible | Chart window: `Upper` / `Lower` bands + `Regression` centreline (3 buffers) | `Stable` (v2.00) | `LinearRegression_Channel_Pro_Documentation.md` |
| `Squeeze_Pro` | `Volatility_Regime` | Volatility contraction / expansion regime | Bollinger vs. Keltner width comparison (TTM-style) | Separate window: squeeze state, momentum histogram, dots | `Stable` | `Squeeze_Pro_Documentation.md` |
| `Ehlers\Ehlers_Bands_Pro` | `Envelopes` | Dispersion bands from an Ehlers filter | Ehlers smoother + band offset | Chart: bands | `Stable` | `Ehlers\Ehlers_Bands_Pro_Documentation.md` |
| `Ehlers\Ehlers_Bands_PercentB_Pro` | `Band_Position` | Position inside the Ehlers bands | %B normalisation | Separate window: band position | `Stable` | `Ehlers\Ehlers_Bands_PercentB_Pro_Documentation.md` |
| `Ehlers\Ehlers_Channel_Pro` | `Envelopes` | Adaptive channel geometry | Ehlers channel engine | Chart: channel | `Stable` | `Ehlers\Ehlers_Channel_Pro_Documentation.md` |
| `Ehlers\Ehlers_Channel_PercentC_Pro` | `Band_Position` | Position inside the Ehlers channel | %C normalisation | Separate window: channel position | `Stable` | `Ehlers\Ehlers_Channel_PercentC_Pro_Documentation.md` |
| `Ehlers\Ehlers_Squeeze_Pro` | `Volatility_Regime` | Contraction regime on Ehlers filters | Ehlers-based squeeze detection | Separate window: squeeze state | `Stable` | `Ehlers\Ehlers_Squeeze_Pro_Documentation.md` |
| `Ehlers\Ehlers_Unified_Channel_Pro` | `Envelopes` | Channel + normalised position in one product | Combined Ehlers channel engine | Chart channel + separate-window position | `Stable` | `Ehlers\Ehlers_Unified_Channel_Pro_Documentation.md` |

### Migration note on the `Ehlers\` subfolder

`Ehlers\` is an **author-based** subfolder, which contradicts rule **D4** (author is metadata, not a folder). It is tolerated as a temporary family collection. The target state dissolves it into the subject subgroups: envelopes → `Envelopes`, `*_PercentB` / `*_PercentC` → `Band_Position`, `Ehlers_Squeeze_Pro` → `Volatility_Regime`. The Ehlers filter itself remains a *Technique* entry.

## Planned members and subgroups

Subfolders appear at **≥4 members with a common subject** (rule D3).

| Subgroup | Members on disk | Intended members (legacy root) |
| --- | --- | --- |
| `Envelopes` | `Bollinger_Bands_Pro`, `KeltnerChannel_Pro`, `LinearRegression_Channel_Pro`, `Ehlers_Bands_Pro`, `Ehlers_Channel_Pro`, `Ehlers_Unified_Channel_Pro` | `Donchian_Channel_Pro`, `StandardDeviationChannel` |
| `Band_Position` | `Bollinger_Bands_PercentB`, `Ehlers_Bands_PercentB_Pro`, `Ehlers_Channel_PercentC_Pro` | — |
| `Volatility_Regime` | `Squeeze_Pro`, `Ehlers_Squeeze_Pro` | `ATR_Pro`, `ATR_TrailingStop`, `ATR_TrailingStop_MTF`, `Bollinger_Band_Width_Pro`, `Bollinger_ATR_Oscillator` |
| `Exit_Stops` | — | `Chandelier_Exit_Pro`, `Chandelier_Exit_Oscillator_Pro` |

**`Envelopes` is the first subgroup past the D3 threshold** (6 members on disk, 8 including the planned ones). When subfolders are introduced, this is where the split starts.

## Boundary notes

- **`LinearRegression_Channel_Pro` is not `01_Trend`,** although it contains a regression line: the line anchors the envelope, the product is the channel. The corresponding rule in `01_Trend\INDEX.md`: *a regression line is `01`, a regression channel is `03`.*
- **`LinearRegression_Channel_Pro` is not `05_Statistics`,** although residual StDev is a statistic: no R² or coefficient is exposed as the product, and no second instrument is involved. A future `LinReg_R2_Pro` (fit quality) would be `05`.
- **`LinearRegression_Channel_Pro` is not `06_Levels`:** the bands are recomputed every bar from dispersion, not stored references. The `06` criterion is a level that outlives the bar that created it.
- **`Donchian_Channel_Pro`** is bar-count based (N-bar high/low) → range envelope → `03`. `Previous_Highs_Lows_Pro` is calendar-horizon based → `06`. Same visual language, different subject.
- **`Chandelier_Exit_*`** produce a stop level, but it is a volatility multiple of the range, not a reusable market level → `03`.
- **`StandardDeviationChannel`** is dispersion of the symbol against itself, not a statistical relationship → `03`, not `05`.
- **`Bollinger_Bands_PercentB`** is not a momentum oscillator: it reports where price sits inside the envelope, not how fast it moves → `03`, not `02`.

## Related groups

- `01_Trend` — the trend line that anchors a channel; bands frame the trend.
- `02_Momentum` — squeeze releases are momentum events.
- `06_Levels` — the level-based contrast to dispersion-based geometry.
