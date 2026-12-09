# 03 — Volatility

**Group code:** `03` · **Axis:** subject

**Definition:** indicators whose subject is **price dispersion** — how far price typically travels — expressed as bands, channels, band width or a volatility regime state.

## Definition

A member answers *"what is the normal travel range right now, and where is price inside it?"*. Products are envelope geometry (upper/lower bounds, width, position inside the envelope) or an explicit volatility regime flag. Volatility is measured from price dispersion (StDev, ATR, true range, high-low range) or from a dispersion proxy produced by a smoothing filter.

## Membership criteria

- Subject = variability, range, dispersion, or band/channel geometry.
- The product includes bounds (bands, channels, envelopes) or an explicit volatility state.
- Bands are calculated from the instrument's own price series only.

## Not in this group

- Direction of the smoothed path → `01_Trend`
- Bounded momentum oscillators → `02_Momentum`
- Volume / traded-value measurements → `04_Volume`
- Levels from calendar periods, structure or a benchmark basket → `06_Levels`
- Statistics against another instrument → `05_Statistics`

## Members

| Indicator | Subject / Role | Technique | Output | Status | Documentation |
| --- | --- | --- | --- | --- | --- |
| `Bollinger_Bands_Pro` | Dispersion bands around a moving average | SMA + k·StDev envelope, MTF, EA buffers | Chart: upper / middle / lower bands | `Stable` | `Bollinger_Bands_Pro_Documentation.md` |
| `Bollinger_Bands_PercentB` | Position of price inside the bands | %B normalisation of the Bollinger envelope | Separate window: 0..1 (0..100) band position | `Stable` | `Bollinger_Bands_PercentB_Pro_Documentation.md` |
| `KeltnerChannel_Pro` | Range envelope based on average true range | EMA + k·ATR envelope | Chart: upper / middle / lower channel | `Stable` | `KeltnerChannel_Pro_Documentation.md` |
| `Squeeze_Pro` | Volatility contraction / expansion regime | Bollinger vs. Keltner width comparison (TTM-style) | Separate window: squeeze state, momentum histogram, dots | `Stable` | `Squeeze_Pro_Documentation.md` |
| `Ehlers\Ehlers_Bands_Pro` | Dispersion bands built from an Ehlers filter | Ehlers smoother + band offset | Chart: bands | `Stable` | `Ehlers\Ehlers_Bands_Pro_Documentation.md` |
| `Ehlers\Ehlers_Bands_PercentB_Pro` | Position inside the Ehlers bands | %B normalisation of the Ehlers envelope | Separate window: band position | `Stable` | `Ehlers\Ehlers_Bands_PercentB_Pro_Documentation.md` |
| `Ehlers\Ehlers_Channel_Pro` | Adaptive channel geometry | Ehlers channel engine | Chart: channel | `Stable` | `Ehlers\Ehlers_Channel_Pro_Documentation.md` |
| `Ehlers\Ehlers_Channel_PercentC_Pro` | Position inside the Ehlers channel | %C normalisation | Separate window: channel position | `Stable` | `Ehlers\Ehlers_Channel_PercentC_Pro_Documentation.md` |
| `Ehlers\Ehlers_Squeeze_Pro` | Contraction regime on Ehlers filters | Ehlers-based squeeze detection | Separate window: squeeze state | `Stable` | `Ehlers\Ehlers_Squeeze_Pro_Documentation.md` |
| `Ehlers\Ehlers_Unified_Channel_Pro` | Unified channel + position in one product | Combined Ehlers channel engine with normalised position | Chart channel + separate-window position | `Stable` | `Ehlers\Ehlers_Unified_Channel_Pro_Documentation.md` |

### Migration note on the `Ehlers\` subfolder

`Ehlers\` is an **author-based** subfolder, which contradicts rule **D4** (author is metadata, not a folder). It is tolerated as a temporary family collection. The target state dissolves it into subject subgroups: bands and channels → `Channels`, `*_PercentB` / `*_PercentC` → `Band_Position`, `Ehlers_Squeeze_Pro` → `Volatility_Regime`. The Ehlers filter itself remains a *Technique* entry.

## Planned members and subgroups

Subfolders appear at **≥4 members with a common subject** (rule D3).

| Subgroup | Intended members (currently in the legacy root) |
| --- | --- |
| `Channels` | `Donchian_Channel_Pro`, `KeltnerChannel_Pro`, `StandardDeviationChannel`, `LinearRegression_Channel_Pro`, Ehlers band/channel members |
| `Volatility_Regime` | `ATR_Pro`, `ATR_TrailingStop`, `ATR_TrailingStop_MTF`, `Squeeze_Pro`, `Bollinger_Band_Width_Pro`, `Bollinger_ATR_Oscillator`, `Ehlers_Squeeze_Pro` |
| `Exit_Stops` | `Chandelier_Exit_Pro`, `Chandelier_Exit_Oscillator_Pro` |
| `Band_Position` | `Bollinger_Bands_PercentB`, `Ehlers_Bands_PercentB_Pro`, `Ehlers_Channel_PercentC_Pro` |

## Boundary notes

- **`Donchian_Channel_Pro`** is bar-count based (N-bar high/low) → range channel → `03`. `Previous_Highs_Lows_Pro` is calendar-horizon based → `06`. Same visual language, different subject.
- **`Chandelier_Exit_*`** produce a stop level, but it is a volatility multiple of the range, not a reusable market level → `03`.
- **`LinearRegression_*`:** trend line → `01`; channel → `03`.
- **`StandardDeviationChannel`** is dispersion of the symbol against itself, not a statistical relationship → `03`, not `05`.

## Related groups

- `01_Trend` — bands frame the trend.
- `02_Momentum` — squeeze releases are momentum events.
- `06_Levels` — the level-based contrast to dispersion-based geometry.
