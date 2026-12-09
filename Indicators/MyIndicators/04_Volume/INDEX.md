# 04 — Volume

**Group code:** `04` · **Axis:** subject

**Definition:** indicators whose subject is **who is behind the move** — traded volume, traded value, or volume-weighted price — rather than the price path itself.

## Definition

A member weights price by participation. The product is either a cumulative flow series (accumulation/distribution), a volume-relative measure (relative volume, on-balance volume), or a value-weighted price series (session VWAP, rolling VWAP, VWAP with dispersion bands).

Tick volume and real volume both qualify, which makes the group broker-dependent: documentation must state which volume type is used.

## Membership criteria

- Volume or traded value is the input or the weight of the calculation.
- Interpretation changes materially when volume is removed from the formula.
- Output is a flow series, a volume ratio, or a volume-weighted price.

## Not in this group

- Momentum formulas that merely accept volume as an option → `02_Momentum` (subject is still price velocity)
- VWAP used as a **historical reference level** → `06_Levels` (`VWAP_History_Levels`)
- Liquidity areas embedded in a structure overlay → `06_Levels`
- Dispersion bands around a value-weighted price, where the bands are the primary product → borderline; keep in `04` and tag as a composite overlay

## Members

**No member migrated yet.** The group is defined ahead of its first member so that new volume indicators land in the right place from day one.

First candidates in the legacy root: `OBV_Pro`, `AD_Pro`, `CHO_Pro`, `MFI_Pro`, `RVOL_Pro`, `VWAP_Pro`, `VWAP_MTF_Pro`, `Rolling_VWAP_Pro`, `VWAP_Bands_Pro`, `VWAP_Levels_Pro`. In `Quant\`: `VolumePressure_Pro`, `WeisWave_*`, `ClustersVolumeProfile_Pro`, `Absorption_Pro`.

## Planned members and subgroups

Subfolders appear at **≥4 members with a common subject** (rule D3).

| Subgroup | Intended members |
| --- | --- |
| `Cumulative_Flow` | `OBV_Pro`, `AD_Pro`, `CHO_Pro`, `WeisWave_CumulativeDelta_Pro` |
| `Volume_Ratio` | `RVOL_Pro`, `VolumePressure_Pro`, `MFI_Pro` |
| `VWAP` | `VWAP_Pro`, `VWAP_MTF_Pro`, `Rolling_VWAP_Pro`, `VWAP_Bands_Pro`, `VWAP_Levels_Pro` |
| `Profile` | `ClustersVolumeProfile_Pro`, `Absorption_Pro`, planned `Liquidity_Profile_Pro` |

## Boundary notes

- **`MFI_Pro`** uses a momentum formula, but volume is the weight → subject is flow → `04`.
- **`VWAP_History_Levels`** is the volume-weighted price used as a reusable reference price across sessions → `06`, not `04`.
- **`VWAP_Bands_Pro`** is dual-natured (value-weighted price + dispersion bands). Keep in `04` as a composite and cross-reference `03`.
- The "Percentile Liquidity Areas" currently embedded in `Previous_Highs_Lows_Pro` (`06`) move here only if a dedicated liquidity product is created.

## Related groups

- `06_Levels` — VWAP and session levels as context.
- `02_Momentum` — volume-weighted momentum variants.
- `03_Volatility` — band geometry around value-weighted price.
