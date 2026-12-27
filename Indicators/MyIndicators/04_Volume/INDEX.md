# 04 — Volume

**Group code:** `04` · **Axis:** subject

**Definition:** indicators whose subject is **who is behind the move** — traded volume, traded value, or the distribution of volume across price — rather than the price path itself.

## Definition

A member weights price by participation. The product is one of three shapes:

- a **flow series** (cumulative or per-bar accumulation/distribution),
- a **volume-relative value** (relative volume, volume-weighted momentum), or
- a **volume-at-price structure** (profile, cluster, value area).

Volume type matters: tick volume and real volume are not interchangeable, which makes this the most **broker-dependent** group in the library. Every member must expose and document its volume routing.

## Membership criteria

- Volume or traded value is the input, or the weight, of the calculation.
- Interpretation changes materially when volume is removed from the formula.
- Output is a flow series, a volume ratio, a volume classification, or a volume-at-price structure.

## Not in this group

- Momentum formulas that merely accept volume as an option → `02_Momentum` (subject is still price velocity)
- Dispersion bands around a value-weighted price, where the bands are the primary product → `03_Volatility`
- VWAP used as a **historical reference level** → `06_Levels` (`VWAP_History_Levels`)
- Liquidity areas embedded in a structure overlay → `06_Levels`
- A chart-window rendering of a volume subject → still `04` (rendering is a display attribute, not a category)

## Subgroup labelling policy

The **Subgroup** column is a **logical label only**. No subfolder is created yet: every member sits flat in `04_Volume\`, and subfolders are introduced in bulk once a subgroup reaches the D3 threshold (≥4 members with a common subject).

## Members

| Indicator | Subgroup (planned) | Subject / Role | Technique | Output | Status | Documentation |
| --- | --- | --- | --- | --- | --- | --- |
| `BetterVolume_Pro` | `Volume_Interpretation` | Bar-level volume classification (Climax Up / Climax Down / Churn / Climax Churn / Low Volume) | Volume and range compared against their own lookback averages; strong/weak grading with a shorter second window; volume source routing (`Real` / `Tick` / auto-detect with fallback); Standard or Heikin-Ashi candles; MTF Fast-Path | Separate window: `DRAW_COLOR_HISTOGRAM` volume bars coloured by class + subwindow legend dashboard; EA/Data Window buffers: `Classification (0-5)`, `Grade (0/1/2)`, `Volume x Range`, `Volume / Range` | `Stable` (v1.01) | `BetterVolume_Pro_Documentation.md` |
| `ClustersVolumeProfile_Pro` | `Profile` | Volume distribution across price (clusters, POC, value area) | Volume-weighted **K-Means** regime segmentation over a lookback, per-cluster volume profile rows, in-place GUI updates, HA price routing, MTF Fast-Path | Chart window: cluster volume profiles with per-cluster palette and POC lines, optional price dots; hidden EA/Data Window buffers `Active Cluster ID` and `Active Cluster POC` | `Stable` (v3.01) | `ClustersVolumeProfile_Pro_Documentation.md` |

## Volume type routing (group-level requirement)

Both members resolve the volume source explicitly. `BetterVolume_Pro` exposes `BV_VOL_AUTO | BV_VOL_TICK | BV_VOL_REAL` (with a mute/alert guard when real volume is unavailable); `ClustersVolumeProfile_Pro` inherits the same broker constraint. New members must document the same choice — a classifier tuned on tick volume behaves differently on an exchange feed.

## Planned members and subgroups

Subfolders appear at **≥4 members with a common subject** (rule D3).

| Subgroup | Members on disk | Intended members (legacy root / `Quant\`) |
| --- | --- | --- |
| `Cumulative_Flow` | — | `OBV_Pro`, `AD_Pro`, `CHO_Pro`, `WeisWave_CumulativeDelta_Pro` |
| `Volume_Ratio` | — | `RVOL_Pro`, `VolumePressure_Pro`, `MFI_Pro` |
| `Volume_Interpretation` | `BetterVolume_Pro` | — |
| `Profile` | `ClustersVolumeProfile_Pro` | `Absorption_Pro`, planned `Liquidity_Profile_Pro` |
| `VWAP` | — | `VWAP_Pro`, `VWAP_MTF_Pro`, `Rolling_VWAP_Pro`, `VWAP_Bands_Pro`, `VWAP_Levels_Pro` |

## Boundary notes

- **`BetterVolume_Pro` is not `03_Volatility`,** although bar range is part of its formula. Range only weights the volume classification; there is no envelope, no bandwidth, no dispersion regime. Technique, not subject.
- **`BetterVolume_Pro` is not `08_Overlays`,** even if it colours price bars in some visual modes: the subject is volume, so rendering stays a display attribute — the same logic that keeps `MACD_Chart_Overlay` in `02_Momentum`.
- **`ClustersVolumeProfile_Pro` is not `05_Statistics`,** although K-Means is a statistical method: the subject is *where volume sits in price*, not a relationship between instruments. K-Means is the technique.
- **`Volume_Ratio` vs `Volume_Interpretation`:** a ratio returns a continuous value (how much versus average), a classifier returns a discrete state (what kind of bar). Same input, different product — do not merge them.
- **`MFI_Pro`** uses a momentum formula, but volume is the weight → subject is flow → `04`, not `02`.
- **`VWAP_History_Levels`** is the volume-weighted price used as a reusable reference price across sessions → `06_Levels`.
- **`VWAP_Bands_Pro`** is dual-natured (value-weighted price + dispersion bands). Keep in `04` as a composite and cross-reference `03`.
- The "Percentile Liquidity Areas" embedded in `Previous_Highs_Lows_Pro` (`06`) move here only if a dedicated liquidity product is created.

## Related groups

- `06_Levels` — VWAP and session levels as context.
- `02_Momentum` — volume-weighted momentum variants.
- `03_Volatility` — band geometry around value-weighted price.
- `07_Panels` — volume dashboards and legend/aggregate displays.
