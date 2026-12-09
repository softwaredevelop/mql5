# 10 — Strength Indices

**Group code:** `10` · **Axis:** subject

**Definition:** indicators whose subject is **cross-sectional strength** — a synthetic index or strength series computed from a basket of instruments, used as the reference that other measurements are taken against.

## Definition

A member does not measure the chart symbol. It builds a **new series** out of a basket: the equal-weighted strength of one currency across its pairs, the strength of the dollar against the majors, the relative strength of global markets. The output is an index value that can be plotted on its own and, more importantly, consumed as a benchmark by other groups.

The distinguishing question: *"is the subject the relationship to a reference (→ `05`), or is it the reference itself (→ `10`)?"*

## Membership criteria

- The series is built from **≥2 instruments** (a basket), not from the chart symbol alone.
- The output is an index or strength value with its own scale, not a coefficient.
- It is intended to be used as a benchmark, comparison base or relative-strength factor.

## Not in this group

- The relationship of the chart symbol to a reference (correlation, beta, alpha) → `05_Statistics`
- Reference *prices* of one instrument (previous highs, pivots, sessions) → `06_Levels`
- A currency pair plotted as a normal price series → not a strength index at all
- Panels that display strength across instruments → `07_Panels`

## Members

| Indicator | Subject / Role | Technique | Output | Status | Documentation |
| --- | --- | --- | --- | --- | --- |
| `USD_Index_Pro` | Equal-Weighted G8 USD Index — the FX benchmark series | EW basket of EURUSD, GBPUSD, AUDUSD, NZDUSD, USDJPY, USDCHF, USDCAD with prefix/suffix handling, `DataSync_Tools` synchronisation; removes the DXY EUR-overweight bias | Separate window: USD index value; EA buffers | `Stable` | `USD_Index_Pro_Documentation.md` |

## Planned members and subgroups

Subfolders appear at **≥4 members with a common subject** (rule D3).

| Subgroup | Intended members (legacy root) |
| --- | --- |
| `Currency_Strength` | `USD_Index_Pro`, `Currency_Strength_Pro`, `Global_Market_Strength_Pro` |

## Boundary notes

- **`USD_Index_Pro`** was originally placed in `06_Levels`. It moved here because an index value series is not a price level: the `06` "does not belong" list would otherwise have to make an exception for its own member.
- **`Currency_Strength_Pro`** computes per-currency strength across the pairs of the chart symbol's currency — cross-sectional by construction → `10`, not `06` and not `05`.
- **`Global_Market_Strength_Pro`** aggregates several markets (indices, commodities) into one strength reading → `10`.
- A **relative-strength indicator of a single symbol versus an index** is a relationship → `05`, not `10`.
- The strength *dashboards* (e.g. a currency-strength matrix panel) are `07`; the series they display live here.

## Factor-model role

`USD_Index_Pro` is the factor input of the FX suite: `USD_Index_Pro` (`10`) → `FX_Beta_Pro` (`05`) → `FX_Alpha_Pro` (`05`). That is why this group is referenced by `05_Statistics\INDEX.md` under "FX factor model suite".

## Related groups

- `05_Statistics` — the primary consumer: correlation, beta and alpha are measured against the series produced here.
- `06_Levels` — price levels of a single instrument (a different kind of reference).
- `07_Panels` — strength matrices and comparison tables.
